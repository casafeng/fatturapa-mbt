///|
/// A field of an element group in the official schema.
priv struct Field {
  name : String
  type_name : String
  required : Bool
  repeated : Bool
}

///|
/// The rule that the text of a field must follow.
priv enum ValueRule {
  OneOf(Array[String])
  Whole(min~ : Int32, max~ : Int32)
  Amount(
    signed~ : Bool,
    whole~ : Int32,
    min_places~ : Int32,
    max_places~ : Int32,
    max~ : Int32?,
  )
  /// `last` is the highest character allowed.
  Text(min~ : Int32, max~ : Int32, last~ : Char)
  Upper(min~ : Int32, max~ : Int32)
  Alphanumeric(min~ : Int32, max~ : Int32)
  Digits(min~ : Int32, max~ : Int32)
  Email(min~ : Int32, max~ : Int32)
  Iban
  Bic
  Date
  DateTime
  Base64
}

///|
priv struct Schema {
  groups : Map[String, Array[Field]]
  values : Map[String, ValueRule]
}

///|
/// The schema, read once from the tables in `schema_table.mbt`.
let schema : Schema = Schema::load()

///|
fn words(line : StringView) -> Array[String] {
  line.split(" ").map(word => word.to_owned()).collect()
}

///|
fn Schema::load() -> Schema {
  let groups : Map[String, Array[Field]] = Map([])
  for line in groups_table.split("\n") {
    if line.split_once(" = ") is Some((name, fields)) {
      groups[name.to_owned()] = words(fields).map(Field::read)
    }
  }
  let values : Map[String, ValueRule] = {
    "xs:date": Date,
    "xs:dateTime": DateTime,
    "xs:base64Binary": Base64,
  }
  for line in values_table.split("\n") {
    if line.split_once(" = ") is Some((name, rule)) {
      values[name.to_owned()] = ValueRule::read(words(rule))
    }
  }
  { groups, values, }
}

///|
fn Field::read(text : String) -> Field {
  guard text.split_once(":") is Some((marked, type_name)) else {
    abort("bad field in the schema table: \{text}")
  }
  let (name, required, repeated) = match marked {
    [.. name, '?'] => (name, false, false)
    [.. name, '*'] => (name, false, true)
    [.. name, '+'] => (name, true, true)
    name => (name, true, false)
  }
  {
    name: name.to_owned(),
    type_name: type_name.to_owned(),
    required,
    repeated,
  }
}

///|
fn ValueRule::read(words : Array[String]) -> ValueRule {
  fn number(i : Int32) -> Int32 {
    @string.parse_int(words[i]) catch {
      _ => abort("bad number in the schema table: \{words[i]}")
    }
  }

  match words[0] {
    "enum" => OneOf(words[1:].to_owned())
    "int" => Whole(min=number(1), max=number(2))
    "decimal" =>
      Amount(
        signed=words[1] == "signed",
        whole=number(2),
        min_places=number(3),
        max_places=number(4),
        max=if words[5] == "-" { None } else { Some(number(5)) },
      )
    "ascii" => Text(min=number(1), max=number(2), last='\u{7F}')
    "latin1" => Text(min=number(1), max=number(2), last='\u{FF}')
    "text" => Text(min=number(1), max=number(2), last='\u{10FFFF}')
    "upper" => Upper(min=number(1), max=number(2))
    "alnum" => Alphanumeric(min=number(1), max=number(2))
    "digits" => Digits(min=number(1), max=number(2))
    "email" => Email(min=number(1), max=number(2))
    "iban" => Iban
    "bic" => Bic
    "date" => Date
    kind => abort("unknown kind in the schema table: \{kind}")
  }
}

///|
fn length_in(text : String, min : Int32, max : Int32) -> Bool {
  let n = text.char_length()
  min <= n && n <= max
}

///|
fn is_digit(c : Char) -> Bool {
  c is ('0'..<='9')
}

