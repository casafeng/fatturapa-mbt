///|
/// Largest difference SdI accepts on a line total or on the tax: 1 cent.
let one_cent : Decimal = { digits: 1N, scale: 2, }

///|
/// Largest difference SdI accepts on the taxable amount of a rate: 1 euro.
let one_euro : Decimal = Decimal::from_int(1)

///|
/// Checks on one invoice. A file may hold several, one per body.
fn check_body(report : Report, body : Node, today : String?) -> Unit {
  guard body.at("DatiGenerali/DatiGeneraliDocumento") is Some(document) &&
    body.at("DatiBeniServizi") is Some(goods) else {
    return
  }
  let kind = document.value("TipoDocumento").unwrap_or("")
  let lines = goods.all("DettaglioLinee")
  let funds = document.all("DatiCassaPrevidenziale")
  let summaries = goods.all("DatiRiepilogo")
  check_document(report, body, document, kind, today)
  for line in lines {
    check_rate(report, line, kind, missing="00400", unwanted="00401")
    check_withholding(report, line, document, "00411")
    check_line_total(report, line)
    check_discounts(report, line, "00438")
    if kind == "TD21" && line.amount("AliquotaIVA") is Some(r) && r.is_zero() {
      report.error(
        "00474",
        line,
        en="TD21 cannot have lines with a zero VAT rate",
        it="TD21 non può avere linee ad aliquota IVA zero",
      )
    }
  }
  for fund in funds {
    check_rate(report, fund, kind, missing="00413", unwanted="00414")
    check_withholding(report, fund, document, "00415")
  }
  for summary in summaries {
    check_rate(report, summary, kind, missing="00429", unwanted="00430")
    check_tax(report, summary)
  }
  check_discounts(report, document, "00437")
  check_summaries(report, goods, [..lines, ..funds], summaries)
  check_total(report, document, summaries)
  check_stamp(report, document, lines, kind)
}

///|
fn check_document(
  report : Report,
  body : Node,
  document : Node,
  kind : String,
  today : String?,
) -> Unit {
  if document.at("Numero") is Some(node) && !node.text.any(is_digit) {
    report.error(
      "00425",
      node,
      en="the invoice number \"\{node.text}\" must contain at least one digit",
      it="il numero della fattura \"\{node.text}\" deve contenere almeno una cifra",
    )
  }
  guard document.at("Data") is Some(node) &&
    is_date(node.text.trim().to_owned()) else {
    return
  }
  // Dates written year-month-day sort like text.
  let date = node.text.trim()[:10].to_owned()
  if today is Some(today) && date > today {
    report.error(
      "00403",
      node,
      en="the invoice is dated \{date}, after today (\{today})",
      it="la fattura ha data \{date}, successiva a oggi (\{today})",
    )
  }
  for
    linked in body
    .at("DatiGenerali")
    .map(d => d.all("DatiFattureCollegate"))
    .unwrap_or([]) {
    if linked.at("Data") is Some(other) &&
      is_date(other.text.trim().to_owned()) &&
      other.text.trim()[:10].to_owned() > date {
      // One official document applies this to credit notes only, the other to
      // every invoice.
      report.add(
        if kind == "TD04" {
          Error
        } else {
          Warning
        },
        "00418",
        other,
        en="the linked invoice is dated \{other.text.trim()}, after this document (\{date})",
        it="la fattura collegata ha data \{other.text.trim()}, successiva a questo documento (\{date})",
      )
    }
  }
}

///|
/// A zero rate needs a <Natura> that says why; any other rate must have none.
fn check_rate(
  report : Report,
  node : Node,
  kind : String,
  missing~ : String,
  unwanted~ : String,
) -> Unit {
  if node.at("Natura") is Some(nature) && nature.text is ("N2" | "N3" | "N6") {
    report.error(
      "00445",
      nature,
      en="\{nature.text} is too generic since 2021: use a detailed code such as \{nature.text}.1",
      it="\{nature.text} è troppo generico dal 2021: serve un codice di dettaglio come \{nature.text}.1",
    )
  }
  guard node.at("AliquotaIVA") is Some(rate_node) &&
    node.amount("AliquotaIVA") is Some(rate) else {
    return
  }
  match (rate.is_zero(), node.at("Natura")) {
    (true, None) =>
      report.error(
        missing,
        node,
        en="the VAT rate is zero, so <Natura> must say why",
        it="l'aliquota IVA è zero, quindi <Natura> deve indicare il motivo",
      )
    (false, Some(nature)) if kind != "TD16" || unwanted == "00414" =>
      report.error(
        unwanted,
        nature,
        en="<Natura> is only for a zero VAT rate, but the rate is \{rate}",
        it="<Natura> va usata solo con aliquota IVA zero, ma l'aliquota è \{rate}",
      )
    _ => ()
  }
  if !rate.is_zero() && rate < one_euro {
    report.error(
      "00424",
      rate_node,
      en="the VAT rate \{rate} must be written as a percentage: 22% is 22.00",
      it="l'aliquota IVA \{rate} va scritta in percentuale: il 22% è 22.00",
    )
  }
}

