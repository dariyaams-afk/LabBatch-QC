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
/// Centered ordinary least squares, with intercept. At least 3 points and 2 distinct x values.
pub fn fit(rows : Array[Observation]) -> Result[Fit, String] {
  let mut n = 0
  let mut sx = 0.0
  let mut sy = 0.0
  let mut min_x = 0.0
  let mut max_x = 0.0
  for p in rows {
    if p.kind == "standard" {
      guard p.concentration is Some(x) else {
        return Err("standard missing concentration")
      }
      if !x.is_finite() || x < 0.0 || !p.response.is_finite() {
        return Err("invalid standard")
      }
      if n == 0 {
        min_x = x
        max_x = x
      } else {
        if x < min_x {
          min_x = x
        }
        if x > max_x {
          max_x = x
        }
      }
      n += 1
      sx += x
      sy += p.response
    }
  }
  if n < 3 {
    return Err("at least three standard observations required")
  }
  let mx = sx / n.to_double()
  let my = sy / n.to_double()
  let mut sxx = 0.0
  let mut sxy = 0.0
  let mut syy = 0.0
  for p in rows {
    if p.kind == "standard" {
      guard p.concentration is Some(x) else {
        return Err("standard missing concentration")
      }
      let dx = x - mx
      let dy = p.response - my
      sxx += dx * dx
      sxy += dx * dy
      syy += dy * dy
    }
  }
  if sxx <= 0.0 ||
    syy <= 0.0 ||
    !sxx.is_finite() ||
    !syy.is_finite() ||
    !sxy.is_finite() {
    return Err("degenerate or overflowing calibration")
  }
  let slope = sxy / sxx
  let intercept = my - slope * mx
  if slope == 0.0 || !slope.is_finite() || !intercept.is_finite() {
    return Err("invalid slope or intercept")
  }
  let mut sse = 0.0
  for p in rows {
    if p.kind == "standard" {
      guard p.concentration is Some(x) else {
        return Err("standard missing concentration")
      }
      let r = p.response - (slope * x + intercept)
      sse += r * r
    }
  }
  let r2 = 1.0 - sse / syy
  if !r2.is_finite() {
    return Err("invalid fit quality")
  }
  Ok({ slope, intercept, r2, min_x, max_x, n, })
}

///|
pub fn analyze(
  rows : Array[Observation],
  rsd_limit_percent : Double,
  min_replicates : Int32,
) -> Result[Report, String] {
  if rsd_limit_percent < 0.0 ||
    !rsd_limit_percent.is_finite() ||
    min_replicates < 2 {
    return Err("invalid QC settings")
  }
  let model = match fit(rows) {
    Ok(m) => m
    Err(e) => return Err(e)
  }
  let standards : Array[Residual] = []
  let samples : Array[Estimate] = []
  let ids : Array[String] = []
  for p in rows {
    if p.kind == "standard" {
      guard p.concentration is Some(x) else {
        return Err("missing concentration")
      }
      let predicted = model.slope * x + model.intercept
      standards.push({
        row: p.row,
        id: p.id,
        concentration: x,
        observed: p.response,
        predicted,
        residual: p.response - predicted,
      })
    } else if p.kind == "sample" {
      if !p.response.is_finite() || p.id == "" || p.concentration is Some(_) {
        return Err("invalid sample observation")
      }
      if !ids.contains(p.id) {
        ids.push(p.id)
      }
      let x = (p.response - model.intercept) / model.slope
      let flag = if !x.is_finite() {
        "non_finite"
      } else if x < model.min_x || x > model.max_x {
        "out_of_range"
      } else {
        "ok"
      }
      samples.push({
        row: p.row,
        sample_id: p.id,
        response: p.response,
        concentration: if x.is_finite() {
          Some(x)
        } else {
          None
        },
        valid: flag == "ok",
        flag,
      })
    } else {
      return Err("unknown observation kind")
    }
  }
  let quality : Array[SampleQC] = []
  for id in ids {
    let values : Array[Double] = []
    let mut n_total = 0
    for p in samples {
      if p.sample_id == id {
        n_total += 1
        if p.valid {
          if p.concentration is Some(x) {
            values.push(x)
          }
        }
      }
    }
    let n = values.length()
    let flags : Array[String] = []
    if n < n_total {
      flags.push("invalid_replicates")
    }
    if n < min_replicates {
      flags.push("insufficient_replicates")
    }
    let mut sum = 0.0
    for x in values {
      sum += x
    }
    let avg = if n > 0 { sum / n.to_double() } else { 0.0 }
    let mut ss = 0.0
    for x in values {
      ss += (x - avg) * (x - avg)
    }
    let sd = if n >= 2 { (ss / (n - 1).to_double()).sqrt() } else { 0.0 }
    let rsd_value = if n >= 2 && avg != 0.0 {
      sd / avg.abs() * 100.0
    } else {
      0.0
    }
    let rsd = if n >= 2 &&
      avg != 0.0 &&
      rsd_value.is_finite() &&
      sd.is_finite() &&
      avg.is_finite() {
      Some(rsd_value)
    } else {
      None
    }
    if !avg.is_finite() || !sd.is_finite() || !rsd_value.is_finite() {
      flags.push("numeric_overflow")
    }
    if n >= 2 && avg == 0.0 {
      flags.push("undefined_rsd")
    }
    if rsd is Some(v) && v > rsd_limit_percent {
      flags.push("rsd_above_limit")
    }
    quality.push({
      sample_id: id,
      n_total,
      n_valid: n,
      mean: if n > 0 && avg.is_finite() {
        Some(avg)
      } else {
        None
      },
      sd: if n >= 2 && sd.is_finite() {
        Some(sd)
      } else {
        None
      },
      rsd_percent: rsd,
      flags,
    })
  }
  Ok({
    fit: model,
    standards,
    samples,
    quality,
    rsd_limit_percent,
    min_replicates,
  })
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
