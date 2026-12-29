///|
/// Whether `text` is a well-formed partita IVA: 11 digits, the last of which
/// is a Luhn check digit. This does not say that the number was ever issued.
pub fn is_partita_iva(text : String) -> Bool {
  guard text.length() == 11 && text.all(c => c is ('0'..<='9')) else {
    return false
  }
  let mut sum = 0
  for i, c in text {
    let digit = c.to_int() - '0'.to_int()
    sum += if i % 2 == 0 {
      digit
    } else if digit > 4 {
      digit * 2 - 9
    } else {
      digit * 2
    }
  }
  sum % 10 == 0 && text != "00000000000"
}

///|
/// Whether `text` is a well-formed codice fiscale: the 16 characters of a
/// person, or the 11 digits given to a company. The name, date and place
/// encoded in it are not compared with anything.
pub fn is_codice_fiscale(text : String) -> Bool {
  if text.length() == 11 {
    return is_partita_iva(text)
  }
  has_codice_fiscale_shape(text) &&
  codice_fiscale_check(text) == text.get_char(15)
}

///|
/// Letters are expected where `A` is, digits where `0` is. When two people
/// would get the same code, digits are replaced by the letters LMNPQRSTUV
/// ("omocodia"), so those letters are accepted in place of digits.
fn has_codice_fiscale_shape(text : String) -> Bool {
  guard text.length() == 16 else { return false }
  let shape = "AAAAAA00A00A000A"
  for i, c in text {
    let fits = if shape[i] == 'A' {
      c is ('A'..<='Z')
    } else {
      c is ('0'..<='9') || "LMNPQRSTUV".contains_char(c)
    }
    if !fits {
      return false
    }
  }
  true
}

///|
/// Values of 0-9 and A-Z in the odd places (first, third, ...), from the
/// Ministry of Finance decree of 23 December 1976.
let odd_values : FixedArray[Int32] = [
  1, 0, 5, 7, 9, 13, 15, 17, 19, 21, 2, 4, 18, 20, 11, 3, 6, 8, 12, 14, 16, 10, 22,
  25, 24, 23,
]

///|
/// The control letter for the first 15 characters.
fn codice_fiscale_check(text : String) -> Char? {
  let mut sum = 0
  for i in 0..<15 {
    let code = text[i].to_int()
    // A digit has the same value as the letter in its place: 0 as A, 1 as B...
    let value = if code >= 'A'.to_int() {
      code - 'A'.to_int()
    } else {
      code - '0'.to_int()
    }
    sum += if i % 2 == 0 { odd_values[value] } else { value }
  }
  (sum % 26 + 'A'.to_int()).to_char()
}
