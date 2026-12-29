///|
/// Checks on the sender, the seller and the buyer.
fn check_header(report : Report, root : Node, header : Node) -> Unit {
  let format = header
    .value("DatiTrasmissione/FormatoTrasmissione")
    .unwrap_or("")
  let declared = root.attributes.get("versione").unwrap_or("")
  if header.at("DatiTrasmissione/FormatoTrasmissione") is Some(node) &&
    format != declared {
    report.error(
      "00428",
      node,
      en="<FormatoTrasmissione> is \"\{format}\" but the file declares versione=\"\{declared}\"",
      it="<FormatoTrasmissione> è \"\{format}\" ma il file dichiara versione=\"\{declared}\"",
    )
  }
  check_recipient(report, header, format)
  check_tax_ids(report, header)
}

///|
fn check_recipient(report : Report, header : Node, format : String) -> Unit {
  guard header.at("DatiTrasmissione/CodiceDestinatario") is Some(node) else {
    return
  }
  let code = node.text
  let expected = if format == "FPA12" { 6 } else { 7 }
  if code.length() != expected {
    report.error(
      "00427",
      node,
      en="the recipient code \"\{code}\" must have \{expected} characters for a \{format} invoice",
      it="il codice destinatario \"\{code}\" deve avere \{expected} caratteri per una fattura \{format}",
    )
  }
  let buyer_country = header.value(
    "CessionarioCommittente/DatiAnagrafici/IdFiscaleIVA/IdPaese",
  )
  if code == "XXXXXXX" && (buyer_country is None || buyer_country == Some("IT")) {
    report.error(
      "00313",
      node,
      en="the recipient code XXXXXXX is only for buyers with a foreign VAT number",
      it="il codice destinatario XXXXXXX vale solo per clienti con partita IVA estera",
    )
  }
}

///|
/// The country and number of a VAT identifier, or `None` if one is missing.
fn vat_id(party : Node, path : String) -> (Node, String, String)? {
  guard party.at(path) is Some(id) &&
    id.at("IdCodice") is Some(node) &&
    id.value("IdPaese") is Some(country) else {
    return None
  }
  Some((node, country, node.text))
}

///|
fn check_tax_ids(report : Report, header : Node) -> Unit {
  if vat_id(header, "DatiTrasmissione/IdTrasmittente")
    is Some((node, "IT", number)) &&
    !is_partita_iva(number) &&
    !is_codice_fiscale(number) {
    report.error(
      "00300",
      node,
      en="the sender's number \"\{number}\" is neither a valid partita IVA nor a valid codice fiscale",
      it="il numero del trasmittente \"\{number}\" non è una partita IVA né un codice fiscale valido",
    )
  }
  let vat_numbers = [
    ("00301", "CedentePrestatore/DatiAnagrafici/IdFiscaleIVA"),
    ("00303", "RappresentanteFiscale/DatiAnagrafici/IdFiscaleIVA"),
    ("00303", "CessionarioCommittente/RappresentanteFiscale/IdFiscaleIVA"),
    ("00305", "CessionarioCommittente/DatiAnagrafici/IdFiscaleIVA"),
  ]
  for entry in vat_numbers {
    let (code, path) = entry
    if vat_id(header, path) is Some((node, "IT", number)) &&
      !is_partita_iva(number) {
      report.error(
        code,
        node,
        en="\"\{number}\" is not a valid partita IVA: its 11 digits do not match the control digit",
        it="\"\{number}\" non è una partita IVA valida: le 11 cifre non tornano con la cifra di controllo",
      )
    }
  }
  let buyer = "CessionarioCommittente/DatiAnagrafici"
  let has_vat_number = header.at("\{buyer}/IdFiscaleIVA") is Some(_)
  let fiscal_codes = [
    ("00302", Error, "CedentePrestatore/DatiAnagrafici/CodiceFiscale"),
    ("00304", Error, "RappresentanteFiscale/DatiAnagrafici/CodiceFiscale"),
    // With a VAT number SdI does not apply 00306 to the buyer.
    (
      "00306",
      if has_vat_number {
        Warning
      } else {
        Error
      },
      "\{buyer}/CodiceFiscale",
    ),
  ]
  for entry in fiscal_codes {
    let (code, severity, path) = entry
    if header.at(path) is Some(node) && !is_codice_fiscale(node.text) {
      report.add(
        severity,
        code,
        node,
        en="\"\{node.text}\" is not a valid codice fiscale: its control character is wrong",
        it="\"\{node.text}\" non è un codice fiscale valido: il carattere di controllo è sbagliato",
      )
    }
  }
  if header.at(buyer) is Some(node) &&
    !has_vat_number &&
    node.at("CodiceFiscale") is None {
    report.error(
      "00417",
      node,
      en="the buyer has neither <IdFiscaleIVA> nor <CodiceFiscale>",
      it="il cliente non ha né <IdFiscaleIVA> né <CodiceFiscale>",
    )
  }
}

