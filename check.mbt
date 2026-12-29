///|
let invoice_namespace = "http://ivaservizi.agenziaentrate.gov.it/docs/xsd/fatture/v1.2"

///|
/// Check a FatturaPA invoice and return every problem, from the top of the
/// file to the bottom. An empty array means that nothing was found, not that
/// SdI is certain to accept the file: some of its checks need data that only
/// the tax agency has.
///
/// `today` is written `2026-12-31`. Without it, invoices dated in the future
/// (code 00403) are not reported.
pub fn check(xml : String, today? : String) -> Array[Issue] {
  let root = parse_xml(xml) catch {
    XmlError(line~, reason~) =>
      return [
        whole_file_issue(
          line,
          "the file is not well-formed XML: \{reason}",
          "il file non è XML ben formato: \{reason}",
        ),
      ]
  }
  if root.name == "FatturaElettronicaSemplificata" {
    return [
      whole_file_issue(
        root.line,
        "this is a simplified invoice (FSM10), which this library does not check",
        "questa è una fattura semplificata (FSM10), che questa libreria non controlla",
      ),
    ]
  }
  if root.name != "FatturaElettronica" || root.ns != invoice_namespace {
    return [
      whole_file_issue(
        root.line,
        "this is not a FatturaPA invoice: <FatturaElettronica> in namespace \{invoice_namespace} was expected",
        "questa non è una FatturaPA: era atteso <FatturaElettronica> nel namespace \{invoice_namespace}",
      ),
    ]
  }
  let report = { issues: [], }
  if !(root.attributes.get("versione") is Some("FPA12" | "FPR12")) {
    report.error(
      "00200",
      root,
      en="the attribute versione must be FPA12 or FPR12",
      it="l'attributo versione deve essere FPA12 o FPR12",
    )
  }
  check_schema(report, root, "FatturaElettronica")
  let bodies = root.all("FatturaElettronicaBody")
  if root.at("FatturaElettronicaHeader") is Some(header) {
    check_header(report, root, header)
    for body in bodies {
      if body.at("DatiGenerali/DatiGeneraliDocumento") is Some(document) {
        check_parties(report, header, document)
      }
    }
  }
  for body in bodies {
    check_body(report, body, today)
  }
  check_duplicates(report, bodies)
  report.issues.sort_by((a, b) => {
    let by_line = a.line.compare(b.line)
    if by_line != 0 {
      by_line
    } else {
      a.code.compare(b.code)
    }
  })
  report.issues
}

///|
/// Check the bytes of a file, in UTF-8, ISO-8859-1 or Windows-1252.
pub fn check_bytes(file : BytesView, today? : String) -> Array[Issue] {
  match decode(file) {
    Some(xml) => check(xml, today?)
    None =>
      [
        whole_file_issue(
          1, "the bytes do not match the encoding: UTF-8, ISO-8859-1 and Windows-1252 are supported",
          "i byte non corrispondono alla codifica: sono ammesse UTF-8, ISO-8859-1 e Windows-1252",
        ),
      ]
  }
}

///|
/// Whether SdI would reject the invoice for one of these problems.
pub fn is_rejected(issues : Array[Issue]) -> Bool {
  issues.any(issue => issue.severity == Error)
}

///|
fn whole_file_issue(line : Int32, english : String, italian : String) -> Issue {
  { code: "00200", severity: Error, path: "", line, english, italian, }
}

///|
/// Turn the bytes of an XML file into text, following the encoding that its
/// first line declares. `None` if they do not match or it is not supported.
pub fn decode(file : BytesView) -> String? {
  let start = StringBuilder()
  for i in 0..<file.length() {
    if i >= 200 || file[i] == b'>' {
      break
    }
    start.write_char(file[i].to_char())
  }
  let start = start.to_string().to_lower()
  let encoding = match start.split_once("encoding") {
    Some((_, rest)) => {
      let quoted = rest.trim(chars=" =\t")
      match quoted {
        ['"' | '\'', .. value] =>
          value[:value.find_by(c => c is ('"' | '\'')).unwrap_or(value.length())].to_owned()
        _ => ""
      }
    }
    None => "utf-8"
  }
  match encoding {
    "utf-8" | "utf8" | "us-ascii" =>
      Some(@utf8.decode(file)) catch {
        _ => None
      }
    "iso-8859-1" | "latin1" => single_bytes(file, _ => None)
    "windows-1252" | "cp1252" => single_bytes(file, windows_1252)
    _ => None
  }
}

///|
/// Read one character per byte. `special` gives the characters that differ
/// from Latin-1.
fn single_bytes(file : BytesView, special : (Int32) -> Char?) -> String? {
  let out = StringBuilder()
  for byte in file {
    out.write_char(special(byte.to_int()).unwrap_or(byte.to_char()))
  }
  Some(out.to_string())
}

///|
/// Windows-1252 puts printable characters where Latin-1 has control codes.
fn windows_1252(code : Int32) -> Char? {
  let table = "€\u{81}‚ƒ„…†‡ˆ‰Š‹Œ\u{8D}Ž\u{8F}\u{90}‘’“”•–—˜™š›œ\u{9D}žŸ"
  if code is (0x80..<=0x9F) {
    table.get_char(code - 0x80)
  } else {
    None
  }
}
