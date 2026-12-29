# fatturapa

Check and read Italian e-invoices (FatturaPA) in MoonBit.

Nearly every invoice between Italian businesses is an XML file sent through the
tax agency's exchange system, SdI. If the file breaks a rule, SdI rejects it with
a code such as `00422`, and the invoice counts as never issued. This library finds
those problems before the file is sent. It gives the line, the field, SdI's own
code and an explanation in English or Italian.

**中文简介：** 用 MoonBit 编写的意大利电子发票（FatturaPA）检查与读取库。在发票提交给税务局
交换系统（SdI）之前，按官方 XML Schema 和 SdI 校验码检查文件，给出行号、字段、官方错误码和
英文／意大利文说明。金额全部使用精确十进制计算，除标准库外没有依赖。

## Try it

```sh
moon run --target native cmd/fatturapa -- testdata/broken.xml
```

```text
testdata/broken.xml:20: error 00306 .../DatiAnagrafici/CodiceFiscale: "RSSMRA85T10A562T" is not a valid codice fiscale: its control character is wrong
testdata/broken.xml:32: error 00425 .../DatiGeneraliDocumento/Numero: the invoice number "A" must contain at least one digit
testdata/broken.xml:40: error 00421 .../DatiRiepilogo[1]/Imposta: the tax is 21.00, but 22.00% of 100.00 is 22.00
```

(Shortened: the command prints the full path of each field, and more problems.)

| Option | Effect |
| --- | --- |
| `--italian` | explain in Italian |
| `--json` | print JSON, with both languages, for other programs |
| `--list` | print date, number, kind, parties and total of each invoice, separated by tabs |

The exit code is 0 when no invoice has errors, 1 when one does, and 2 when a file
cannot be read. The tool runs on the `native` and `wasm` targets.

## Use the library

```moonbit nocheck
// What is wrong with this invoice?
for issue in @fatturapa.check(xml, today="2026-12-29") {
  println(issue.to_text())
}

// Who has to be paid, how much and when?
for invoice in @fatturapa.read(xml) {
  for payment in invoice.payments {
    println("\{invoice.seller.name} \{payment.amount} \{payment.due_date}")
  }
}
```

- `check` and `check_bytes` return every problem. `is_rejected` says whether SdI
  would refuse the file.
- `read` returns number, date, parties, taxes and payments. Any other field is
  reachable by path: `invoice.node.value("DatiGenerali/DatiDDT/NumeroDDT")`.
- `Decimal`, `is_partita_iva` and `is_codice_fiscale` are useful on their own.

`examples/overdue` lists overdue payments: `moon run examples/overdue`.
The library itself runs on every target.

## What is checked

**Structure (00200).** Every field, its order, length, characters and allowed
codes, following the official schema 1.2.4.

**SdI controls.** 00300-00306, 00313, 00400, 00401, 00403, 00409, 00411,
00413-00415, 00417-00425, 00427-00430, 00437, 00438, 00443-00445, 00471-00476.

**Warnings of this library**, for things SdI accepts:

| Code | Meaning |
| --- | --- |
| W01 | the document total differs from taxable amounts plus tax |
| W02 | more than 77.47 euros without VAT and no stamp duty |
| W03 | a zero rate without the law that allows it |

**What it cannot tell you.** An empty result is not a guarantee. Some controls
need data only the tax agency has: whether a VAT number exists, whether the
invoice was already sent, whether the recipient code is active. Simplified
invoices (FSM10), signatures and signed `.p7m` files are not supported.

## How it was tested

- `moon test --target all`: every control code above has a test that triggers it,
  and the tolerances are tested on both sides of the limit.
- `scripts/compare_schema.py` damages the official samples at random and compares
  the structure check with libxml2 running the official schema. Over 30,001 files,
  of which the schema accepts 9,546, the two agreed on every one.
- The official samples are in `testdata/`. They do not pass: they contain made-up
  tax numbers, and in FPR02 and FPR03 the taxable amount (27.00) does not match the
  lines (25.00).

The SdI controls were not compared with another implementation or with SdI.

## How it works

See [docs/HOW_IT_WORKS.md](docs/HOW_IT_WORKS.md).

## Sources and credits

- Schema 1.2.4 and the six `testdata/official_*.xml` samples are published by
  Agenzia delle Entrate and [FatturaPA](https://www.fatturapa.gov.it). They were
  taken from the copy in [ph-fatturapa](https://github.com/phax/ph-fatturapa).
- The conditions and tolerances of the SdI controls come mainly from the
  documentation of [fattura-elettronica-ts](https://github.com/nicorini/fattura-elettronica-ts)
  (MIT), which cites the agency's documents page by page. Several were also compared
  with version 1.10 of the agency's technical specification. No code was copied.

Apache-2.0. Not affiliated with Agenzia delle Entrate.

## Use of AI

The code, tests and documentation were written with Claude, an AI model by
Anthropic, under the direction of the author.
