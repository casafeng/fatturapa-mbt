///|
/// An exact decimal number, as amounts are written in an invoice.
///
/// Money is never converted to `Double`: 0.1 + 0.2 must be 0.3, or a correct
/// invoice could be reported as wrong. The value is `digits / 10^scale`.
struct Decimal {
  digits : @bigint.BigInt
  scale : Int32
}

///|
/// Read a decimal such as `-12.50`. Returns `None` for anything else,
/// including exponents, thousands separators and a decimal comma.
pub fn Decimal::parse(text : String) -> Decimal? {
  let digits = StringBuilder()
  let mut scale = 0
  let mut seen_point = false
  let mut count = 0
  for i, c in text {
    match c {
      '-' if i == 0 => digits.write_char('-')
      '+' if i == 0 => ()
      '.' if !seen_point && count > 0 => seen_point = true
      '0'..<='9' => {
        digits.write_char(c)
        count += 1
        if seen_point {
          scale += 1
        }
      }
      _ => return None
    }
  }
  guard count > 0 && !(seen_point && scale == 0) else { return None }
  let digits = @string.parse_bigint(digits.to_string()) catch {
    _ => return None
  }
  Some({ digits, scale, })
}

///|
/// The decimal for a whole number.
pub fn Decimal::from_int(n : Int32) -> Decimal {
  { digits: @bigint.BigInt::from_int(n), scale: 0, }
}

///|
fn pow10(n : Int32) -> @bigint.BigInt {
  let mut r = 1N
  for _ in 0..<n {
    r = r * 10N
  }
  r
}

///|
/// The digits of `self` written with `scale` decimals (`scale` never smaller).
fn Decimal::at_scale(self : Decimal, scale : Int32) -> @bigint.BigInt {
  self.digits * pow10(scale - self.scale)
}

///|
fn max(a : Int32, b : Int32) -> Int32 {
  if a > b {
    a
  } else {
    b
  }
}

///|
pub impl Add for Decimal with fn add(a, b) {
  let scale = max(a.scale, b.scale)
  { digits: a.at_scale(scale) + b.at_scale(scale), scale, }
}

///|
pub impl Neg for Decimal with fn neg(a) {
  { digits: -a.digits, scale: a.scale, }
}

///|
pub impl Sub for Decimal with fn sub(a, b) {
  a + -b
}

///|
pub impl Mul for Decimal with fn mul(a, b) {
  { digits: a.digits * b.digits, scale: a.scale + b.scale, }
}

///|
pub impl Eq for Decimal with fn equal(a, b) {
  (a - b).is_zero()
}

///|
pub impl Compare for Decimal with fn compare(a, b) {
  let scale = max(a.scale, b.scale)
  a.at_scale(scale).compare(b.at_scale(scale))
}

///|
pub fn Decimal::is_zero(self : Decimal) -> Bool {
  self.digits.is_zero()
}

///|
pub fn Decimal::abs(self : Decimal) -> Decimal {
  { digits: self.digits.abs(), scale: self.scale, }
}

///|
/// Divide by 100 exactly, by moving the decimal point.
pub fn Decimal::percent(self : Decimal) -> Decimal {
  { digits: self.digits, scale: self.scale + 2, }
}

///|
/// Round to `places` decimals. Halves move away from zero, so 5.945 becomes
/// 5.95 and -5.945 becomes -5.95.
pub fn Decimal::round(self : Decimal, places : Int32) -> Decimal {
  guard self.scale > places else {
    return { digits: self.at_scale(places), scale: places, }
  }
  let unit = pow10(self.scale - places)
  let (q, r) = self.digits.abs().div_rem(unit)
  let q = if r * 2N >= unit { q + 1N } else { q }
  { digits: if self.digits < 0N { -q } else { q }, scale: places, }
}

///|
/// The number in the same notation that `parse` reads.
pub fn Decimal::to_string(self : Decimal) -> String {
  let digits = self.digits.abs().to_string().pad_start(self.scale + 1, '0')
  let point = digits.length() - self.scale
  let sign = if self.digits < 0N { "-" } else { "" }
  let fraction = if self.scale > 0 { ".\{digits[point:]}" } else { "" }
  "\{sign}\{digits[:point]}\{fraction}"
}

///|
pub impl Show for Decimal with fn output(self, logger) {
  logger.write_string(self.to_string())
}
