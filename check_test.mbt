///|
/// A correct invoice: two lines at 22% and one exempt under article 10.
let good : String =
  #|<?xml version="1.0" encoding="UTF-8"?>
  #|<p:FatturaElettronica versione="FPR12" xmlns:p="http://ivaservizi.agenziaentrate.gov.it/docs/xsd/fatture/v1.2">
  #|<FatturaElettronicaHeader>
  #|<DatiTrasmissione>
  #|<IdTrasmittente><IdPaese>IT</IdPaese><IdCodice>01234567897</IdCodice></IdTrasmittente>
  #|<ProgressivoInvio>00001</ProgressivoInvio>
  #|<FormatoTrasmissione>FPR12</FormatoTrasmissione>
  #|<CodiceDestinatario>ABC1234</CodiceDestinatario>
  #|</DatiTrasmissione>
  #|<CedentePrestatore>
  #|<DatiAnagrafici>
  #|<IdFiscaleIVA><IdPaese>IT</IdPaese><IdCodice>01234567897</IdCodice></IdFiscaleIVA>
  #|<Anagrafica><Denominazione>Alfa S.r.l.</Denominazione></Anagrafica>
  #|<RegimeFiscale>RF01</RegimeFiscale>
  #|</DatiAnagrafici>
  #|<Sede><Indirizzo>Via Roma 1</Indirizzo><CAP>00100</CAP><Comune>Roma</Comune><Provincia>RM</Provincia><Nazione>IT</Nazione></Sede>
  #|</CedentePrestatore>
  #|<CessionarioCommittente>
  #|<DatiAnagrafici>
  #|<CodiceFiscale>RSSMRA85T10A562S</CodiceFiscale>
  #|<Anagrafica><Nome>Mario</Nome><Cognome>Rossi</Cognome></Anagrafica>
  #|</DatiAnagrafici>
  #|<Sede><Indirizzo>Via Torino 2</Indirizzo><CAP>20100</CAP><Comune>Milano</Comune><Nazione>IT</Nazione></Sede>
  #|</CessionarioCommittente>
  #|</FatturaElettronicaHeader>
  #|<FatturaElettronicaBody>
  #|<DatiGenerali>
  #|<DatiGeneraliDocumento>
  #|<TipoDocumento>TD01</TipoDocumento>
  #|<Divisa>EUR</Divisa>
  #|<Data>2026-12-29</Data>
  #|<Numero>42/A</Numero>
  #|<ImportoTotaleDocumento>160.50</ImportoTotaleDocumento>
  #|</DatiGeneraliDocumento>
  #|</DatiGenerali>
  #|<DatiBeniServizi>
  #|<DettaglioLinee><NumeroLinea>1</NumeroLinea><Descrizione>Sedie</Descrizione><Quantita>3.00</Quantita><PrezzoUnitario>30.00</PrezzoUnitario><PrezzoTotale>90.00</PrezzoTotale><AliquotaIVA>22.00</AliquotaIVA></DettaglioLinee>
  #|<DettaglioLinee><NumeroLinea>2</NumeroLinea><Descrizione>Trasporto</Descrizione><PrezzoUnitario>10.00</PrezzoUnitario><PrezzoTotale>10.00</PrezzoTotale><AliquotaIVA>22.00</AliquotaIVA></DettaglioLinee>
  #|<DettaglioLinee><NumeroLinea>3</NumeroLinea><Descrizione>Corso</Descrizione><PrezzoUnitario>38.50</PrezzoUnitario><PrezzoTotale>38.50</PrezzoTotale><AliquotaIVA>0.00</AliquotaIVA><Natura>N4</Natura></DettaglioLinee>
  #|<DatiRiepilogo><AliquotaIVA>22.00</AliquotaIVA><ImponibileImporto>100.00</ImponibileImporto><Imposta>22.00</Imposta></DatiRiepilogo>
  #|<DatiRiepilogo><AliquotaIVA>0.00</AliquotaIVA><Natura>N4</Natura><ImponibileImporto>38.50</ImponibileImporto><Imposta>0.00</Imposta><RiferimentoNormativo>art. 10 DPR 633/72</RiferimentoNormativo></DatiRiepilogo>
  #|</DatiBeniServizi>
  #|<DatiPagamento><CondizioniPagamento>TP02</CondizioniPagamento><DettaglioPagamento><ModalitaPagamento>MP05</ModalitaPagamento><DataScadenzaPagamento>2027-01-31</DataScadenzaPagamento><ImportoPagamento>160.50</ImportoPagamento><IBAN>IT60X0542811101000000123456</IBAN></DettaglioPagamento></DatiPagamento>
  #|</FatturaElettronicaBody>
  #|</p:FatturaElettronica>