///|
fn is_upper(c : Char) -> Bool {
  c is ('A'..<='Z')
}

///|
fn ValueRule::accepts(self : ValueRule, text : String) -> Bool {
  match self {
    OneOf(values) => values.contains(text)
    Whole(min~, max~) => {
      guard text != "" && text.length() <= 9 && text.all(is_digit) else {
        return false
      }
      let n = @string.parse_int(text) catch { _ => return false }
      min <= n && n <= max
    }
    Amount(signed~, whole~, min_places~, max_places~, max~) => {
      guard Decimal::parse(text) is Some(value) &&
        !text.has_prefix("+") &&
        (signed || !text.has_prefix("-")) &&
        text.split_once(".") is Some((left, right)) else {
        return false
      }
      let left = left.strip_prefix("-").unwrap_or(left)
      left.length() <= whole &&
      min_places <= right.length() &&
      right.length() <= max_places &&
      (max is None || (max is Some(m) && value <= Decimal::from_int(m)))
    }
    Text(min~, max~, last~) =>
      length_in(text, min, max) && text.all(c => c <= last)
    Upper(min~, max~) => length_in(text, min, max) && text.all(is_upper)
    Alphanumeric(min~, max~) =>
      length_in(text, min, max) && text.all(c => is_digit(c) || is_upper(c))
    Digits(min~, max~) => length_in(text, min, max) && text.all(is_digit)
    // The official patterns accept nearly any address. What matters is that
    // there is a name, an @ and a domain, and no spaces.
    Email(min~, max~) =>
      length_in(text, min, max) &&
      text.split_once("@") is Some((user, domain)) &&
      user != "" &&
      domain != "" &&
      !text.contains_char(' ')
    Iban =>
      text.length() is (15..<=34) &&
      text[:2].all(c => c.is_ascii_alphabetic()) &&
      text[2:4].all(is_digit) &&
      text[4:].all(c => c.is_ascii_alphabetic() || is_digit(c))
    Bic =>
      (text.length() == 8 || text.length() == 11) &&
      text[:6].all(is_upper) &&
      text[6:].all(c => is_digit(c) || is_upper(c)) &&
      !(text[6] is ('0' | '1')) &&
      text[7] != 'O'
    Date => is_date(text)
    DateTime =>
      text.split_once("T") is Some((date, time)) &&
      is_plain_date(date) &&
      is_time(without_zone(time))
    Base64 =>
      text.all(c => {
        c.is_ascii_alphabetic() || is_digit(c) || "+/= \n\r\t".contains_char(c)
      })
  }
}

///|
/// Cut a time zone such as `Z` or `+02:00` from the end of a date or time.
fn without_zone(text : StringView) -> StringView {
  match text {
    [.. rest, 'Z'] => rest
    [.. rest, '+' | '-', '0'..<='1', '0'..<='9', ':', '0'..<='5', '0'..<='9'] =>
      rest
    _ => text
  }
}

///|
/// Whether `text` is a real calendar date as XML writes it, `2026-12-29`.
fn is_date(text : String) -> Bool {
  is_plain_date(without_zone(text))
}

///|
fn is_plain_date(text : StringView) -> Bool {
  guard text.length() == 10 && text[4] == '-' && text[7] == '-' else {
    return false
  }
  guard two_digits(text[:2]) is Some(century) &&
    two_digits(text[2:4]) is Some(year) &&
    two_digits(text[5:7]) is Some(month) &&
    two_digits(text[8:10]) is Some(day) else {
    return false
  }
  let year = century * 100 + year
  let leap = year % 4 == 0 && (year % 100 != 0 || year % 400 == 0)
  let days = match month {
    2 => if leap { 29 } else { 28 }
    4 | 6 | 9 | 11 => 30
    1..<=12 => 31
    _ => 0
  }
  1 <= day && day <= days
}

