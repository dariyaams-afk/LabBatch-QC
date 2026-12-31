///|
/// A synthetic, uniformly sampled triangular peak over a sloping baseline.
/// Values are chosen so the chord-corrected integral is known analytically.
fn fixture(id : String, height : Double) -> String {
  let left = 1.25 + height / 2.0
  let middle = 1.5 + height
  let right = 1.75 + height / 2.0
  (
    $|##TITLE=\{id}
    $|##JCAMP-DX=5.00
    $|##DATA TYPE=INFRARED SPECTRUM
    $|##ORIGIN=Synthetic LabBatch-QC example
    $|##OWNER=LabBatch-QC synthetic example
    $|##XUNITS=1/CM
    $|##YUNITS=ABSORBANCE
    $|##FIRSTX=1000
    $|##LASTX=1004
    $|##NPOINTS=5
    $|##XFACTOR=1
    $|##YFACTOR=1
    $|##XYPOINTS=(XY..XY)
    $|1000,1
    $|1001,\{left}
    $|1002,\{middle}
    $|1003,\{right}
    $|1004,2
    $|##END=
  )
}

///|
/// Accept one IR spectrum in the fixture's units. No implicit imputation,
/// unit conversion or choice of an integration interval.
fn observe(
  source : String,
  concentration : Double?,
  row : Int32,
) -> @qc.Observation raise {
  let decoded = @jcamp.read_spectra(source)
  guard decoded.length() == 1 else { fail("expected exactly one spectrum") }
  let scan = decoded[0]
  guard scan.x_units == "1/CM" && scan.y_units == "ABSORBANCE" else {
    fail("unexpected units")
  }
  let x = []
  let y = []
  for p in scan.points {
    guard p.y is Some(value) else { fail("incomplete band") }
    x.push(p.x)
    y.push(value)
  }
  let spectrum = @prep.spectrum(x, y)
  let band = @prep.integrate_band(spectrum, 1000.0, 1004.0, remove_chord=true)
  {
    kind: if concentration is Some(_) {
      "standard"
    } else {
      "sample"
    },
    id: scan.title,
    concentration,
    response: band.area,
    row,
  }
}

///|
fn run_example() -> (@qc.Audit, @qc.Audit) raise {
  let standards = [
    observe(fixture("low", 0.5), Some(0.0), 1),
    observe(fixture("mid", 2.0), Some(1.0), 2),
    observe(fixture("high", 2.5), Some(2.0), 3),
  ]
  // Fixed illustrative relative precision, not learned from this batch.
  let weights = ["1", "2", "1"]
  guard @qc.Calibration::from_weighted_standards(
      standards,
      weights,
      curve_id="IR-BAND",
    )
    is Ok(curve) else {
    fail("calibration rejected")
  }
  let reference = @stats.weighted_linear_regression(
    [0.0, 1.0, 2.0],
    standards.map(p => p.response),
    [1.0, 2.0, 1.0],
  )
  guard reference.slope == curve.fit.slope &&
    reference.intercept == curve.fit.intercept else {
    fail("independent coefficient comparison failed")
  }
  let first = [
    observe(fixture("B1", 1.75), None, 4),
    observe(fixture("B1", 1.75), None, 5),
    observe(fixture("B1", 2.875), None, 6),
  ]
  let second = [
    observe(fixture("B2", 0.75), None, 7),
    observe(fixture("B2", 2.75), None, 8),
  ]
  guard curve.audit_samples(
      first,
      5.0,
      3,
      x_unit="mg/L",
      y_unit="Abs cm^-1",
      note="synthetic IR",
    )
    is Ok(a) else {
    fail("batch 1 rejected")
  }
  guard curve.audit_samples(
      second,
      5.0,
      2,
      x_unit="mg/L",
      y_unit="Abs cm^-1",
      note="synthetic IR",
    )
    is Ok(b) else {
    fail("batch 2 rejected")
  }
  (a, b)
}

///|
fn main {
  let args = @env.args()
  if args.length() >= 3 {
    let flag = args[args.length() - 2]
    let data = args[args.length() - 1]
    if flag == "--window" {
      let reading = substrate(data) catch {
        err => {
          println("invalid spectrum: \{err}")
          @env.exit(2)
        }
      }
      println(@json.to_json(reading).stringify())
      return
    }
    if flag == "--fit-sers" {
      guard @qc.Calibration::from_csv(data, curve_id="AITC-log") is Ok(c) else {
        println("invalid AITC calibration")
        @env.exit(2)
      }
      println(
        Json::object({
          "fit": @json.to_json(c.fit),
          "validation": @json.to_json(c.validate_levels()),
        }).stringify(),
      )
      return
    }
  }
  let (a, b) = run_example() catch {
    err => {
      println("error: \{err}")
      @env.exit(2)
    }
  }
  println("Synthetic IR / chord-corrected area / WLS")
  println(
    "slope=\{a.report.fit.slope} intercept=\{a.report.fit.intercept} robust_stats=match",
  )
  for batch in [a, b] {
    let q = batch.report.quality[0]
    let decision = batch.trace.decisions.last().unwrap()
    println(
      "\{batch.trace.curve_id} \{q.sample_id} valid=\{q.n_valid}/\{q.n_total} last=\{decision.position} flags=\{q.flags.join(",")}",
    )
  }
  println(@report.csv(a).split("\r\n").nth(3).unwrap())
}
