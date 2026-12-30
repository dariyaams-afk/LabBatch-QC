///|
priv struct Input {
  observation : Observation
  x : Decimal
  y : Decimal
  raw_record : String?
  end_row : Int32
}

///|
/// For typed callers each Double is interpreted using its shortest round-trip
/// decimal. CSV callers can additionally supply the original full precision.
fn typed_inputs(rows : Array[Observation]) -> Result[Array[Input], String] {
  let inputs = []
  for p in rows {
    if p.id.trim() == "" || !p.response.is_finite() {
      return Err("row \{p.row}: missing ID or non-finite response")
    }
    let x = match (p.kind, p.concentration) {
      ("sample", None) => { coefficient: int_of(0), places: 0, }
      ("standard", Some(v)) if v.is_finite() && v >= 0.0 =>
        match decimal(v.to_string(), p.row) {
          Ok(d) => d
          Err(e) => return Err(e)
        }
      ("standard", _) =>
        return Err("row \{p.row}: invalid standard concentration")
      ("sample", _) =>
        return Err("row \{p.row}: sample concentration must be blank")
      _ => return Err("row \{p.row}: invalid kind")
    }
    let y = match decimal(p.response.to_string(), p.row) {
      Ok(d) => d
      Err(e) => return Err(e)
    }
    inputs.push({ observation: p, x, y, raw_record: None, end_row: p.row, })
  }
  Ok(inputs)
}

///|
/// Each x is in units of 1/qx, each y in units of 1/qy. The fitted integer
/// relation n*D*y_hat = n*C*x + K gives predictions and an exact inverse
/// without subtracting two rounded floating-point coefficients.
priv struct Line {
  fit : Fit
  x_places : Int32
  y_places : Int32
  lo : BigInt
  hi : BigInt
  nd : BigInt
  nc : BigInt
  k : BigInt
  response_den : BigInt
  inverse_den : BigInt
}

///|
fn calibrate(inputs : Array[Input]) -> Result[Line, String] {
  let mut x_places = 0
  let mut y_places = 0
  let mut count = 0
  for point in inputs {
    if point.observation.kind == "standard" {
      count += 1
      x_places = x_places.max(point.x.places)
      y_places = y_places.max(point.y.places)
    }
  }
  if count < 3 {
    return Err("at least three standard observations required")
  }
  let mut sx = int_of(0)
  let mut sy = int_of(0)
  let mut xx = int_of(0)
  let mut xy = int_of(0)
  let mut yy = int_of(0)
  let mut lo = int_of(0)
  let mut hi = int_of(0)
  let mut first = true
  for point in inputs {
    if point.observation.kind != "standard" {
      continue
    }
    let x = point.x.scaled(x_places)
    let y = point.y.scaled(y_places)
    if first || x < lo {
      lo = x
    }
    if first || x > hi {
      hi = x
    }
    first = false
    sx = sx + x
    sy = sy + y
    xx = xx + x * x
    xy = xy + x * y
    yy = yy + y * y
  }
  let n = int_of(count)
  let d = n * xx - sx * sx
  let c = n * xy - sx * sy
  let t = n * yy - sy * sy
  if d.is_zero() {
    return Err("degenerate calibration: identical concentrations")
  }
  if t.is_zero() {
    return Err("degenerate calibration: constant response")
  }
  if c.is_zero() {
    return Err("degenerate calibration: zero slope")
  }
  let k = d * sy - c * sx
  let nd = n * d
  let nc = n * c
  let qx = pow10(x_places)
  let qy = pow10(y_places)
  let response_den = nd * qy
  let inverse_den = nc.abs() * qx
  let slope = quotient(c * qx, d * qy)
  let intercept = quotient(k, response_den)
  let r2 = quotient(c * c, d * t)
  let min_x = quotient(lo, qx)
  let max_x = quotient(hi, qx)
  if !slope.is_finite() ||
    slope == 0.0 ||
    !intercept.is_finite() ||
    (intercept == 0.0 && !k.is_zero()) ||
    r2 == 0.0 ||
    min_x == max_x {
    return Err("calibration cannot be represented faithfully in binary64")
  }
  let fit = { slope, intercept, r2, min_x, max_x, n: count, }
  Ok({ fit, x_places, y_places, lo, hi, nd, nc, k, response_den, inverse_den, })
}

///|
/// Fit an unweighted straight line with intercept. Duplicate standard levels
/// are observations, not rows to be dropped. Requires three standard rows.
pub fn fit(rows : Array[Observation]) -> Result[Fit, String] {
  let standards = rows.filter(p => p.kind == "standard")
  match typed_inputs(standards) {
    Err(e) => Err(e)
    Ok(inputs) =>
      match calibrate(inputs) {
        Ok(line) => Ok(line.fit)
        Err(e) => Err(e)
      }
  }
}

///|
fn Line::residual(line : Line, point : Input) -> Result[Residual, String] {
  let obs = point.observation
  guard obs.concentration is Some(x) else {
    return Err("row \{obs.row}: missing standard concentration")
  }
  let expected = line.nc * point.x.scaled(line.x_places) + line.k
  let difference = point.y.scaled(line.y_places) * line.nd - expected
  let predicted = quotient(expected, line.response_den)
  let residual = quotient(difference, line.response_den)
  if !predicted.is_finite() ||
    !residual.is_finite() ||
    (predicted == 0.0 && !expected.is_zero()) ||
    (residual == 0.0 && !difference.is_zero()) {
    return Err("row \{obs.row}: prediction or residual outside binary64 range")
  }
  Ok({
    row: obs.row,
    id: obs.id,
    concentration: x,
    observed: obs.response,
    predicted,
    residual,
  })
}
