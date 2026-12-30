///|
/// One observation from a batch. Standards must have a known concentration.
#derive(Debug, ToJson)
pub(all) struct Observation {
  kind : String
  id : String
  concentration : Double?
  response : Double
  row : Int32
}

///|
#derive(Debug, ToJson)
pub(all) struct Fit {
  slope : Double
  intercept : Double
  r2 : Double
  min_x : Double
  max_x : Double
  n : Int32
}

///|
#derive(Debug, ToJson)
pub(all) struct Residual {
  row : Int32
  id : String
  concentration : Double
  observed : Double
  predicted : Double
  residual : Double
}

///|
#derive(Debug, ToJson)
pub(all) struct Estimate {
  row : Int32
  sample_id : String
  response : Double
  concentration : Double?
  valid : Bool
  flag : String
}

///|
#derive(Debug, ToJson)
pub(all) struct SampleQC {
  sample_id : String
  n_total : Int32
  n_valid : Int32
  mean : Double?
  sd : Double?
  rsd_percent : Double?
  flags : Array[String]
}

///|
#derive(Debug, ToJson)
pub(all) struct Report {
  fit : Fit
  standards : Array[Residual]
  samples : Array[Estimate]
  quality : Array[SampleQC]
  rsd_limit_percent : Double
  min_replicates : Int32
}

///|
fn checked_number(value : StringView, row : Int32) -> Result[Double, String] {
  let x = @string.parse_double(value) catch {
    _ => return Err("row \{row}: invalid number")
  }
  if !x.is_finite() {
    Err("row \{row}: non-finite number")
  } else {
    Ok(x)
  }
}

///|
/// Strict CSV subset: no quoted/escaped cells, exact header, one record per line.
pub fn parse_csv(text : String) -> Result[Array[Observation], String] {
  let rows : Array[Observation] = []
  let mut line_no = 0
  for raw in text.split("\n") {
    line_no += 1
    let line = raw.to_owned().trim().to_owned()
    if line_no == 1 {
      if line != "kind,id,concentration,response" {
        return Err("invalid header")
      }
      continue
    }
    if line == "" {
      continue
    }
    let cells = line.split(",").collect()
    if cells.length() != 4 {
      return Err("row \{line_no}: expected four fields")
    }
    let kind = cells[0].to_owned().trim().to_owned()
    let id = cells[1].to_owned().trim().to_owned()
    if id == "" || id.contains("\"") || id.contains("\t") {
      return Err("row \{line_no}: invalid id")
    }
    let concentration = cells[2].to_owned().trim()
    let response = match checked_number(cells[3].to_owned().trim(), line_no) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    let x : Double? = match kind {
      "standard" =>
        match checked_number(concentration, line_no) {
          Ok(v) =>
            if v < 0.0 {
              return Err("row \{line_no}: negative concentration")
            } else {
              Some(v)
            }
          Err(e) => return Err(e)
        }
      "sample" =>
        if concentration != "" {
          return Err("row \{line_no}: sample concentration must be blank")
        } else {
          None
        }
      _ => return Err("row \{line_no}: invalid kind")
    }
    rows.push({ kind, id, concentration: x, response, row: line_no, })
  }
  if rows.is_empty() {
    return Err("no observations")
  }
  Ok(rows)
}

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
pub fn run_csv(
  text : String,
  rsd_limit_percent : Double,
  min_replicates : Int32,
) -> Result[Report, String] {
  match parse_csv(text) {
    Ok(rows) => analyze(rows, rsd_limit_percent, min_replicates)
    Err(e) => Err(e)
  }
}
