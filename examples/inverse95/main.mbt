///|
/// Demonstration of a single-use interval, not an automatic QC rule.
const STANDARDS : String =
  #|kind,id,concentration,response
  #|standard,S0,0,0.98
  #|standard,S1,1,3.01
  #|standard,S2,2,5.04
  #|standard,S3,3,6.99
  #|standard,S4,4,8.98

///|
fn example(args : Array[String]) -> Result[@qc.InverseInterval, String] {
  let (fit, values, noise) : (
    Result[@qc.Calibration, String],
    Array[String],
    @qc.CalibrationNoise,
  ) = match args {
    [] =>
      (
        @qc.Calibration::from_csv(STANDARDS, curve_id="synthetic"),
        ["4.95", "5.02", "5.03"],
        IndependentNormalEqualVariance,
      )
    ["--ols-normal", standards, .. readings] =>
      (
        @qc.Calibration::from_csv(standards),
        readings.to_owned(),
        IndependentNormalEqualVariance,
      )
    ["--wls-normal", precision, standards, .. readings] =>
      (
        @qc.Calibration::from_weighted_csv(standards),
        readings.to_owned(),
        IndependentNormalKnownPrecisions(precision),
      )
    _ =>
      return Err(
        "usage: --ols-normal STANDARDS_CSV Y... or --wls-normal PRECISION STANDARDS_CSV Y...",
      )
  }
  match fit {
    Err(e) => Err(e)
    Ok(curve) => curve.inverse_interval95(values, noise~)
  }
}

///|
#cfg(target="js")
fn inputs() -> Array[String] {
  @env.args()[2:].to_owned()
}

///|
#cfg(not(target="js"))
fn inputs() -> Array[String] {
  @env.args()[1:].to_owned()
}

///|
fn main {
  match example(inputs()) {
    Ok(result) => println(@json.to_json(result).stringify())
    Err(e) => {
      println(Json::object({ "unavailable": Json::string(e) }).stringify())
      @env.exit(2)
    }
  }
}
