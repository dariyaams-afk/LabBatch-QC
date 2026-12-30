///|
/// Compare in scaled decimal coordinates, reversing the numerator for a
/// descending line. Neither the response nor the raw inverse is clamped.
fn Line::classify(line : Line, point : Input) -> (Estimate, BigInt) {
  let obs = point.observation
  let delta = point.y.scaled(line.y_places) * line.nd - line.k
  let numerator = if line.nc.compare_int(0) < 0 { -delta } else { delta }
  let den = line.nc.abs()
  let raw = (obs.response - line.fit.intercept) / line.fit.slope
  let flag = if !raw.is_finite() {
    "non_finite"
  } else if numerator < line.lo * den || numerator > line.hi * den {
    "out_of_range"
  } else if !numerator.is_zero() && quotient(numerator, line.inverse_den) == 0.0 {
    "numeric_underflow"
  } else {
    "ok"
  }
  let sample = {
    row: obs.row,
    sample_id: obs.id,
    response: obs.response,
    concentration: if raw.is_finite() {
      Some(raw)
    } else {
      None
    },
    valid: flag == "ok",
    flag,
  }
  (sample, numerator)
}

///|
fn process(
  inputs : Array[Input],
  rsd_limit_percent : Double,
  min_replicates : Int32,
) -> Result[Report, String] {
  if rsd_limit_percent < 0.0 ||
    !rsd_limit_percent.is_finite() ||
    min_replicates < 2 {
    return Err("invalid QC settings")
  }
  guard decimal(rsd_limit_percent.to_string(), 0) is Ok(limit) else {
    return Err("invalid RSD threshold")
  }
  let line = match calibrate(inputs) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let standards = []
  let samples = []
  let groups : Map[String, Repeats] = Map([])
  let ids = []
  for point in inputs {
    let p = point.observation
    if p.kind == "standard" {
      match line.residual(point) {
        Ok(r) => standards.push(r)
        Err(e) => return Err(e)
      }
    } else {
      let (sample, num) = line.classify(point)
      samples.push(sample)
      let group = groups.get_or_init(p.id, () => {
        ids.push(p.id)
        Repeats::new()
      })
      group.add(num, sample.valid)
    }
  }
  let quality = ids.map(id => {
    groups[id].summarize(id, line.inverse_den, limit, min_replicates)
  })
  Ok({
    fit: line.fit,
    standards,
    samples,
    quality,
    rsd_limit_percent,
    min_replicates,
  })
}

///|
/// Analyze typed observations with decimal round-trip semantics for Doubles.
pub fn analyze(
  rows : Array[Observation],
  rsd_limit_percent : Double,
  min_replicates : Int32,
) -> Result[Report, String] {
  match typed_inputs(rows) {
    Ok(inputs) => process(inputs, rsd_limit_percent, min_replicates)
    Err(e) => Err(e)
  }
}

///|
/// Fit and summarize a CSV batch without discarding any original decimal digits.
pub fn run_csv(
  text : String,
  rsd_limit_percent : Double,
  min_replicates : Int32,
) -> Result[Report, String] {
  match csv_inputs(text) {
    Ok(rows) => process(rows, rsd_limit_percent, min_replicates)
    Err(e) => Err(e)
  }
}