///|
/// The correct invoice with some pieces of text replaced. Each piece must be
/// there, so that a test cannot pass by changing nothing.
fn change(edits : Array[(String, String)]) -> String raise {
  let mut xml = good
  for edit in edits {
    let (old, new) = edit
    guard xml.contains(old) else { fail("not in the invoice: \{old}") }
    xml = xml.replace_all(old~, new~)
  }
  xml
}

///|
/// The codes found, each followed by `!` if SdI would reject the file.
fn codes(xml : String) -> Array[String] {
  @fatturapa.check(xml, today="2026-12-29").map(issue => {
    issue.code + (if issue.severity == Error { "!" } else { "" })
  })
}

///|
#callsite(autofill(loc))
fn expect(
  edits : Array[(String, String)],
  expected : Array[String],
  loc~ : SourceLoc,
) -> Unit raise {
  assert_eq(codes(change(edits)), expected, loc~)
}

///|
test "a correct invoice has no problems" {
  expect([], [])
}

///|
let buyer_code = "<CodiceFiscale>RSSMRA85T10A562S</CodiceFiscale>"

///|
fn buyer_vat(country : String, number : String) -> (String, String) {
  (
    buyer_code,
    "<IdFiscaleIVA><IdPaese>\{country}</IdPaese><IdCodice>\{number}</IdCodice></IdFiscaleIVA>",
  )
}

///|
fn seller_vat(country : String, number : String) -> (String, String) {
  (
    "<DatiAnagrafici>\n<IdFiscaleIVA><IdPaese>IT</IdPaese><IdCodice>01234567897<",
    "<DatiAnagrafici>\n<IdFiscaleIVA><IdPaese>\{country}</IdPaese><IdCodice>\{number}<",
  )
}

///|
fn kind(code : String) -> (String, String) {
  (">TD01<", ">\{code}<")
}

///|
test "sender, seller and buyer numbers" {
  let sender = "<IdTrasmittente><IdPaese>IT</IdPaese><IdCodice>01234567897"
  expect(
    [(sender, "<IdTrasmittente><IdPaese>IT</IdPaese><IdCodice>01234567890")],
    ["00300!"],
  )
  expect(
    [
      (
        sender, "<IdTrasmittente><IdPaese>IT</IdPaese><IdCodice>RSSMRA85T10A562S",
      ),
    ],
    [],
  )
  expect([(sender, "<IdTrasmittente><IdPaese>DE</IdPaese><IdCodice>123")], [])
  expect([seller_vat("IT", "01234567890")], ["00301!"])
  let with_code = "</IdFiscaleIVA>\n<CodiceFiscale>RSSMRA85T10A562T</CodiceFiscale>\n<Anagrafica><Denominazione>Alfa"
  expect([("</IdFiscaleIVA>\n<Anagrafica><Denominazione>Alfa", with_code)], [
    "00302!",
  ])
  let agent = (number : String, code : String) => {
    "</CedentePrestatore>\n<RappresentanteFiscale><DatiAnagrafici><IdFiscaleIVA><IdPaese>IT</IdPaese><IdCodice>\{number}</IdCodice></IdFiscaleIVA><CodiceFiscale>\{code}</CodiceFiscale><Anagrafica><Denominazione>Beta</Denominazione></Anagrafica></DatiAnagrafici></RappresentanteFiscale>"
  }
  expect([("</CedentePrestatore>", agent("12345678903", "12345678903"))], [])
  expect([("</CedentePrestatore>", agent("12345678901", "12345678901"))], [
    "00303!", "00304!",
  ])
  expect([buyer_vat("IT", "12345678903")], [])
  expect([buyer_vat("IT", "12345678901")], ["00305!"])
  expect([("A562S", "A562T")], ["00306!"])
  let (_, vat) = buyer_vat("IT", "12345678903")
  expect(
    [(buyer_code, vat + "<CodiceFiscale>RSSMRA85T10A562T</CodiceFiscale>")],
    ["00306"],
  )
  expect([(buyer_code, "")], ["00417!"])
}