///|
fn check_withholding(
  report : Report,
  node : Node,
  document : Node,
  code : String,
) -> Unit {
  if node.at("Ritenuta") is Some(flag) && document.at("DatiRitenuta") is None {
    report.error(
      code,
      flag,
      en="withholding tax applies here, but the document has no <DatiRitenuta>",
      it="qui si applica la ritenuta, ma nel documento manca <DatiRitenuta>",
    )
  }
}

///|
fn check_discounts(report : Report, node : Node, code : String) -> Unit {
  for discount in node.all("ScontoMaggiorazione") {
    if discount.at("Percentuale") is None && discount.at("Importo") is None {
      report.error(
        code,
        discount,
        en="the discount or surcharge has neither <Percentuale> nor <Importo>",
        it="lo sconto o maggiorazione non ha né <Percentuale> né <Importo>",
      )
    }
  }
}

///|
/// The unit price after every discount and surcharge, one after the other.
/// When a discount has both an amount and a percentage, the official rules do
/// not say which one counts, so the caller tries both.
fn discounted_price(
  line : Node,
  price : Decimal,
  prefer_amount : Bool,
) -> Decimal {
  let mut price = price
  for discount in line.all("ScontoMaggiorazione") {
    let amount = discount.amount("Importo").map(Decimal::abs)
    let percent = discount.amount("Percentuale").map(p => price * p.percent())
    let change = match (amount, percent) {
      (Some(a), Some(p)) => if prefer_amount { a } else { p }
      (Some(a), None) => a
      (None, Some(p)) => p
      (None, None) => Decimal::from_int(0)
    }
    price = if discount.value("Tipo") == Some("SC") {
      price - change
    } else {
      price + change
    }
  }
  price
}

///|
fn check_line_total(report : Report, line : Node) -> Unit {
  guard line.at("PrezzoTotale") is Some(node) &&
    line.amount("PrezzoTotale") is Some(total) &&
    line.amount("PrezzoUnitario") is Some(price) else {
    return
  }
  let quantity = line.amount("Quantita").unwrap_or(Decimal::from_int(1))
  let expected = discounted_price(line, price, true) * quantity
  let other = discounted_price(line, price, false) * quantity
  fn close(expected : Decimal) -> Bool {
    (total - expected).abs().round(2) <= one_cent
  }

  if !close(expected) && !close(other) {
    report.error(
      "00423",
      node,
      en="the line total is \{total}, but price, quantity and discounts give \{expected.round(2)}",
      it="il totale della linea è \{total}, ma prezzo, quantità e sconti danno \{expected.round(2)}",
    )
  }
}

///|
/// Tax = taxable amount x rate, give or take one cent.
fn check_tax(report : Report, summary : Node) -> Unit {
  guard summary.at("Imposta") is Some(node) &&
    summary.amount("Imposta") is Some(tax) &&
    summary.amount("ImponibileImporto") is Some(base) &&
    summary.amount("AliquotaIVA") is Some(rate) else {
    return
  }
  let expected = (base * rate.percent()).round(2)
  if (tax - expected).abs() > one_cent {
    report.error(
      "00421",
      node,
      en="the tax is \{tax}, but \{rate}% of \{base} is \{expected}",
      it="l'imposta è \{tax}, ma il \{rate}% di \{base} è \{expected}",
    )
  }
  if summary.at("EsigibilitaIVA") is Some(due) &&
    due.text == "S" &&
    summary.value("Natura").unwrap_or("").has_prefix("N6") {
    report.error(
      "00420",
      due,
      en="split payment (S) cannot be combined with reverse charge (N6)",
      it="la scissione dei pagamenti (S) non è compatibile con l'inversione contabile (N6)",
    )
  }
  if summary.at("Natura") is Some(_) &&
    summary.at("RiferimentoNormativo") is None {
    report.add(
      Warning,
      "W03",
      summary,
      en="no VAT is charged, so <RiferimentoNormativo> should quote the law that allows it",
      it="non c'è IVA, quindi <RiferimentoNormativo> dovrebbe citare la norma che lo consente",
    )
  }
}

///|
/// The key that ties lines to their summary: the rate, and the reason when
/// the rate is zero. Two natures at zero have separate summaries.
fn rate_key(node : Node) -> String? {
  guard node.amount("AliquotaIVA") is Some(rate) else { return None }
  let rate = rate.round(2)
  if rate.is_zero() {
    Some("\{rate} \{node.value("Natura").unwrap_or("")}")
  } else {
    Some(rate.to_string())
  }
}

