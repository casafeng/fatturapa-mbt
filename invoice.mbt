///|
/// The facts most programs want from an invoice. Everything else is reachable
/// through `node`, the invoice's own part of the XML.
pub struct Invoice {
  /// Such as `TD01`, an invoice, or `TD04`, a credit note.
  kind : String
  number : String
  date : String
  currency : String
  seller : Party
  buyer : Party
  /// Taxable amount and tax for each VAT rate.
  taxes : Array[Tax]
  /// The total written in the invoice or, if there is none, the sum of
  /// taxable amounts and tax.
  total : Decimal
  payments : Array[Payment]
  node : Node
}

///|
pub struct Party {
  name : String
  /// Country and number, such as `IT01234567897`.
  vat_number : String?
  fiscal_code : String?
}

///|
pub struct Tax {
  rate : Decimal
  /// The reason for a zero rate, such as `N2.2`.
  nature : String?
  taxable : Decimal
  tax : Decimal
}

///|
pub struct Payment {
  /// Such as `MP05`, a bank transfer.
  mode : String
  amount : Decimal
  due_date : String?
  iban : String?
}

///|
/// The file cannot be read as an invoice. `check` says everything that is
/// wrong with it; this holds the first obstacle.
#derive(Eq, Debug)
pub suberror ReadError {
  ReadError(String)
}

///|
fn need(node : Node, path : String) -> String raise ReadError {
  match node.value(path) {
    Some(text) if text != "" => text
    _ => raise ReadError("line \{node.line}: <\{node.name}> has no <\{path}>")
  }
}

///|
fn need_amount(node : Node, path : String) -> Decimal raise ReadError {
  let text = need(node, path)
  match Decimal::parse(text) {
    Some(amount) => amount
    None =>
      raise ReadError(
        "line \{node.line}: <\{path}> is not a number: \"\{text}\"",
      )
  }
}

///|
/// Read the invoices in a file, usually one. The file need not pass `check`:
/// reading succeeds as long as the fields of `Invoice` are there.
pub fn read(xml : String) -> Array[Invoice] raise ReadError {
  let root = parse_xml(xml) catch {
    XmlError(line~, reason~) => raise ReadError("line \{line}: \{reason}")
  }
  guard root.name == "FatturaElettronica" &&
    root.at("FatturaElettronicaHeader") is Some(header) else {
    raise ReadError("line \{root.line}: this is not a FatturaPA invoice")
  }
  let seller = read_party(header, "CedentePrestatore")
  let buyer = read_party(header, "CessionarioCommittente")
  let invoices = []
  for body in root.all("FatturaElettronicaBody") {
    invoices.push(read_invoice(body, seller, buyer))
  }
  invoices
}

///|
fn read_party(header : Node, role : String) -> Party raise ReadError {
  guard header.at("\{role}/DatiAnagrafici") is Some(node) else {
    raise ReadError("line \{header.line}: there is no <\{role}>")
  }
  let name = match node.value("Anagrafica/Denominazione") {
    Some(name) => name
    None =>
      "\{need(node, "Anagrafica/Nome")} \{need(node, "Anagrafica/Cognome")}"
  }
  let vat_number = match
    (node.value("IdFiscaleIVA/IdPaese"), node.value("IdFiscaleIVA/IdCodice")) {
    (Some(country), Some(number)) => Some("\{country}\{number}")
    _ => None
  }
  { name, vat_number, fiscal_code: node.value("CodiceFiscale"), }
}

///|
fn read_invoice(
  body : Node,
  seller : Party,
  buyer : Party,
) -> Invoice raise ReadError {
  let general = "DatiGenerali/DatiGeneraliDocumento"
  let taxes = []
  let mut sum = Decimal::from_int(0)
  for
    summary in body
    .at("DatiBeniServizi")
    .map(n => n.all("DatiRiepilogo"))
    .unwrap_or([]) {
    let taxable = need_amount(summary, "ImponibileImporto")
    let tax = need_amount(summary, "Imposta")
    sum = sum + taxable + tax
    taxes.push({
      rate: need_amount(summary, "AliquotaIVA"),
      nature: summary.value("Natura"),
      taxable,
      tax,
    })
  }
  let payments = []
  for terms in body.all("DatiPagamento") {
    for payment in terms.all("DettaglioPagamento") {
      payments.push({
        mode: need(payment, "ModalitaPagamento"),
        amount: need_amount(payment, "ImportoPagamento"),
        due_date: payment.value("DataScadenzaPagamento"),
        iban: payment.value("IBAN"),
      })
    }
  }
  {
    kind: need(body, "\{general}/TipoDocumento"),
    number: need(body, "\{general}/Numero"),
    date: need(body, "\{general}/Data"),
    currency: need(body, "\{general}/Divisa"),
    seller,
    buyer,
    taxes,
    total: body.amount("\{general}/ImportoTotaleDocumento").unwrap_or(sum),
    payments,
    node: body,
  }
}
