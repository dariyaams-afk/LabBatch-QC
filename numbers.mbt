///|
/// Exact value = coefficient / 10^places. All exponents are bounded before
/// allocation. No binary floating-point conversion is used in comparisons.
priv struct Decimal {
  coefficient : BigInt
  places : Int32
}

///|
fn int_of(n : Int32) -> BigInt {
  BigInt::from_int(n)
}

///|
fn pow10(n : Int32) -> BigInt {
  if n == 0 {
    int_of(1)
  } else {
    int_of(10).pow(int_of(n))
  }
}

///|
fn Decimal::scaled(d : Decimal, places : Int32) -> BigInt {
  if d.places == places || d.coefficient.is_zero() {
    d.coefficient
  } else {
    d.coefficient * pow10(places - d.places)
  }
}

///|
/// Decimal grammar, including e/E, sign and a single optional decimal point.
/// Bound both field size and exponent to avoid allocating from unchecked text.
fn decimal(value : String, row : Int32) -> Result[Decimal, String] {
  if value.length() == 0 || value.length() > 96 {
    return Err("row \{row}: expected 1 to 96 characters in a number")
  }
  let mut sign = 1
  let mut digits = 0
  let mut places = 0
  let mut dot = false
  let mut after_e = false
  let mut exponent = 0
  let mut exp_negative = false
  let mut exp_digits = 0
  let mut allow_sign = true
  let buf = StringBuilder()
  for c in value {
    match c {
      '+' | '-' if allow_sign => {
        if after_e {
          exp_negative = c == '-'
        } else if c == '-' {
          sign = -1
        }
        allow_sign = false
      }
      '0'..<='9' => {
        allow_sign = false
        if after_e {
          exponent = exponent * 10 + c.to_int() - 48
          exp_digits += 1
          if exponent > 400 {
            return Err("row \{row}: decimal exponent exceeds 400")
          }
        } else {
          buf.write_char(c)
          digits += 1
          if dot {
            places += 1
          }
        }
      }
      '.' if !dot && !after_e => {
        dot = true
        allow_sign = false
      }
      'e' | 'E' if !after_e && digits > 0 => {
        after_e = true
        allow_sign = true
      }
      _ => return Err("row \{row}: invalid decimal number")
    }
  }
  if digits == 0 || (after_e && exp_digits == 0) {
    return Err("row \{row}: incomplete decimal number")
  }
  let coefficient = @string.parse_bigint(buf.to_string()[:], radix=10) catch {
    _ => return Err("row \{row}: invalid decimal digits")
  }
  let places = if exp_negative { places + exponent } else { places - exponent }
  let signed = if sign < 0 { -coefficient } else { coefficient }
  if signed.is_zero() {
    Ok({ coefficient: signed, places: 0, })
  } else if places < 0 {
    Ok({ coefficient: signed * pow10(-places), places: 0, })
  } else {
    Ok({ coefficient: signed, places, })
  }
}

///|
/// Scale a positive rational into a binary significand. The leading bit of a
/// normal binary64 is bit 52. Subnormals share the minimum step, 2^-1074.
fn scaled_parts(
  top : BigInt,
  bottom : BigInt,
  root : Bool,
) -> (BigInt, BigInt, Int32) {
  let mut e = top.bit_length() - bottom.bit_length()
  let below = if e < 0 { top << -e < bottom } else { top < bottom << e }
  if below {
    e -= 1
  }
  if root {
    e = e >> 1
  }
  e = e.max(-1022)
  let shift = (52 - e) * (if root { 2 } else { 1 })
  if shift >= 0 {
    (top << shift, bottom, e)
  } else {
    (top, bottom << -shift, e)
  }
}

///|
/// Round a positive significand at its exact midpoint, ties to even. Adding
/// the implicit bit also carries rounded-up powers of two into the exponent.
fn finish_significand(q : BigInt, comparison : Int32, e : Int32) -> Double {
  if e > 1023 {
    return @double.infinity
  }
  let mut bits = q.to_uint64()
  if comparison > 0 || (comparison == 0 && (bits & 1UL) != 0UL) {
    bits += 1UL
  }
  (((e + 1022).to_uint64() << 52) + bits).reinterpret_as_double()
}

///|
/// Division with only one binary64 rounding, including underflow/overflow.
fn quotient(num : BigInt, den : BigInt) -> Double {
  if num.is_zero() {
    return 0.0
  }
  let (a, b, e) = scaled_parts(num.abs(), den, false)
  let (q, r) = a.div_rem(b)
  let v = finish_significand(q, (r << 1).compare(b), e)
  if num.compare_int(0) < 0 {
    -v
  } else {
    v
  }
}

///|
/// Square root of a non-negative rational. Do not square small or large
/// floating-point values. The integer root here never needs more than 53 bits.
fn root_quotient(num : BigInt, den : BigInt) -> Double {
  if num.is_zero() {
    return 0.0
  }
  let (a, b, e) = scaled_parts(num, den, true)
  let whole = a / b
  let mut q = int_of(1) << ((whole.bit_length() + 1) / 2)
  while true {
    let next = (q + whole / q) >> 1
    if next >= q {
      break
    }
    q = next
    if q.is_zero() {
      break
    }
  }
  let boundary = (q << 1) + int_of(1)
  finish_significand(q, (a << 2).compare(b * boundary * boundary), e)
}

///|
/// Accept only non-negative decimal thresholds that survive round-tripping
/// through the public Double parameter. Never silently relax a user limit.
pub fn parse_rsd_limit(text : String) -> Result[Double, String] {
  guard decimal(text.trim().to_owned(), 0) is Ok(value) else {
    return Err("invalid RSD threshold")
  }
  let number = quotient(value.coefficient, pow10(value.places))
  if !number.is_finite() || number < 0.0 {
    return Err("RSD threshold must be finite and non-negative")
  }
  guard decimal(number.to_string(), 0) is Ok(back) else {
    return Err("invalid RSD threshold")
  }
  let p = back.places.max(value.places)
  if value.scaled(p) != back.scaled(p) {
    return Err("RSD threshold loses decimal precision")
  }
  Ok(number)
}