///|
test "recipient and format" {
  expect([(">ABC1234<", ">ABC123<")], ["00427!"])
  expect([(">FPR12<", ">FPA12<"), (">ABC1234<", ">ABC123<")], ["00428!"])
  expect([(">ABC1234<", ">XXXXXXX<")], ["00313!"])
  expect([(">ABC1234<", ">XXXXXXX<"), buyer_vat("DE", "123456789")], [])
}

///|
test "document kinds against the parties" {
  let same = buyer_vat("IT", "01234567897")
  let other = buyer_vat("IT", "12345678903")
  expect([kind("TD20"), same], ["00471!"])
  expect([same], ["00471"])
  expect([kind("TD27"), other], ["00472"])
  expect([kind("TD27"), same], [])
  expect([kind("TD17"), other], ["00473!"])
  expect([kind("TD17"), other, seller_vat("FR", "123")], [])
  expect([kind("TD29"), other, seller_vat("FR", "123")], ["00473!"])
  expect([kind("TD20")], ["00475!"])
  expect([seller_vat("FR", "123"), buyer_vat("DE", "123")], ["00476!"])
  // An invoice to yourself, first between two parties, then with exempt goods.
  let exempt = [
    ("<Natura>N4</Natura>", ""),
    ("0.00</AliquotaIVA>", "10.00</AliquotaIVA>"),
    ("<Imposta>0.00", "<Imposta>3.85"),
    ("<ImportoTotaleDocumento>160.50", "<ImportoTotaleDocumento>164.35"),
  ]
  expect([kind("TD21"), other, ..exempt], ["00472!"])
  expect([kind("TD21"), same, ..exempt], [])
  expect([kind("TD21"), same], ["00474!"])
}

///|
test "number and dates" {
  expect([(">42/A<", ">A<")], ["00425!"])
  expect([(">2026-12-29<", ">2026-12-30<")], ["00403!"])
  let link = "</DatiGeneraliDocumento>\n<DatiFattureCollegate><IdDocumento>7</IdDocumento><Data>2026-12-30</Data></DatiFattureCollegate>"
  expect([("</DatiGeneraliDocumento>", link)], ["00418"])
  expect([("</DatiGeneraliDocumento>", link), kind("TD04")], ["00418!"])
}

///|
test "a file with several invoices" {
  let start = good.find("<FatturaElettronicaBody>").unwrap()
  let end = good.find("</p:FatturaElettronica>").unwrap()
  let body = good[start:end].to_owned()
  let two = (second : String) => {
    good.replace(
      old="</p:FatturaElettronica>",
      new=second + "</p:FatturaElettronica>",
    )
  }
  let issues = @fatturapa.check(two(body))
  assert_eq(issues.map(i => i.code), ["00409"])
  assert_eq(
    issues[0].path,
    "FatturaElettronicaBody[2]/DatiGenerali/DatiGeneraliDocumento/Numero",
  )
  assert_eq(codes(two(body.replace(old="42/A", new="43/A"))), [])
  assert_eq(codes(two(body.replace(old="TD01", new="TD04"))), [])
  assert_eq(codes(two(body.replace(old="2026-12-29", new="2025-12-29"))), [])
}

///|
test "zero rates and their reason" {
  let line_nature = "0.00</AliquotaIVA><Natura>N4</Natura></DettaglioLinee>"
  let summary_nature = "0.00</AliquotaIVA><Natura>N4</Natura><Imponibile"
  // Without its reason a line no longer matches its summary either.
  expect([(line_nature, "0.00</AliquotaIVA></DettaglioLinee>")], [
    "00443!", "00400!",
  ])
  expect(
    [
      (
        "10.00</PrezzoTotale><AliquotaIVA>22.00</AliquotaIVA>", "10.00</PrezzoTotale><AliquotaIVA>22.00</AliquotaIVA><Natura>N4</Natura>",
      ),
    ],
    ["00401!"],
  )
  expect([(summary_nature, "0.00</AliquotaIVA><Imponibile")], [
    "00444!", "00429!",
  ])
  expect(
    [
      (
        "22.00</AliquotaIVA><Imponibile", "22.00</AliquotaIVA><Natura>N4</Natura><Imponibile",
      ),
    ],
    ["W03", "00430!"],
  )
  expect([("<Natura>N4<", "<Natura>N2<")], ["00445!", "00445!"])
  expect(
    [("<RiferimentoNormativo>art. 10 DPR 633/72</RiferimentoNormativo>", "")],
    ["W03"],
  )
}

