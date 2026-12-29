///|
fn error_of(source : String) -> String {
  try @fatturapa.parse_xml(source) catch {
    @fatturapa.XmlError(line~, reason~) => "line \{line}: \{reason}"
  } noraise {
    _ => "no error"
  }
}

///|
test "elements, attributes, entities, CDATA and comments" {
  let root = @fatturapa.parse_xml(
    (
      #|<?xml version="1.0"?>
      #|<!-- first --><a v='1 &lt; 2'>
      #|  <b>caff&#232; &amp; t&#xE8;</b>
      #|  <b><![CDATA[<raw & text>]]></b>
      #|  <c/>
      #|</a>
    ),
  )
  assert_eq(root.name, "a")
  assert_eq(root.attributes["v"], "1 < 2")
  assert_eq(root.value("b"), Some("caffè & tè"))
  assert_eq(root.all("b")[1].text, "<raw & text>")
  assert_eq(root.all("b")[1].path, "b[2]")
  assert_eq(root.at("c").unwrap().line, 5)
  assert_true(root.at("c/d") is None)
}

///|
test "namespaces follow their prefix, wherever it is declared" {
  let root = @fatturapa.parse_xml(
    "<p:a xmlns:p='one'><b xmlns='two'><c/></b><d/></p:a>",
  )
  assert_eq(root.ns, "one")
  assert_eq(root.at("b/c").unwrap().ns, "two")
  assert_eq(root.at("d").unwrap().ns, "")
}

///|
test "broken XML is reported with its line" {
  assert_eq(
    error_of("<a>\n<b>\n</a>"),
    "line 3: `<b>` opened on line 2 is closed by `</a>`",
  )
  assert_eq(
    error_of("<a>\n<b></b>"),
    "line 2: `<a>` opened on line 1 is not closed",
  )
  assert_eq(error_of("<a>R&D</a>"), "line 1: `&` must be written `&amp;`")
  assert_eq(error_of("<a>&foo;</a>"), "line 1: unknown entity `&foo;`")
  assert_eq(error_of("<a x=1/>"), "line 1: the value of `x` must be in quotes")
  assert_eq(
    error_of("<a x='1' x='2'/>"),
    "line 1: the attribute `x` is repeated",
  )
  assert_eq(
    error_of("<a/><b/>"),
    "line 1: there is content after the end of the document",
  )
  assert_eq(error_of("<q:a/>"), "line 1: the prefix `q` is not declared")
  assert_eq(error_of("  \n"), "line 2: the document is empty")
  assert_eq(error_of("not xml"), "line 1: an element was expected")
  assert_eq(error_of("<a>&#0;</a>"), "line 1: unknown entity `&#0;`")
}

///|
test "documents built to attack the reader are refused" {
  assert_eq(
    error_of("<!DOCTYPE a [<!ENTITY x 'y'>]><a>&x;</a>"),
    "line 1: DOCTYPE is not accepted",
  )
  assert_eq(
    error_of("<a>".repeat(100000)),
    "line 1: elements are nested too deeply",
  )
}
