///|
/// One XML element. Only what an invoice needs is kept: no comments, no
/// processing instructions, and `text` holds the character data directly
/// inside the element.
pub struct Node {
  /// Name without its prefix.
  name : String
  /// Namespace the name belongs to, or `""`.
  ns : String
  attributes : Map[String, String]
  children : Array[Node]
  /// Position in the document, such as
  /// `FatturaElettronicaBody/DatiBeniServizi/DettaglioLinee[2]`.
  mut path : String
  mut text : String
  /// Line of the start tag, counted from 1.
  line : Int32
}

///|
/// The text is not XML that this reader accepts.
#derive(Eq, Debug)
pub suberror XmlError {
  XmlError(line~ : Int32, reason~ : String)
}

///|
/// Deepest nesting accepted. A real invoice needs about 8 levels.
let max_depth = 64

///|
priv struct Reader {
  source : String
  mut pos : Int32
  mut line : Int32
}

///|
fn[T] Reader::fail(self : Reader, reason : String) -> T raise XmlError {
  raise XmlError(line=self.line, reason~)
}

///|
fn Reader::at_end(self : Reader) -> Bool {
  self.pos >= self.source.length()
}

///|
fn Reader::peek(self : Reader) -> UInt16 {
  if self.at_end() {
    0
  } else {
    self.source[self.pos]
  }
}

///|
fn Reader::looking_at(self : Reader, text : String) -> Bool {
  self.source[self.pos:].has_prefix(text)
}

///|
/// Move forward `n` code units, counting the lines passed.
fn Reader::skip(self : Reader, n : Int32) -> Unit {
  for _ in 0..<n {
    if self.source[self.pos] == '\n' {
      self.line += 1
    }
    self.pos += 1
  }
}

///|
/// Return the text up to `stop` and move past `stop`.
fn Reader::take_until(
  self : Reader,
  stop : String,
  what : String,
) -> String raise XmlError {
  match self.source[self.pos:].find(stop) {
    None => self.fail("\{what} is not closed")
    Some(n) => {
      let text = self.source[self.pos:self.pos + n].to_owned()
      self.skip(n + stop.length())
      text
    }
  }
}

///|
fn is_space(c : UInt16) -> Bool {
  c == ' ' || c == '\n' || c == '\r' || c == '\t'
}

///|
fn Reader::skip_spaces(self : Reader) -> Unit {
  while !self.at_end() && is_space(self.peek()) {
    self.skip(1)
  }
}

///|
fn Reader::read_name(self : Reader) -> String raise XmlError {
  let start = self.pos
  while !self.at_end() {
    let c = self.peek()
    if is_space(c) ||
      c == '>' ||
      c == '/' ||
      c == '=' ||
      c == '<' ||
      c == '&' ||
      c == '"' ||
      c == '\'' {
      break
    }
    self.pos += 1
  }
  if start == self.pos {
    self.fail("a name was expected")
  }
  self.source[start:self.pos].to_owned()
}

///|
/// Replace `&amp;`, `&#224;` and the like. Entities that a document defines
/// itself are refused, together with DOCTYPE, because they allow attacks.
fn Reader::unescape(self : Reader, raw : String) -> String raise XmlError {
  guard raw.contains_char('&') else { return raw }
  let out = StringBuilder()
  let mut rest = raw[:]
  while rest.find("&") is Some(i) {
    out.write_view(rest[:i])
    rest = rest[i + 1:]
    guard rest.find(";") is Some(end) else {
      self.fail("`&` must be written `&amp;`")
    }
    match rest[:end].to_owned() {
      "amp" => out.write_char('&')
      "lt" => out.write_char('<')
      "gt" => out.write_char('>')
      "quot" => out.write_char('"')
      "apos" => out.write_char('\'')
      name =>
        match char_reference(name) {
          Some(c) => out.write_char(c)
          None => self.fail("unknown entity `&\{name};`")
        }
    }
    rest = rest[end + 1:]
  }
  out.write_view(rest)
  out.to_string()
}

///|
fn char_reference(name : String) -> Char? {
  let code = match name {
    [.. "#x", .. hex] => @string.parse_int(hex, radix=16) catch { _ => -1 }
    [.. "#", .. dec] => @string.parse_int(dec, radix=10) catch { _ => -1 }
    _ => -1
  }
  let allowed = code == 9 || code == 10 || code == 13 || code >= 32
  if allowed && code != 0xFFFE && code != 0xFFFF {
    code.to_char()
  } else {
    None
  }
}

///|
/// Read a whole document and return its root element.
pub fn parse_xml(source : String) -> Node raise XmlError {
  let r = { source, pos: 0, line: 1, }
  if r.looking_at("\u{FEFF}") {
    r.pos = 1
  }
  r.skip_misc()
  if r.at_end() {
    r.fail("the document is empty")
  }
  let root = r.read_element({ "xml": "http://www.w3.org/XML/1998/ns" }, 0)
  r.skip_misc()
  if !r.at_end() {
    r.fail("there is content after the end of the document")
  }
  root.set_paths("")
  root
}

///|
/// Skip spaces, comments and processing instructions outside the root.
fn Reader::skip_misc(self : Reader) -> Unit raise XmlError {
  for ;; {
    self.skip_spaces()
    if self.looking_at("<?") {
      ignore(self.take_until("?>", "a processing instruction"))
    } else if self.looking_at("<!--") {
      ignore(self.take_until("-->", "a comment"))
    } else if self.looking_at("<!DOCTYPE") {
      self.fail("DOCTYPE is not accepted")
    } else {
      break
    }
  }
}