///|
/// Hours, minutes and seconds, with optional decimals: `16:46:12.000`.
fn is_time(text : StringView) -> Bool {
  guard text.length() >= 8 && text[2] == ':' && text[5] == ':' else {
    return false
  }
  // XML allows 24:00:00 for the end of a day.
  if text == "24:00:00" {
    return true
  }
  let decimals = text[8:]
  two_digits(text[:2]) is Some(0..<=23) &&
  two_digits(text[3:5]) is Some(0..<=59) &&
  two_digits(text[6:8]) is Some(0..<=59) &&
  (
    decimals == "" ||
    (decimals.length() > 1 && decimals[0] == '.' && decimals[1:].all(is_digit))
  )
}

///|
fn two_digits(text : StringView) -> Int32? {
  match text {
    ['0'..<='9' as a, '0'..<='9' as b] =>
      Some((a.to_int() - 48) * 10 + b.to_int() - 48)
    _ => None
  }
}

///|
/// What the rule asks for, in English and Italian.
fn ValueRule::describe(self : ValueRule) -> (String, String) {
  fn count(min : Int32, max : Int32) -> String {
    if min == max {
      "\{min}"
    } else {
      "\{min}-\{max}"
    }
  }

  match self {
    OneOf([only]) => ("must be \{only}", "deve essere \{only}")
    OneOf(values) => {
      let list = values.join(", ")
      ("must be one of \{list}", "deve essere uno tra \{list}")
    }
    Whole(min~, max~) =>
      (
        "must be a whole number from \{min} to \{max}",
        "deve essere un numero intero da \{min} a \{max}",
      )
    Amount(min_places~, max_places~, max~, ..) => {
      let places = count(min_places, max_places)
      let (en, it) = match max {
        Some(m) => (", at most \{m}", ", al massimo \{m}")
        None => ("", "")
      }
      (
        "must be a number with \{places} decimals after a point\{en}",
        "deve essere un numero con \{places} decimali dopo il punto\{it}",
      )
    }
    Text(min~, max~, last~) => {
      let (en, it) = if last == '\u{7F}' {
        (
          " without accents or special symbols", " senza accenti né simboli speciali",
        )
      } else if last == '\u{FF}' {
        (
          " of the Latin-1 set (no €, curly quotes or emoji)", " dell'insieme Latin-1 (niente €, virgolette curve o emoji)",
        )
      } else {
        ("", "")
      }
      (
        "must have \{count(min, max)} characters\{en}",
        "deve avere \{count(min, max)} caratteri\{it}",
      )
    }
    Upper(min~, max~) =>
      (
        "must be \{count(min, max)} capital letters",
        "deve avere \{count(min, max)} lettere maiuscole",
      )
    Alphanumeric(min~, max~) =>
      (
        "must be \{count(min, max)} capital letters or digits",
        "deve avere \{count(min, max)} lettere maiuscole o cifre",
      )
    Digits(min~, max~) =>
      (
        "must be \{count(min, max)} digits",
        "deve avere \{count(min, max)} cifre",
      )
    Email(..) => ("must be an email address", "deve essere un indirizzo email")
    Iban => ("must be an IBAN", "deve essere un IBAN")
    Bic => ("must be a BIC code", "deve essere un codice BIC")
    Date =>
      (
        "must be a real date written as 2026-12-31", "deve essere una data esistente scritta come 2026-12-31",
      )
    DateTime =>
      (
        "must be a date and time written as 2026-12-31T09:30:00", "deve essere data e ora scritte come 2026-12-31T09:30:00",
      )
    Base64 => ("must be Base64 text", "deve essere testo in Base64")
  }
}

///|
/// Check `node` and everything inside it against the schema.
/// Every problem here is code 00200, the one SdI gives for a malformed file.
fn check_schema(report : Report, node : Node, type_name : String) -> Unit {
  if node.path != "" && node.ns != "" {
    report.error(
      "00200",
      node,
      en="<\{node.name}> must not be in a namespace; only the outermost element is",
      it="<\{node.name}> non deve avere un namespace: lo ha solo l'elemento più esterno",
    )
  }
  match schema.groups.get(type_name) {
    Some(fields) => check_group(report, node, fields)
    None => check_value(report, node, type_name)
  }
}

