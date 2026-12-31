///|
fn process(
  inputs : Array[Input],
  rsd_limit_percent : Double,
  min_replicates : Int32,
  curve_id : String,
  basis : String,
  x_unit : String,
  y_unit : String,
  note : String,
  cached~ : Line? = None,
) -> Result[Audit, String] {
  if curve_id.trim() == "" || curve_id.any(c => c.to_int() < 32) {
    return Err("invalid curve identifier")
  }
  if curve_id.length() > 128 ||
    x_unit.length() > 64 ||
    y_unit.length() > 64 ||
    note.length() > 512 {
    return Err(
      "metadata too long: curve 128, unit 64, note 512 UTF-16 code units",
    )
  }
  for label in [x_unit, y_unit, note] {
    if label.any(c => c.to_int() < 32) {
      return Err("unexpected control character in unit or note")
    }
  }
  if rsd_limit_percent < 0.0 ||
    !rsd_limit_percent.is_finite() ||
    min_replicates < 2 {
    return Err("invalid QC settings")
  }
  guard decimal(rsd_limit_percent.to_string(), 0) is Ok(limit) else {
    return Err("invalid RSD threshold")
  }
  let base = match cached {
    Some(model) => model
    None =>
      match calibrate(inputs) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
  }
  let mut places = base.y_places
  for p in inputs {
    places = places.max(p.y.places)
  }
  let line = base.expand(places)
  let standards = []
  let weights = []
  let samples = []
  let decisions = []
  let groups : Map[String, Repeats] = Map([])
  let ids = []
  for point in inputs {
    let p = point.observation
    if p.kind == "standard" {
      if point.weight is Some(w) {
        weights.push(w.text)
      }
      match base.residual(point) {
        Ok(r) => standards.push(r)
        Err(e) => return Err(e)
      }
    } else {
      let (sample, decision, num) = line.classify(point, curve_id)
      decisions.push(decision)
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
  let report = {
    fit: line.fit,
    standards,
    samples,
    quality,
    rsd_limit_percent,
    min_replicates,
  }
  let trace = {
    curve_id,
    basis,
    x_unit,
    y_unit,
    note,
    records: inputs.map(p => p.source_record()),
    decisions,
    diagnostics: base.diagnostics(inputs),
    weighting: if weights.is_empty() {
      None
    } else {
      Some({ model: "wls", weights, normalization: "mean_one", })
    },
  }
  Ok({ report, trace, })
}

///|
/// Run a typed batch. Typed numbers are interpreted as shortest decimals.
pub fn audit(
  rows : Array[Observation],
  rsd_limit_percent : Double,
  min_replicates : Int32,
  curve_id~ : String = "C1",
  x_unit~ : String = "",
  y_unit~ : String = "",
  note~ : String = "",
) -> Result[Audit, String] {
  match typed_inputs(rows) {
    Ok(inputs) =>
      process(
        inputs, rsd_limit_percent, min_replicates, curve_id, "double_roundtrip_decimal",
        x_unit, y_unit, note,
      )
    Err(e) => Err(e)
  }
}

///|
/// Run one curve with an exact decimal audit trail. The curve identifier is
/// local to this batch and labels every inverse decision.
pub fn audit_csv(
  text : String,
  rsd_limit_percent : Double,
  min_replicates : Int32,
  curve_id~ : String = "C1",
  x_unit~ : String = "",
  y_unit~ : String = "",
  note~ : String = "",
) -> Result[Audit, String] {
  match csv_inputs(text) {
    Ok(inputs) =>
      process(
        inputs, rsd_limit_percent, min_replicates, curve_id, "csv_decimal", x_unit,
        y_unit, note,
      )
    Err(e) => Err(e)
  }
}

///|
/// Analyze typed observations with decimal round-trip semantics for Doubles.
pub fn analyze(
  rows : Array[Observation],
  rsd_limit_percent : Double,
  min_replicates : Int32,
) -> Result[Report, String] {
  audit(rows, rsd_limit_percent, min_replicates).map(a => a.report)
}

///|
/// Fit and summarize a CSV batch without discarding any original decimal digits.
pub fn run_csv(
  text : String,
  rsd_limit_percent : Double,
  min_replicates : Int32,
) -> Result[Report, String] {
  audit_csv(text, rsd_limit_percent, min_replicates).map(a => a.report)
}