///|
test "rates and amounts" {
  expect([("22.00</AliquotaIVA>", "0.22</AliquotaIVA>")], [
    "00424!", "00424!", "00421!", "00424!",
  ])
  // One cent of difference on the tax is accepted, two are not.
  let tax = "<Imposta>22.00"
  let total = "Documento>160.5"
  expect([(tax, "<Imposta>22.01"), (total, "Documento>160.51")], ["00200!"])
  let total = "Documento>160.50"
  expect([(tax, "<Imposta>22.01"), (total, "Documento>160.51")], [])
  expect([(tax, "<Imposta>22.02"), (total, "Documento>160.52")], ["00421!"])
  // One euro of difference on the taxable amount is accepted.
  let base = "<ImponibileImporto>100.00</ImponibileImporto><Imposta>22.00"
  expect(
    [
      (base, "<ImponibileImporto>101.00</ImponibileImporto><Imposta>22.22"),
      (total, "Documento>161.72"),
    ],
    [],
  )
  expect(
    [
      (base, "<ImponibileImporto>101.01</ImponibileImporto><Imposta>22.22"),
      (total, "Documento>161.73"),
    ],
    ["00422!"],
  )
  // A declared rounding explains the difference.
  expect(
    [
      (
        base, "<Arrotondamento>5.00</Arrotondamento><ImponibileImporto>105.00</ImponibileImporto><Imposta>23.10",
      ),
      (total, "Documento>166.60"),
    ],
    [],
  )
  expect([("90.00</PrezzoTotale>", "90.01</PrezzoTotale>")], [])
  expect([("90.00</PrezzoTotale>", "90.02</PrezzoTotale>")], ["00423!"])
  expect([(total, "Documento>160.51")], ["W01"])
}

///|
test "a rate without a summary" {
  expect(
    [
      (
        "10.00</PrezzoTotale><AliquotaIVA>22.00", "10.00</PrezzoTotale><AliquotaIVA>10.00",
      ),
    ],
    ["00419!", "00443!", "00422!"],
  )
  expect(
    [
      (
        "<AliquotaIVA>0.00</AliquotaIVA><Natura>N4</Natura></Dett", "<AliquotaIVA>0.00</AliquotaIVA><Natura>N1</Natura></Dett",
      ),
    ],
    ["00444!"],
  )
}

///|
test "discounts" {
  let price = "30.00</PrezzoUnitario><PrezzoTotale>90.00"
  let line = (discounts : String, total : String) => {
    (price, "30.00</PrezzoUnitario>\{discounts}<PrezzoTotale>\{total}")
  }
  let ten_percent = "<ScontoMaggiorazione><Tipo>SC</Tipo><Percentuale>10.00</Percentuale></ScontoMaggiorazione>"
  let two_euros = "<ScontoMaggiorazione><Tipo>SC</Tipo><Importo>2.00</Importo></ScontoMaggiorazione>"
  let surcharge = "<ScontoMaggiorazione><Tipo>MG</Tipo><Percentuale>10.00</Percentuale></ScontoMaggiorazione>"
  // The sums below no longer match the summary, hence 00422, except where a
  // discount and a surcharge nearly cancel out: 30 x 1.1 x 0.9 x 3 = 89.10.
  expect([line(ten_percent, "81.00")], ["00422!"])
  expect([line(two_euros, "84.00")], ["00422!"])
  // One after the other: (30 - 10%) - 2 = 25.
  expect([line(ten_percent + two_euros, "75.00")], ["00422!"])
  expect([line(surcharge + ten_percent, "89.10")], [])
  expect([line(surcharge + ten_percent, "90.00")], ["00423!"])
  // With both an amount and a percentage, either reading is accepted.
  let both = "<ScontoMaggiorazione><Tipo>SC</Tipo><Percentuale>0.50</Percentuale><Importo>0.20</Importo></ScontoMaggiorazione>"
  expect([line(both, "89.40")], [])
  expect([line(both, "89.55")], [])
  expect([line(both, "90.00")], ["00423!"])
  let empty = "<ScontoMaggiorazione><Tipo>SC</Tipo></ScontoMaggiorazione>"
  expect([line(empty, "90.00")], ["00438!"])
  expect([("<ImportoTotaleDocumento>", "\{empty}<ImportoTotaleDocumento>")], [
    "00437!",
  ])
}

