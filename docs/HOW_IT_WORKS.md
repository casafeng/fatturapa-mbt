# How it works

An invoice goes through four steps. Each has its own file, and each can be read alone.

```text
bytes --decode--> text --parse_xml--> Node tree --check_schema, check_header, check_body--> Issues
                                          \------read------> Invoice
```

## 1. From bytes to a tree (`check.mbt`, `xml.mbt`)

`decode` reads the encoding named on the first line. Older programs still write
Latin-1 and Windows-1252, so those are supported beside UTF-8.

`parse_xml` is a small XML reader. It exists for two reasons: every `Node` keeps
the **line** it came from, so that a problem can be found in the file, and it
refuses `DOCTYPE`, which attackers use to make a parser read other files or fill
the memory. `set_paths` then gives each node its position, such as `DettaglioLinee[2]`.

## 2. The structure (`schema.mbt`, `schema_table.mbt`)

The official schema has 1,468 lines. `scripts/gen_schema.py` condenses it into two
tables of text: which fields each group has, and which values each field accepts.

```text
IdFiscale = IdPaese:Nazione IdCodice:Codice
Nazione = upper 2 2
```

`?`, `*` and `+` after a name mean optional, repeated, and repeated at least once.
`check_group` walks the children of a node and compares them with its line of the
table. When the agency publishes a new schema, the script makes a new table and the
rest of the code stays the same.

## 3. The SdI controls (`rules_header.mbt`, `rules_body.mbt`)

One function per subject: tax numbers, kinds of document, rates, line totals,
summaries. They skip a field that is missing or unreadable, because step 2 has
already reported it.

Three formulas matter most:

| Code | Rule | Tolerance |
| --- | --- | --- |
| 00423 | line total = (unit price, after each discount in turn) x quantity | 1 cent |
| 00421 | tax = taxable amount x rate, rounded to the cent | 1 cent |
| 00422 | taxable amount = sum of the lines at that rate + rounding | 1 euro |

Where the official documents disagree with each other, the check gives a warning
instead of an error (`must_differ` in `check_parties` is an example).

## 4. Amounts (`decimal.mbt`)

A `Decimal` is a whole number and a count of decimals: 12.50 is 1250 and 2. A
`Double` cannot hold 0.1 exactly, and an error of a millionth is enough to put a
correct invoice on the wrong side of a one-cent limit.

## Tax numbers (`tax_id.mbt`)

The last digit of a partita IVA and the last letter of a codice fiscale are computed
from the others. Recomputing them catches most typing mistakes, but does not say
whether the number was ever issued.
