///|
/// Explicit assertion about the fixed straight-line experiment. Errors must
/// be independent normal with variance sigma^2 / w, including the new sample.
/// The WLS argument is the relative precision of EACH new reading, expressed
/// on the scale of the original input weights, not the diagnostic scale.
pub(all) enum CalibrationNoise {
  Unconfirmed
  IndependentNormalEqualVariance
  IndependentNormalKnownPrecisions(String)
}

///|
/// Single-use 95% inverse prediction interval. The bounds are rounded outward.
/// No interval is returned if the entire set is not inside the calibrated span.
#derive(Debug, ToJson)
pub struct InverseInterval {
  curve_id : String
  estimate : Double
  lower : Double
  upper : Double
  df : Int32
  readings : Int32
  critical_t : String
  sample_weight : String
}

///|
/// For a positive leading coefficient, the inverted prediction band is
/// a X^2 + 2 b X + c <= 0, where X = x * 10^x_places. Store b^2 - ac.
priv struct Band {
  a : BigInt
  b : BigInt
  disc : BigInt
}

///|
/// Is X = num/den on or beyond the chosen root? Check the side of the
/// vertex *before* squaring to avoid accepting the opposite ray.
fn Band::outside(self : Band, num : BigInt, den : BigInt, lower : Bool) -> Bool {
  let v = self.a * num + self.b * den
  let side = v.compare_int(0)
  if (lower && side > 0) || (!lower && side < 0) {
    return false
  }
  v * v >= self.disc * den * den
}

///|
/// Nonnegative finite IEEE encodings are ordered. Search the 63-bit lattice
/// for floor(lower) or ceil(upper). No cancellation-prone quadratic formula,
/// decimal-to-Double root comparison or floating-point square root is used.
fn Band::outer_float(self : Band, qx : BigInt, lower : Bool) -> Double {
  let mut lo = 0UL
  let mut hi = 0x7fefffffffffffffUL
  while lo < hi {
    let mid = lo + ((hi - lo + (if lower { 1UL } else { 0UL })) >> 1)
    let exponent = (mid >> 52).to_int()
    let fraction = mid & 0xfffffffffffffUL
    let significand = if exponent == 0 {
      fraction
    } else {
      fraction + (1UL << 52)
    }
    let shift = exponent.max(1) - 1075
    let num = BigInt::from_uint64(significand) * qx
    let beyond = self.outside(
      num << shift.max(0),
      int_of(1) << (-shift).max(0),
      lower,
    )
    if lower {
      if beyond {
        lo = mid
      } else {
        hi = mid - 1UL
      }
    } else if beyond {
      hi = mid
    } else {
      lo = mid + 1UL
    }
  }
  lo.reinterpret_as_double()
}

///|
/// Invert a two-sided Student-t prediction band at a single unknown x.
/// Supply all unselected decimal readings of ONE sample. Never reuse this
/// as a simultaneous interval or after selecting levels/weights by fit.
/// See docs/INTERVAL.md for the derivation, assumptions and failure reasons.
pub fn Calibration::inverse_interval95(
  self : Calibration,
  responses : Array[String],
  noise~ : CalibrationNoise,
) -> Result[InverseInterval, String] {
  let weighted = self.standards[0].weight is Some(_)
  let precision = match noise {
    Unconfirmed => return Err("unconfirmed_error_model")
    IndependentNormalEqualVariance if !weighted => "1"
    IndependentNormalKnownPrecisions(w) if weighted => w
    _ => return Err("calibration_noise_mismatch")
  }
  let weight = match read_weight(precision, 0) {
    Ok(w) => w
    Err(_) => return Err("invalid_sample_precision")
  }
  if responses.is_empty() {
    return Err("no_sample_readings")
  }
  let df = self.fit.n - 2
  if df < 1 || df > student975.length() {
    return Err("unsupported_df: expected 1..128")
  }
  let critical_t = student975[df - 1]
  guard decimal(critical_t, 0) is Ok(t) else {
    return Err("invalid_critical_value")
  }
  let values = []
  let mut places = self.model.y_places
  for i, response in responses {
    match read_decimal(response, i + 1, "response") {
      Ok((value, _)) => {
        places = places.max(value.places)
        values.push(value)
      }
      Err(e) => return Err(e)
    }
  }
  let line = self.model.expand(places)
  let mut sum_y = int_of(0)
  for i, y in values {
    let v = y.scaled(places)
    let delta = line.nd * v - line.k
    let numerator = if line.nc.compare_int(0) < 0 { -delta } else { delta }
    if numerator < line.lo * line.nc.abs() ||
      numerator > line.hi * line.nc.abs() {
      return Err("reading \{i+1}: outside_calibration")
    }
    sum_y = sum_y + v
  }
  let mut sx = int_of(0)
  let mut sse = int_of(0)
  for p in self.standards {
    let w = p.mass(line.weight_places)
    let x = p.x.scaled(line.x_places)
    let r = line.nd * p.y.scaled(places) - (line.nc * x + line.k)
    sx = sx + w * x
    sse = sse + w * r * r
  }
  if sse.is_zero() {
    return Err("zero_residual_variance")
  }
  let m = int_of(values.length())
  let u = weight.value.coefficient * pow10(line.weight_places)
  let v = pow10(weight.value.places)
  let d = line.nd / line.mass
  let r = line.nd * sum_y - m * line.k
  let slope = m * line.nc
  let left = int_of(df) * line.nd * u * pow10(2 * t.places)
  let right = sse * t.coefficient * t.coefficient
  let scale = right * m * m * u
  let a = left * slope * slope - scale * line.mass * line.mass
  if a.compare_int(0) <= 0 {
    return Err("unbounded_inverse_set")
  }
  let b = scale * line.mass * sx - left * r * slope
  let c = left * r * r - right * m * v * line.nd - scale * (d + sx * sx)
  let band = { a, b, disc: b * b - a * c, }
  if band.disc.compare_int(0) <= 0 {
    return Err("no_positive_width")
  }
  if !band.outside(line.lo, int_of(1), true) ||
    !band.outside(line.hi, int_of(1), false) {
    return Err("interval_outside_calibration")
  }
  let qx = pow10(line.x_places)
  let lower = band.outer_float(qx, true)
  let upper = band.outer_float(qx, false)
  let estimate = ratio_value(r.abs(), slope.abs() * qx)
  guard estimate is Some(point) && upper > lower && (lower > 0.0 || c.is_zero()) else {
    return Err("interval_numeric_range")
  }
  Ok({
    curve_id: self.curve_id,
    estimate: point,
    lower,
    upper,
    df,
    readings: values.length(),
    critical_t,
    sample_weight: weight.text,
  })
}