///|
test "withholding tax and pension funds" {
  let first = "90.00</PrezzoTotale><AliquotaIVA>22.00</AliquotaIVA>"
  expect([(first, first + "<Ritenuta>SI</Ritenuta>")], ["00411!"])
  let withheld = "<DatiRitenuta><TipoRitenuta>RT01</TipoRitenuta><ImportoRitenuta>18.00</ImportoRitenuta><AliquotaRitenuta>20.00</AliquotaRitenuta><CausalePagamento>A</CausalePagamento></DatiRitenuta>"
  let document = "<ImportoTotaleDocumento>"
  expect(
    [
      (first, first + "<Ritenuta>SI</Ritenuta>"),
      (document, withheld + document),
    ],
    [],
  )
  let fund = (rest : String) => {
    (
      document,
      "<DatiCassaPrevidenziale><TipoCassa>TC22</TipoCassa><AlCassa>4.00</AlCassa><ImportoContributoCassa>0.80</ImportoContributoCassa>\{rest}</DatiCassaPrevidenziale>\{document}",
    )
  }
  expect([fund("<AliquotaIVA>22.00</AliquotaIVA>")], [])
  expect([fund("<AliquotaIVA>22.00</AliquotaIVA><Ritenuta>SI</Ritenuta>")], [
    "00415!",
  ])
  expect([fund("<AliquotaIVA>22.00</AliquotaIVA><Natura>N4</Natura>")], [
    "00414!",
  ])
  expect([fund("<AliquotaIVA>0.00</AliquotaIVA>")], ["00413!", "00443!"])
}

///|
test "split payment and reverse charge" {
  expect(
    [
      ("<Natura>N4<", "<Natura>N6.1<"),
      (
        "0.00</Imposta><Rif", "0.00</Imposta><EsigibilitaIVA>S</EsigibilitaIVA><Rif",
      ),
    ],
    ["00420!"],
  )
}

///|
test "stamp duty" {
  let exempt = [
    ("38.50</Prezzo", "77.48</Prezzo"),
    ("38.50</Imponibile", "77.48</Imponibile"),
    ("Documento>160.50", "Documento>199.48"),
  ]
  expect(exempt, ["W02"])
  let stamp = "<DatiBollo><BolloVirtuale>SI</BolloVirtuale></DatiBollo><ImportoTotaleDocumento>"
  expect([..exempt, ("<ImportoTotaleDocumento>", stamp)], [])
}

///|
test "files that are not an ordinary invoice" {
  assert_eq(codes(""), ["00200!"])
  assert_eq(codes("<a/>"), ["00200!"])
  assert_eq(codes("<FatturaElettronicaSemplificata/>"), ["00200!"])
  expect([("fatture/v1.2", "fatture/v9")], ["00200!"])
  expect([("versione=\"FPR12\"", "")], ["00200!", "00428!"])
}

///|
test "the structure is checked with the line of each problem" {
  let issues = @fatturapa.check(
    change([
      ("<Comune>Milano</Comune>", "<Citta>Milano</Citta>"),
      (">20100<", ">2010<"),
      ("Sedie", "Sedie 50 €"),
    ]),
  )
  assert_eq(issues.map(i => i.line), [23, 23, 23, 37])
  assert_eq(
    issues[3].to_text(),
    "37: error 00200 FatturaElettronicaBody/DatiBeniServizi/DettaglioLinee[1]/Descrizione: <Descrizione> is \"Sedie 50 €\" but must have 1-1000 characters of the Latin-1 set (no €, curly quotes or emoji)",
  )
}

