///|
#derive(Eq, Debug)
pub(all) enum Severity {
  /// The exchange system (SdI) would reject the invoice.
  Error
  /// SdI would accept it, but something looks wrong.
  Warning
}

///|
/// One problem found in an invoice.
#derive(Eq, Debug)
pub(all) struct Issue {
  /// The code SdI itself uses, such as `00422`, or `W01`, `W02`... for a
  /// warning that belongs to this library.
  code : String
  severity : Severity
  /// Where the problem is, such as
  /// `FatturaElettronicaBody/DatiBeniServizi/DatiRiepilogo[2]/Imposta`.
  path : String
  /// Line in the XML file, counted from 1.
  line : Int32
  english : String
  italian : String
}

///|
/// Collects the problems found while an invoice is checked.
priv struct Report {
  issues : Array[Issue]
}

///|
fn Report::add(
  self : Report,
  severity : Severity,
  code : String,
  node : Node,
  en~ : String,
  it~ : String,
) -> Unit {
  self.issues.push({
    code,
    severity,
    path: node.path,
    line: node.line,
    english: en,
    italian: it,
  })
}

///|
fn Report::error(
  self : Report,
  code : String,
  node : Node,
  en~ : String,
  it~ : String,
) -> Unit {
  self.add(Error, code, node, en~, it~)
}