///|
/// Split `p:Name` into its ns and local name.
fn Reader::resolve(
  self : Reader,
  scope : Map[String, String],
  qualified : String,
) -> (String, String) raise XmlError {
  match qualified.split_once(":") {
    None => (scope.get("").unwrap_or(""), qualified)
    Some((prefix, name)) =>
      match scope.get(prefix.to_owned()) {
        Some(ns) => (ns, name.to_owned())
        None => self.fail("the prefix `\{prefix}` is not declared")
      }
  }
}

///|
fn Reader::read_element(
  self : Reader,
  outer : Map[String, String],
  depth : Int32,
) -> Node raise XmlError {
  if depth > max_depth {
    self.fail("elements are nested too deeply")
  }
  let line = self.line
  guard self.looking_at("<") else { self.fail("an element was expected") }
  self.skip(1)
  let qualified = self.read_name()
  let attributes : Map[String, String] = Map([])
  let mut scope = outer
  for ;; {
    let before = self.pos
    self.skip_spaces()
    if self.at_end() || self.peek() == '>' || self.peek() == '/' {
      break
    }
    if self.pos == before {
      self.fail("a space is missing between attributes")
    }
    let (name, value) = self.read_attribute()
    if attributes.contains(name) {
      self.fail("the attribute `\{name}` is repeated")
    }
    attributes[name] = value
    if name == "xmlns" || name.has_prefix("xmlns:") {
      if physical_equal(scope, outer) {
        scope = outer.copy()
      }
      scope[if name == "xmlns" { "" } else { name[6:].to_owned() }] = value
    }
  }
  let (ns, name) = self.resolve(scope, qualified)
  let node = { name, ns, attributes, children: [], path: "", text: "", line, }
  if self.looking_at("/>") {
    self.skip(2)
    return node
  }
  guard self.looking_at(">") else { self.fail("`<\{qualified}` is not closed") }
  self.skip(1)
  self.read_content(node, scope, depth)
  let closing = self.read_name()
  if closing != qualified {
    self.fail(
      "`<\{qualified}>` opened on line \{line} is closed by `</\{closing}>`",
    )
  }
  self.skip_spaces()
  guard self.looking_at(">") else { self.fail("`</\{closing}` is not closed") }
  self.skip(1)
  node
}

///|
fn Reader::read_attribute(self : Reader) -> (String, String) raise XmlError {
  let name = self.read_name()
  self.skip_spaces()
  guard self.looking_at("=") else { self.fail("`\{name}` has no value") }
  self.skip(1)
  self.skip_spaces()
  let quote = self.peek()
  guard quote == '"' || quote == '\'' else {
    self.fail("the value of `\{name}` must be in quotes")
  }
  self.skip(1)
  let raw = self.take_until(
    if quote == '"' {
      "\""
    } else {
      "'"
    },
    "the value of `\{name}`",
  )
  if raw.contains_char('<') {
    self.fail("`<` is not allowed in the value of `\{name}`")
  }
  (name, self.unescape(raw))
}

///|
/// Read everything inside `node` and stop just after the `</` that ends it.
fn Reader::read_content(
  self : Reader,
  node : Node,
  scope : Map[String, String],
  depth : Int32,
) -> Unit raise XmlError {
  let text = StringBuilder()
  for ;; {
    match self.source[self.pos:].find("<") {
      None =>
        self.fail("`<\{node.name}>` opened on line \{node.line} is not closed")
      Some(n) => {
        let raw = self.source[self.pos:self.pos + n].to_owned()
        text.write_string(self.unescape(raw))
        self.skip(n)
      }
    }
    if self.looking_at("</") {
      self.skip(2)
      break
    } else if self.looking_at("<!--") {
      ignore(self.take_until("-->", "a comment"))
    } else if self.looking_at("<![CDATA[") {
      self.skip(9)
      text.write_string(self.take_until("]]>", "a CDATA section"))
    } else if self.looking_at("<?") {
      ignore(self.take_until("?>", "a processing instruction"))
    } else {
      node.children.push(self.read_element(scope, depth + 1))
    }
  }
  node.text = text.to_string()
}

///|
/// Give every element its path. An index is added only when an element has
/// siblings of the same name, and counts from 1 as in XPath.
fn Node::set_paths(self : Node, prefix : String) -> Unit {
  let totals : Map[String, Int32] = Map([])
  for child in self.children {
    totals[child.name] = totals.get(child.name).unwrap_or(0) + 1
  }
  let seen : Map[String, Int32] = Map([])
  for child in self.children {
    let index = seen.get(child.name).unwrap_or(0) + 1
    seen[child.name] = index
    let step = if totals[child.name] > 1 {
      "\{child.name}[\{index}]"
    } else {
      child.name
    }
    child.path = if prefix == "" { step } else { "\{prefix}/\{step}" }
    child.set_paths(child.path)
  }
}

///|
/// All children called `name`.
pub fn Node::all(self : Node, name : String) -> Array[Node] {
  self.children.filter(child => child.name == name)
}

///|
/// Follow a path such as `DatiAnagrafici/IdFiscaleIVA`, taking the first
/// match at each step.
pub fn Node::at(self : Node, path : String) -> Node? {
  let mut node = self
  for step in path.split("/") {
    guard node.children.search_by(child => child.name[:] == step) is Some(i) else {
      return None
    }
    node = node.children[i]
  }
  Some(node)
}

///|
/// The text found at `path`, without the spaces around it.
pub fn Node::value(self : Node, path : String) -> String? {
  self.at(path).map(node => node.text.trim().to_owned())
}

///|
/// The amount found at `path`, if it is there and is a decimal number.
pub fn Node::amount(self : Node, path : String) -> Decimal? {
  match self.value(path) {
    Some(text) => Decimal::parse(text)
    None => None
  }
}