///|
test "corners of the schema" {
  // The schema has a default for an empty country, and 24:00 ends a day.
  expect([("<Nazione>IT</Nazione>", "<Nazione></Nazione>")], [])
  let pickup = (time : String) => {
    (
      "</DatiGeneraliDocumento>",
      "</DatiGeneraliDocumento>\n<DatiTrasporto><DataOraRitiro>\{time}</DataOraRitiro></DatiTrasporto>",
    )
  }
  expect([pickup("2026-12-29T24:00:00")], [])
  expect([pickup("2026-12-29T24:00:01")], ["00200!"])
  expect([(">2026-12-29<", ">2026-02-29<")], ["00200!"])
  // Fields in the wrong order, repeated, missing and unknown.
  expect(
    [
      (
        "<Divisa>EUR</Divisa>\n<Data>2026-12-29</Data>", "<Data>2026-12-29</Data>\n<Divisa>EUR</Divisa>",
      ),
    ],
    ["00200!"],
  )
  expect(
    [("<Divisa>EUR</Divisa>", "<Divisa>EUR</Divisa><Divisa>EUR</Divisa>")],
    ["00200!"],
  )
  expect([("<Divisa>EUR</Divisa>", "")], ["00200!"])
  expect([("<Divisa>EUR</Divisa>", "<Divisa>EUR</Divisa><Valuta/>")], ["00200!"])
  expect([("<Nome>Mario</Nome>", "")], ["00200!"])
}

///|
test "bytes in the encodings that invoices use" {
  let latin = change([("UTF-8", "ISO-8859-1"), ("Sedie", "Caff\u{E8}")])
  let bytes = Bytes::from_iter(latin.iter().map(c => c.to_int().to_byte()))
  assert_eq(@fatturapa.check_bytes(bytes), [])
  assert_eq(@fatturapa.decode(bytes), Some(latin))
  let cp1252 = b"<?xml version='1.0' encoding='windows-1252'?><a>\x80 \xE8</a>"
  assert_eq(
    @fatturapa.decode(cp1252),
    Some("<?xml version='1.0' encoding='windows-1252'?><a>€ è</a>"),
  )
  // Declared UTF-8 but saved as Latin-1.
  assert_true(@fatturapa.decode(b"<?xml version='1.0'?><a>\xE8</a>") is None)
  assert_true(
    @fatturapa.decode(b"<?xml version='1.0' encoding='utf-16'?><a/>") is None,
  )
}

///|
test "both languages and JSON" {
  let issues = @fatturapa.check(change([(">42/A<", ">A<")]))
  assert_eq(
    issues[0].to_text(language=Italian),
    "32: errore 00425 FatturaElettronicaBody/DatiGenerali/DatiGeneraliDocumento/Numero: il numero della fattura \"A\" deve contenere almeno una cifra",
  )
  json_inspect(issues, content=[
    {
      "code": "00425",
      "severity": "error",
      "path": "FatturaElettronicaBody/DatiGenerali/DatiGeneraliDocumento/Numero",
      "line": 32,
      "english": "the invoice number \"A\" must contain at least one digit",
      "italian": "il numero della fattura \"A\" deve contenere almeno una cifra",
    },
  ])
}

///|
test "reading an invoice" {
  let invoices = @fatturapa.read(good)
  assert_eq(invoices.length(), 1)
  let invoice = invoices[0]
  assert_eq(invoice.number, "42/A")
  assert_eq(invoice.seller.name, "Alfa S.r.l.")
  assert_eq(invoice.seller.vat_number, Some("IT01234567897"))
  assert_eq(invoice.buyer.name, "Mario Rossi")
  assert_eq(invoice.buyer.vat_number, None)
  assert_eq(invoice.total.to_string(), "160.50")
  assert_eq(invoice.taxes.map(t => t.tax.to_string()), ["22.00", "0.00"])
  assert_eq(invoice.payments[0].due_date, Some("2027-01-31"))
  // Without a written total, it is added up.
  let bare = change([
    ("<ImportoTotaleDocumento>160.50</ImportoTotaleDocumento>", ""),
  ])
  assert_eq(@fatturapa.read(bare)[0].total.to_string(), "160.50")
}

///|
test "reading says what is missing" {
  let xml = change([("<Divisa>EUR</Divisa>", "")])
  let reason = try @fatturapa.read(xml) catch {
    ReadError(reason) => reason
  } noraise {
    _ => "nothing is missing"
  }
  assert_eq(
    reason, "line 26: <FatturaElettronicaBody> has no <DatiGenerali/DatiGeneraliDocumento/Divisa>",
  )
}
