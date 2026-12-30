///|
const CURVE_STANDARDS : String =
  #|kind,id,concentration,response
  #|standard,A,0,0.1
  #|standard,B,1,0.2
  #|standard,C,2,0.3

///|
test "reusable CSV curve keeps response precision, row provenance and thresholds" {
  guard @qc.Calibration::from_csv(CURVE_STANDARDS, curve_id="UV-7") is Ok(c) else {
    fail("curve")
  }
  assert_eq(c.fit.n, 3)
  assert_eq(c.fit.slope, 0.1)
  guard c.estimate("0.300000000000000000001", id="X", row=12) is Ok((x, d)) else {
    fail("reading")
  }
  assert_eq(d.curve_id, "UV-7")
  assert_eq(x.sample_id, "X")
  assert_eq(x.row, 12)
  assert_eq(x.response, 0.3)
  assert_false(x.valid)
  assert_eq(d.position, "above_range")
  assert_eq(d.used, None)
  guard c.estimate("0.200", id="X", row=13) is Ok((second, q)) else {
    fail("reading")
  }
  assert_true(second.valid)
  assert_eq(q.used, Some(1.0))
  assert_eq(q.row, 13)
  assert_true(c.estimate("NaN", id="X", row=14) is Err(_))
  assert_true(c.estimate("0.1", id="", row=15) is Err(_))
  guard @qc.parse_csv(
      "kind,id,concentration,response\nsample,J,,0.15\nsample,J,,0.25",
    )
    is Ok(samples) else {
    fail("samples")
  }
  guard c.audit_samples(samples, 5.0, 2, x_unit="mg/L", y_unit="Abs") is Ok(a) else {
    fail("batch 1")
  }
  assert_eq(a.report.quality[0].mean, Some(1.0))
  assert_eq(a.report.quality[0].flags, ["rsd_above_limit"])
  assert_eq(a.trace.records[0].raw_record, Some("standard,A,0,0.1"))
  assert_eq(a.trace.records[3].raw_record, None)
  assert_eq(a.trace.x_unit, "mg/L")
  guard c.audit_samples([samples[0]], 99.0, 3) is Ok(b) else { fail("batch 2") }
  assert_eq(b.report.quality[0].n_valid, 1)
  assert_eq(b.report.quality[0].mean, Some(0.5))
  assert_eq(b.report.quality[0].flags, ["insufficient_replicates"])
  assert_eq(a.report.samples.length(), 2)
  assert_eq(c.fit.n, 3)
}

///|
test "typed curve and a combined batch share the same model and decisions" {
  let extra = "\nsample,T,,0.123456789\nsample,T,,0.304\nsample,T,,0.29"
  guard @qc.parse_csv(CURVE_STANDARDS) is Ok(rows) else { fail("standards") }
  guard @qc.Calibration::from_standards(rows) is Ok(c) else { fail("curve") }
  guard @qc.parse_csv("kind,id,concentration,response" + extra) is Ok(samples) else {
    fail("samples")
  }
  guard c.audit_samples(samples, 10.0, 2) is Ok(a) else { fail("reuse") }
  guard @qc.audit_csv(CURVE_STANDARDS + extra, 10.0, 2) is Ok(b) else {
    fail("batch")
  }
  assert_eq(a.report.fit.slope, b.report.fit.slope)
  assert_eq(a.report.quality[0].sd, b.report.quality[0].sd)
  assert_eq(
    a.trace.decisions.map(p => p.used),
    b.trace.decisions.map(p => p.used),
  )
  assert_eq(a.trace.diagnostics.sse, Some(0.0))
  assert_true(@qc.Calibration::from_csv(CURVE_STANDARDS + extra) is Err(_))
  assert_true(@qc.Calibration::from_standards(samples) is Err(_))
  assert_true(c.audit_samples(rows, 10.0, 2) is Err(_))
  assert_true(c.audit_samples(samples, 10.0, 2, x_unit="bad\nunit") is Err(_))
}

///|
test "permutation and simultaneous shifts preserve residuals and group QC" {
  let first =
    #|kind,id,concentration,response
    #|standard,S0,0,1.00
    #|standard,S1,1,3.01
    #|sample,Q,,3
    #|standard,S2,2,4.99
    #|standard,S3,3,7.02
    #|sample,Q,,3.1
    #|sample,Q,,9
  let reordered =
    #|kind,id,concentration,response
    #|sample,Q,,100000009
    #|standard,S2,2,100000004.99
    #|standard,S1,1,100000003.01
    #|sample,Q,,100000003.1
    #|standard,S3,3,100000007.02
    #|standard,S0,0,100000001.00
    #|sample,Q,,100000003
  guard @qc.audit_csv(first, 5.0, 2) is Ok(a) else { fail("initial") }
  guard @qc.audit_csv(reordered, 5.0, 2) is Ok(b) else { fail("shifted") }
  assert_eq(a.report.fit.slope, b.report.fit.slope)
  assert_eq(a.report.fit.r2, b.report.fit.r2)
  assert_eq(a.report.standards[0].residual, b.report.standards[3].residual)
  assert_eq(a.report.quality[0].mean, b.report.quality[0].mean)
  assert_eq(a.report.quality[0].sd, b.report.quality[0].sd)
  assert_eq(a.report.quality[0].rsd_percent, b.report.quality[0].rsd_percent)
  assert_eq(a.report.quality[0].flags, b.report.quality[0].flags)
  assert_eq(a.trace.decisions[2].position, b.trace.decisions[0].position)
  assert_eq(a.trace.diagnostics.sse, b.trace.diagnostics.sse)
}