///|
fn check_value(report : Report, node : Node, type_name : String) -> Unit {
  guard schema.values.get(type_name) is Some(rule) else {
    abort("type missing from the schema table: \{type_name}")
  }
  if node.children.length() > 0 {
    report.error(
      "00200",
      node,
      en="<\{node.name}> must contain a value, not other elements",
      it="<\{node.name}> deve contenere un valore, non altri elementi",
    )
    return
  }
  // Spaces count in free text and in codes, as the official schema says, but
  // are ignored around numbers and dates.
  let text = match rule {
    Whole(..) | Amount(..) | Date | DateTime => node.text.trim().to_owned()
    _ => node.text
  }
  // The schema gives an empty country in an address the default value IT.
  if node.name == "Nazione" && node.text == "" {
    return
  }
  if !rule.accepts(text) {
    let (en, it) = rule.describe()
    let shown = if text.char_length() > 40 {
      "\{text.to_array()[:37].iter().map(c => c.to_string()).join("")}..."
    } else {
      text
    }
    report.error(
      "00200",
      node,
      en="<\{node.name}> is \"\{shown}\" but \{en}",
      it="<\{node.name}> è \"\{shown}\" ma \{it}",
    )
  }
}

///|
fn check_group(report : Report, node : Node, fields : Array[Field]) -> Unit {
  if node.text.trim() != "" {
    report.error(
      "00200",
      node,
      en="<\{node.name}> contains text outside its fields",
      it="<\{node.name}> contiene testo fuori dai suoi campi",
    )
  }
  let counts = fields.map(_ => 0)
  let mut last = 0
  for child in node.children {
    // The digital signature that PA invoices may carry is not checked.
    if child.name == "Signature" && node.path == "" {
      continue
    }
    guard fields.search_by(f => f.name == child.name) is Some(i) else {
      report.error(
        "00200",
        child,
        en="<\{child.name}> is not a field of <\{node.name}>",
        it="<\{child.name}> non è un campo di <\{node.name}>",
      )
      continue
    }
    if i < last {
      report.error(
        "00200",
        child,
        en="<\{child.name}> must come before <\{fields[last].name}>",
        it="<\{child.name}> deve stare prima di <\{fields[last].name}>",
      )
    } else {
      last = i
    }
    counts[i] += 1
    if counts[i] == 2 && !fields[i].repeated {
      report.error(
        "00200",
        child,
        en="<\{child.name}> can appear only once in <\{node.name}>",
        it="<\{child.name}> può comparire una sola volta in <\{node.name}>",
      )
    }
    check_schema(report, child, fields[i].type_name)
  }
  for i, field in fields {
    if field.required && counts[i] == 0 {
      report.error(
        "00200",
        node,
        en="<\{node.name}> has no <\{field.name}>, which is required",
        it="in <\{node.name}> manca <\{field.name}>, che è obbligatorio",
      )
    }
  }
  if fields.any(f => f.name == "Denominazione") {
    check_name_choice(report, node)
  }
}

///|
/// The only choice in the schema: a party has either a company name or a
/// first name and a surname.
fn check_name_choice(report : Report, node : Node) -> Unit {
  let company = node.at("Denominazione") is Some(_)
  let first = node.at("Nome") is Some(_)
  let last = node.at("Cognome") is Some(_)
  let good = if company { !first && !last } else { first && last }
  if !good {
    report.error(
      "00200",
      node,
      en="<\{node.name}> must have either <Denominazione> or both <Nome> and <Cognome>",
      it="<\{node.name}> deve avere <Denominazione> oppure <Nome> e <Cognome> insieme",
    )
  }
}
