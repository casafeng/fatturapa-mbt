///|
fn dec(text : String) -> @fatturapa.Decimal raise {
  match @fatturapa.Decimal::parse(text) {
    Some(d) => d
    None => fail("not a decimal: \{text}")
  }
}

///|
test "sums are exact where Double is not" {
  assert_eq((dec("0.1") + dec("0.2")).to_string(), "0.3")
  assert_true(dec("0.1") + dec("0.2") == dec("0.300"))
  assert_eq((dec("1.00") - dec("3.255")).to_string(), "-2.255")
}

///|
test "halves round away from zero" {
  assert_eq(dec("5.945").round(2).to_string(), "5.95")
  assert_eq(dec("-5.945").round(2).to_string(), "-5.95")
  assert_eq(dec("5.9449").round(2).to_string(), "5.94")
  assert_eq(dec("7").round(2).to_string(), "7.00")
  assert_eq(dec("-0.004").round(2).to_string(), "0.00")
}

///|
test "VAT of an amount" {
  assert_eq(
    (dec("27.00") * dec("22.00").percent()).round(2).to_string(),
    "5.94",
  )
}

///|
test "text that is not a plain decimal is refused" {
  for text in ["", "-", "1,50", "1.", ".5", "1e3", "1.2.3", " 1", "1 000"] {
    assert_true(@fatturapa.Decimal::parse(text) is None)
  }
}
