///|
/// WLS uses relative precision weights in the same order as Report.standards.
/// Text preserves all supplied digits. The diagnostic sum of squares uses
/// w / mean(w). An absent weighting in Trace denotes the legacy OLS model.
#derive(Debug, ToJson)
pub struct Weighting {
  model : String
  weights : Array[String]
  normalization : String
}

///|
priv struct Weight {
  text : String
  value : Decimal
}

///|
fn read_weight(cell : String, row : Int32) -> Result[Weight, String] {
  let text = cell.trim().to_owned()
  match decimal(text, row) {
    Ok(value) if value.coefficient.compare_int(0) > 0 => Ok({ text, value, })
    Ok(_) => Err("row \{row}: weight must be strictly positive")
    Err(problem) => Err("\{problem} (weight)")
  }
}

///|
fn Input::mass(self : Input, places : Int32) -> BigInt {
  match self.weight {
    Some(w) => w.value.scaled(places)
    None => int_of(1)
  }
}

///|
/// Require a fifth column named weight. Only standards are weighted.
/// Sample replicates stay unweighted, as in the four-column OLS path.
pub fn audit_weighted_csv(
  text : String,
  rsd_limit_percent : Double,
  min_replicates : Int32,
  curve_id~ : String = "C1",
  x_unit~ : String = "",
  y_unit~ : String = "",
  note~ : String = "",
) -> Result[Audit, String] {
  match csv_inputs(text, weighted=true) {
    Ok(inputs) =>
      process(
        inputs, rsd_limit_percent, min_replicates, curve_id, "csv_decimal", x_unit,
        y_unit, note,
      )
    Err(e) => Err(e)
  }
}

///|
/// Fit a reusable calibration from five-column standards. No sample rows.
pub fn Calibration::from_weighted_csv(
  standards : String,
  curve_id~ : String = "C1",
) -> Result[Calibration, String] {
  match csv_inputs(standards, weighted=true) {
    Ok(rows) => make_curve(rows, curve_id, "csv_standards_double_samples")
    Err(e) => Err(e)
  }
}

///|
/// Use one explicit decimal weight per typed standard in observation order.
/// x and y use round-trip Double decimals. Weights are not converted to Double.
pub fn Calibration::from_weighted_standards(
  standards : Array[Observation],
  weights : Array[String],
  curve_id~ : String = "C1",
) -> Result[Calibration, String] {
  if standards.length() != weights.length() {
    return Err("expected one weight for each standard")
  }
  let inputs = match typed_inputs(standards) {
    Ok(rows) => rows
    Err(e) => return Err(e)
  }
  for i, point in inputs {
    match read_weight(weights[i], point.observation.row) {
      Ok(w) => inputs[i] = { ..point, weight: Some(w), }
      Err(e) => return Err(e)
    }
  }
  make_curve(inputs, curve_id, "double_roundtrip_decimal")
}
