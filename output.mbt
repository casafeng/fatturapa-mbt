///|
/// The language of the explanations.
#derive(Eq, Debug)
pub(all) enum Language {
  English
  Italian
}

///|
/// One line for a person to read:
/// `12: error 00422 FatturaElettronicaBody/...: the taxable amount ...`.
pub fn Issue::to_text(self : Issue, language~ : Language = English) -> String {
  let (severity, message) = match (language, self.severity) {
    (English, Error) => ("error", self.english)
    (English, Warning) => ("warning", self.english)
    (Italian, Error) => ("errore", self.italian)
    (Italian, Warning) => ("avviso", self.italian)
  }
  let place = if self.path == "" { "" } else { " \{self.path}" }
  "\{self.line}: \{severity} \{self.code}\{place}: \{message}"
}

///|
/// For other programs. Both languages are included.
pub impl ToJson for Issue with fn to_json(self) {
  {
    "code": self.code,
    "severity": if self.severity == Error {
      "error"
    } else {
      "warning"
    },
    "path": self.path,
    "line": self.line,
    "english": self.english,
    "italian": self.italian,
  }
}
