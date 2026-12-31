///|
/// The direct binary64 inverse lives in Estimate.concentration. This record
/// exposes the independent range comparison, rounded exact estimate and the
/// value eligible for the aggregate. Each one links to a single curve.
#derive(Debug, ToJson)
pub struct Decision {
  row : Int32
  curve_id : String
  position : String
  estimate : Double?
  used : Double?
  reason : String
  classification_changed : Bool
}

///|
/// Records in input order, followed by the decisions in sample order.
#derive(Debug, ToJson)
pub struct Trace {
  curve_id : String
  basis : String
  x_unit : String
  y_unit : String
  note : String
  records : Array[SourceRecord]
  decisions : Array[Decision]
  diagnostics : Diagnostics
  weighting : Weighting?
}

///|
/// Extends a v0.1 report without changing any of the public constructors.
#derive(Debug)
pub struct Audit {
  report : Report
  trace : Trace
}

///|
/// Serialize legacy fields at the top level. Absent optional values denote
/// unavailable metrics, exactly as in v0.1.
pub impl ToJson for Audit with fn to_json(self) {
  let r = self.report
  Json::object({
    "schema_version": ToJson::to_json(
      if self.trace.weighting is Some(_) {
        "0.3.0"
      } else {
        "0.2.0"
      },
    ),
    "fit": ToJson::to_json(r.fit),
    "standards": ToJson::to_json(r.standards),
    "samples": ToJson::to_json(r.samples),
    "quality": ToJson::to_json(r.quality),
    "rsd_limit_percent": ToJson::to_json(r.rsd_limit_percent),
    "min_replicates": ToJson::to_json(r.min_replicates),
    "trace": ToJson::to_json(self.trace),
  })
}

///|
/// Classify the exact decimal result before converting it to a display value.
/// Any extrapolation is retained in the report and excluded from the summary.
fn Line::classify(
  line : Line,
  point : Input,
  curve_id : String,
) -> (Estimate, Decision, BigInt) {
  let obs = point.observation
  let delta = point.y.scaled(line.y_places) * line.nd - line.k
  let numerator = if line.nc.compare_int(0) < 0 { -delta } else { delta }
  let den = line.nc.abs()
  let lower = line.lo * den
  let upper = line.hi * den
  let position = if numerator < lower {
    "below_range"
  } else if numerator > upper {
    "above_range"
  } else if numerator == lower {
    "lower_endpoint"
  } else if numerator == upper {
    "upper_endpoint"
  } else {
    "interior"
  }
  let raw = (obs.response - line.fit.intercept) / line.fit.slope
  let estimate = ratio_value(numerator, line.inverse_den)
  let inside = numerator >= lower && numerator <= upper
  let raw_inside = raw.is_finite() &&
    raw >= line.fit.min_x &&
    raw <= line.fit.max_x
  let flag = if !raw.is_finite() {
    "non_finite"
  } else if !inside {
    "out_of_range"
  } else if estimate is None {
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
  let classification_changed = raw_inside != inside
  let reason = if flag == "non_finite" || flag == "numeric_underflow" {
    flag
  } else if !inside {
    "exact_extrapolation"
  } else if classification_changed {
    "roundoff_recovered"
  } else if estimate != sample.concentration {
    "rounded_inverse"
  } else {
    "in_range"
  }
  let decision = {
    row: obs.row,
    curve_id,
    position,
    estimate,
    used: if sample.valid {
      estimate
    } else {
      None
    },
    reason,
    classification_changed,
  }
  (sample, decision, numerator)
}