///|
/// Every rate used by lines and pension funds must have a summary, and the
/// amounts must add up to it, give or take one euro.
fn check_summaries(
  report : Report,
  goods : Node,
  items : Array[Node],
  summaries : Array[Node],
) -> Unit {
  let sums : Map[String, Decimal] = Map([])
  let rates : Map[String, Unit] = Map([])
  for item in items {
    let amount = if item.name == "DettaglioLinee" {
      "PrezzoTotale"
    } else {
      "ImportoContributoCassa"
    }
    // An unreadable amount is already an error; totals would only repeat it.
    guard rate_key(item) is Some(key) &&
      item.amount(amount) is Some(value) &&
      item.amount("AliquotaIVA") is Some(rate) else {
      return
    }
    sums[key] = sums.get(key).unwrap_or(Decimal::from_int(0)) + value
    rates[rate.round(2).to_string()] = ()
  }
  let bases : Map[String, (Node, Decimal)] = Map([])
  for summary in summaries {
    guard rate_key(summary) is Some(key) &&
      summary.at("ImponibileImporto") is Some(node) &&
      summary.amount("ImponibileImporto") is Some(base) else {
      return
    }
    // The rounding is part of the taxable amount but of no line.
    let base = base -
      summary.amount("Arrotondamento").unwrap_or(Decimal::from_int(0))
    bases[key] = match bases.get(key) {
      Some((first, sum)) => (first, sum + base)
      None => (node, base)
    }
  }
  if summaries.length() < rates.length() {
    report.error(
      "00419",
      goods,
      en="lines use \{rates.length()} VAT rates but there are only \{summaries.length()} <DatiRiepilogo>",
      it="le linee usano \{rates.length()} aliquote IVA ma ci sono solo \{summaries.length()} <DatiRiepilogo>",
    )
  }
  for key, sum in sums {
    match bases.get(key) {
      Some((node, base)) =>
        if (sum - base).abs() > one_euro {
          report.error(
            "00422",
            node,
            en="the taxable amount without rounding is \{base}, but lines and pension funds at \{key.trim()}% add up to \{sum}",
            it="l'imponibile senza arrotondamento è \{base}, ma linee e casse al \{key.trim()}% sommano \{sum}",
          )
        }
      None => {
        let nature = key.split_once(" ").map(pair => pair.1.to_owned())
        let (code, what) = match nature {
          Some(n) if n != "" => ("00444", "Natura \{n}")
          _ => ("00443", "\{key.trim()}%")
        }
        report.error(
          code,
          goods,
          en="lines or pension funds use \{what}, but no <DatiRiepilogo> does",
          it="linee o casse usano \{what}, ma nessun <DatiRiepilogo> lo riporta",
        )
      }
    }
  }
}

///|
/// SdI does not check the document total, but a wrong one is what the
/// customer pays.
fn check_total(
  report : Report,
  document : Node,
  summaries : Array[Node],
) -> Unit {
  guard document.at("ImportoTotaleDocumento") is Some(node) &&
    document.amount("ImportoTotaleDocumento") is Some(total) &&
    document.at("ScontoMaggiorazione") is None else {
    return
  }
  let mut expected = document
    .amount("Arrotondamento")
    .unwrap_or(Decimal::from_int(0))
  for summary in summaries {
    guard summary.amount("ImponibileImporto") is Some(base) &&
      summary.amount("Imposta") is Some(tax) else {
      return
    }
    expected = expected + base + tax
  }
  if total != expected {
    report.add(
      Warning,
      "W01",
      node,
      en="the document total is \{total}, but taxable amounts and tax add up to \{expected.round(2)}",
      it="il totale del documento è \{total}, ma imponibili e imposta sommano \{expected.round(2)}",
    )
  }
}

///|
/// Invoices without VAT above 77.47 euros normally carry a 2 euro stamp duty.
fn check_stamp(
  report : Report,
  document : Node,
  lines : Array[Node],
  kind : String,
) -> Unit {
  if document.at("DatiBollo") is Some(_) ||
    kind is ("TD16" | "TD17" | "TD18" | "TD19" | "TD28" | "TD29") {
    return
  }
  let mut sum = Decimal::from_int(0)
  for line in lines {
    if line.value("Natura") is Some("N2.1" | "N2.2" | "N3.5" | "N3.6" | "N4") &&
      line.amount("PrezzoTotale") is Some(total) {
      sum = sum + total
    }
  }
  if sum > { digits: 7747N, scale: 2, } {
    report.add(
      Warning,
      "W02",
      document,
      en="\{sum} euros are without VAT, above 77.47: a stamp duty in <DatiBollo> is probably due",
      it="\{sum} euro sono senza IVA, oltre 77,47: probabilmente serve il bollo in <DatiBollo>",
    )
  }
}

///|
/// Two invoices of the same file cannot share number and year. A credit note
/// may have the number of an invoice.
fn check_duplicates(report : Report, bodies : Array[Node]) -> Unit {
  let seen : Map[String, Int32] = Map([])
  for body in bodies {
    guard body.at("DatiGenerali/DatiGeneraliDocumento") is Some(document) &&
      document.at("Numero") is Some(number) &&
      document.value("Data") is Some(date) &&
      is_date(date) else {
      continue
    }
    let year = date[:4]
    let group = if document.value("TipoDocumento") == Some("TD04") {
      "credit note"
    } else {
      "invoice"
    }
    let key = "\{group} \{year} \{number.text}"
    match seen.get(key) {
      Some(line) =>
        report.error(
          "00409",
          number,
          en="number \"\{number.text}\" of \{year} is already used on line \{line} of this file",
          it="il numero \"\{number.text}\" del \{year} è già usato alla riga \{line} di questo file",
        )
      None => seen[key] = number.line
    }
  }
}
