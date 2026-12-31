///|
/// One immutable calibration for many samples. The public fit is for display.
/// The private exact line drives every classification.
pub struct Calibration {
  fit : Fit
  curve_id : String
  priv model : Line
  priv standards : Array[Input]
  priv basis : String
}

///|
/// Align a new response with the existing integer coordinates. Multiplying
/// both sides by 10^k does not change any fitted parameter or prediction.
fn Line::expand(self : Line, places : Int32) -> Line {
  if places <= self.y_places {
    return self
  }
  let multiple = pow10(places - self.y_places)
  {
    ..self,
    y_places: places,
    nc: self.nc * multiple,
    k: self.k * multiple,
    inverse_den: self.inverse_den * multiple,
    response_den: self.response_den * multiple,
  }
}

///|
fn make_curve(
  rows : Array[Input],
  curve_id : String,
  basis : String,
) -> Result[Calibration, String] {
  if curve_id.length() > 128 ||
    curve_id.trim() == "" ||
    curve_id.any(c => c.to_int() < 32) {
    return Err("invalid curve identifier")
  }
  for p in rows {
    if p.observation.kind != "standard" {
      return Err(
        "row \{p.observation.row}: a reusable calibration accepts standards only",
      )
    }
  }
  let model = match calibrate(rows) {
    Ok(m) => m
    Err(e) => return Err(e)
  }
  for p in rows {
    if model.residual(p) is Err(e) {
      return Err(e)
    }
  }
  Ok({ fit: model.fit, curve_id, model, standards: rows, basis, })
}

///|
/// Prepare only standard records, using their CSV decimal spelling.
pub fn Calibration::from_csv(
  standards : String,
  curve_id~ : String = "C1",
) -> Result[Calibration, String] {
  match csv_inputs(standards) {
    Ok(rows) => make_curve(rows, curve_id, "csv_standards_double_samples")
    Err(e) => Err(e)
  }
}

///|
/// Prepare typed standard records. Subsequent calls never refit the line.
pub fn Calibration::from_standards(
  standards : Array[Observation],
  curve_id~ : String = "C1",
) -> Result[Calibration, String] {
  match typed_inputs(standards) {
    Ok(rows) => make_curve(rows, curve_id, "double_roundtrip_decimal")
    Err(e) => Err(e)
  }
}

///|
/// Invert one decimal instrument reading and return both the raw estimate and
/// its decision. Supply the original sample ID and physical line for tracing.
pub fn Calibration::estimate(
  self : Calibration,
  response : String,
  id~ : String,
  row~ : Int32,
) -> Result[(Estimate, Decision), String] {
  let point = match make_input(["sample", id, "", response], row, row, "") {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  let line = self.model.expand(point.y.places)
  let (sample, decision, _) = line.classify(point, self.curve_id)
  Ok((sample, decision))
}

///|
/// Evaluate a fresh set of typed samples against this curve. Groups and
/// thresholds belong to this call. No rows leak between batches.
pub fn Calibration::audit_samples(
  self : Calibration,
  samples : Array[Observation],
  rsd_limit_percent : Double,
  min_replicates : Int32,
  x_unit~ : String = "",
  y_unit~ : String = "",
  note~ : String = "",
) -> Result[Audit, String] {
  match typed_inputs(samples) {
    Ok(ps) =>
      self.apply_batch(
        ps,
        rsd_limit_percent,
        min_replicates,
        self.basis,
        x_unit,
        y_unit,
        note,
      )
    Err(e) => Err(e)
  }
}

///|
/// Audit sample-only four-column CSV with original decimals. Row numbers
/// refer to each file separately. Record kind identifies the source file.
pub fn Calibration::audit_sample_csv(
  self : Calibration,
  samples : String,
  rsd_limit_percent : Double,
  min_replicates : Int32,
  x_unit~ : String = "",
  y_unit~ : String = "",
  note~ : String = "",
) -> Result[Audit, String] {
  let basis = if self.basis == "csv_standards_double_samples" {
    "csv_standards_csv_samples"
  } else {
    "double_standards_csv_samples"
  }
  match csv_inputs(samples) {
    Ok(ps) =>
      self.apply_batch(
        ps, rsd_limit_percent, min_replicates, basis, x_unit, y_unit, note,
      )
    Err(e) => Err(e)
  }
}

///|
fn Calibration::apply_batch(
  self : Calibration,
  inputs : Array[Input],
  rsd_limit_percent : Double,
  min_replicates : Int32,
  basis : String,
  x_unit : String,
  y_unit : String,
  note : String,
) -> Result[Audit, String] {
  let records = self.standards.copy()
  for p in inputs {
    if p.observation.kind != "sample" {
      return Err("row \{p.observation.row}: expected samples only")
    }
    records.push(p)
  }
  process(
    records,
    rsd_limit_percent,
    min_replicates,
    self.curve_id,
    basis,
    x_unit,
    y_unit,
    note,
    cached=Some(self.model),
  )
}
