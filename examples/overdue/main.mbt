///|
/// Two invoices received by the same company, reduced to what `read` needs.
fn invoice(
  number : String,
  seller : String,
  amount : String,
  due : String,
) -> String {
  let party = (role : String, name : String) => {
    "<\{role}><DatiAnagrafici><Anagrafica><Denominazione>\{name}</Denominazione></Anagrafica></DatiAnagrafici></\{role}>"
  }
  let header = party("CedentePrestatore", seller) +
    party("CessionarioCommittente", "Beta S.p.A.")
  (
    $|<FatturaElettronica>
    $|<FatturaElettronicaHeader>\{header}</FatturaElettronicaHeader>
    $|<FatturaElettronicaBody>
    $|<DatiGenerali><DatiGeneraliDocumento><TipoDocumento>TD01</TipoDocumento><Divisa>EUR</Divisa><Data>2026-11-02</Data><Numero>\{number}</Numero></DatiGeneraliDocumento></DatiGenerali>
    $|<DatiBeniServizi><DatiRiepilogo><AliquotaIVA>0.00</AliquotaIVA><ImponibileImporto>\{amount}</ImponibileImporto><Imposta>0.00</Imposta></DatiRiepilogo></DatiBeniServizi>
    $|<DatiPagamento><DettaglioPagamento><ModalitaPagamento>MP05</ModalitaPagamento><DataScadenzaPagamento>\{due}</DataScadenzaPagamento><ImportoPagamento>\{amount}</ImportoPagamento></DettaglioPagamento></DatiPagamento>
    $|</FatturaElettronicaBody>
    $|</FatturaElettronica>
  )
}

///|
/// List the payments that were due before a date, and add them up.
fn main {
  let today = "2026-12-29"
  let files = [
    invoice("17", "Alfa S.r.l.", "120.10", "2026-12-02"),
    invoice("230/B", "Gamma S.n.c.", "80.20", "2027-01-31"),
    invoice("9", "Delta S.r.l.", "0.20", "2026-12-28"),
  ]
  let mut sum = @fatturapa.Decimal::from_int(0)
  for file in files {
    let invoices = @fatturapa.read(file) catch {
      ReadError(reason) => {
        println("skipped: \{reason}")
        continue
      }
    }
    for invoice in invoices {
      for payment in invoice.payments {
        if payment.due_date is Some(due) && due < today {
          println(
            "\{due}  \{invoice.seller.name}, invoice \{invoice.number}: \{payment.amount}",
          )
          sum = sum + payment.amount
        }
      }
    }
  }
  println("overdue: \{sum}")
}
