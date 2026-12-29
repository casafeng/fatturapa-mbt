///|
test "partita IVA" {
  assert_true(@fatturapa.is_partita_iva("01234567897"))
  assert_true(@fatturapa.is_partita_iva("12345678903"))
  for wrong in ["12345678901", "1234567890", "00000000000", "1234567890A", ""] {
    assert_false(@fatturapa.is_partita_iva(wrong))
  }
}

///|
test "codice fiscale" {
  // The usual specimen, and the same person after "omocodia".
  assert_true(@fatturapa.is_codice_fiscale("RSSMRA85T10A562S"))
  assert_true(@fatturapa.is_codice_fiscale("RSSMRA85T10A56NH"))
  assert_true(@fatturapa.is_codice_fiscale("12345678903"))
  for
    wrong in [
      "RSSMRA85T10A562T", "RSSMRA85T10A562", "rssmra85t10a562s", "RSSMRA85T1OA562S",
      "",
    ] {
    assert_false(@fatturapa.is_codice_fiscale(wrong))
  }
}