///|
/// Checks that depend on both the kind of document and who the parties are.
fn check_parties(report : Report, header : Node, document : Node) -> Unit {
  guard document.at("TipoDocumento") is Some(node) else { return }
  let kind = node.text
  let seller = vat_id(header, "CedentePrestatore/DatiAnagrafici/IdFiscaleIVA")
  let buyer = vat_id(
    header, "CessionarioCommittente/DatiAnagrafici/IdFiscaleIVA",
  )
  if seller is Some((_, seller_country, seller_number)) &&
    buyer is Some((_, buyer_country, buyer_number)) {
    let same = seller_country == buyer_country && seller_number == buyer_number
    // The two official documents list different kinds for these checks: a
    // warning marks the kinds that only one of them names.
    let must_differ = match kind {
      "TD16" | "TD17" | "TD18" | "TD19" | "TD20" | "TD29" =>
        Some(Severity::Error)
      "TD01" | "TD02" | "TD03" | "TD06" | "TD24" | "TD25" | "TD28" =>
        Some(Warning)
      _ => None
    }
    if same && must_differ is Some(severity) {
      report.add(
        severity,
        "00471",
        node,
        en="seller and buyer are the same, which \{kind} does not allow",
        it="cedente e cessionario coincidono, cosa non ammessa per \{kind}",
      )
    }
    let must_match = match kind {
      "TD21" => Some(Severity::Error)
      "TD27" => Some(Warning)
      _ => None
    }
    if !same && must_match is Some(severity) {
      report.add(
        severity,
        "00472",
        node,
        en="\{kind} is an invoice to yourself, so seller and buyer must be the same",
        it="\{kind} è un'autofattura: cedente e cessionario devono coincidere",
      )
    }
    if seller_country != "IT" && buyer_country != "IT" {
      report.error(
        "00476",
        node,
        en="seller and buyer both have a foreign VAT number; one must be Italian",
        it="cedente e cessionario hanno entrambi partita IVA estera: una deve essere italiana",
      )
    }
  }
  match (kind, seller) {
    ("TD17" | "TD18" | "TD19" | "TD28", Some((_, "IT", _))) =>
      report.error(
        "00473",
        node,
        en="\{kind} is for purchases from abroad, but the seller is Italian",
        it="\{kind} è per acquisti dall'estero, ma il cedente è italiano",
      )
    ("TD29", Some((_, country, _))) if country != "IT" =>
      report.error(
        "00473",
        node,
        en="TD29 reports an Italian seller, but the seller is foreign",
        it="TD29 riguarda un cedente italiano, ma il cedente è estero",
      )
    _ => ()
  }
  if kind
    is ("TD16"
    | "TD17"
    | "TD18"
    | "TD19"
    | "TD20"
    | "TD22"
    | "TD23"
    | "TD28"
    | "TD29") &&
    buyer is None {
    report.error(
      "00475",
      node,
      en="\{kind} needs the buyer's VAT number in <IdFiscaleIVA>",
      it="\{kind} richiede la partita IVA del cessionario in <IdFiscaleIVA>",
    )
  }
}
