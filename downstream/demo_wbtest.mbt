///|
test "declared band area survives a sloping baseline" {
  let reading = observe(fixture("control", 1.75), None, 10)
  assert_eq(reading.response, 3.5)
  assert_eq(reading.id, "control")
}

///|
test "one calibration with independent sample batches and different flags" {
  let (a, b) = run_example()
  assert_eq(a.report.fit.slope, 2.0)
  assert_eq(a.report.fit.intercept, 1.5)
  assert_eq(a.report.quality[0].n_valid, 2)
  assert_eq(a.report.quality[0].mean, Some(1.0))
  assert_eq(a.trace.decisions[2].position, "above_range")
  assert_eq(a.trace.decisions[2].used, None)
  assert_eq(b.report.quality[0].sample_id, "B2")
  assert_eq(b.report.quality[0].flags, ["rsd_above_limit"])
  assert_eq(b.trace.decisions[0].position, "lower_endpoint")
  assert_eq(b.trace.decisions[1].position, "upper_endpoint")
  assert_true(@report.html(a).contains("IR-BAND"))
}

///|
test "mislabelled spectra fail before calibration" {
  let source = fixture("wrong", 1.0).replace_all(
    old="ABSORBANCE",
    new="TRANSMITTANCE",
  )
  let rejected = try {
    ignore(observe(source, None, 11))
    false
  } catch {
    _ => true
  }
  assert_true(rejected)
}

///|
test "a five-position band yields one substrate response, incomplete input fails" {
  let rows = []
  for shift in [2060, 2080, 2100, 2140, 2180, 2200, 2220] {
    let value = if shift == 2140 { "2,3,4,5,6" } else { "1,1,1,1,1" }
    rows.push("\{shift},\{value}")
  }
  let s = substrate(rows.join("\n"))
  assert_eq(s.areas, [40.0, 80.0, 120.0, 160.0, 200.0])
  assert_eq(s.response, 120.0)
  let rejected = try {
    ignore(substrate("2100,1,1"))
    false
  } catch {
    _ => true
  }
  assert_true(rejected)
}
