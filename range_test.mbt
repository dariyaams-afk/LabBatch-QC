///|
test "a mathematical nonzero inverse below binary64 never becomes a valid zero" {
  let csv =
    #|kind,id,concentration,response
    #|standard,A,0,0
    #|standard,B,0.5,5e307
    #|standard,C,1,1e308
    #|sample,U,,1e-300
    #|sample,U,,0
  guard @qc.audit_csv(csv, 10.0, 2) is Ok(a) else { fail("valid extreme line") }
  assert_eq(a.report.samples[0].concentration, Some(0.0))
  assert_eq(a.report.samples[0].flag, "numeric_underflow")
  assert_eq(a.trace.decisions[0].position, "interior")
  assert_eq(a.trace.decisions[0].estimate, None)
  assert_eq(a.report.quality[0].n_valid, 1)
  assert_eq(a.report.quality[0].mean, Some(0.0))
}

///|
test "a true zero and an unrepresentable sample statistic remain distinguishable" {
  let text =
    #|kind,id,concentration,response
    #|standard,A,0,0
    #|standard,B,1,1
    #|standard,C,2,2
    #|sample,T,,0
    #|sample,T,,0
    #|sample,T,,0
    #|sample,T,,0
    #|sample,T,,0
    #|sample,T,,5e-324
  guard @qc.run_csv(text, 300.0, 2) is Ok(a) else { fail("tiny positive mean") }
  let q = a.quality[0]
  assert_eq(q.n_valid, 6)
  assert_eq(q.mean, None)
  assert_eq(q.sd, None)
  assert_eq(q.rsd_percent, Some(244.94897427831782))
  assert_eq(q.flags, ["numeric_range_error"])
  let compressed =
    #|kind,id,concentration,response
    #|standard,A,0,-1e308
    #|standard,B,1,0
    #|standard,C,2,1e308
    #|sample,P,,0
    #|sample,P,,1e-200
  guard @qc.run_csv(compressed, 0.0, 2) is Ok(b) else {
    fail("compressed scatter")
  }
  assert_eq(b.quality[0].mean, Some(1.0))
  assert_eq(b.quality[0].rsd_percent, None)
  assert_eq(b.quality[0].flags, ["rsd_above_limit", "numeric_range_error"])
}

///|
test "diagnostic overflow is reported even if R2 and residual SD remain finite" {
  let text =
    #|kind,id,concentration,response
    #|standard,A,0,0
    #|standard,B,1,1e200
    #|standard,C,2,3e200
  guard @qc.audit_csv(text, 10.0, 2) is Ok(a) else {
    fail("finite coefficients")
  }
  let d = a.trace.diagnostics
  assert_true(a.report.fit.r2 > 0.9)
  assert_eq(d.sse, None)
  assert_true(d.flags.contains("diagnostic_range_error"))
  guard d.residual_sd is Some(s) else { fail("SD separately representable") }
  assert_true(s.is_finite() && s > 0.0)
  let overflow =
    #|kind,id,concentration,response
    #|standard,A,0,1.7e308
    #|standard,B,1,-1.7e308
    #|standard,C,2,1.6e308
  guard @qc.run_csv(overflow, 5.0, 2) is Err(message) else {
    fail("overflowed residual")
  }
  assert_true(message.has_prefix("row 3:"))
  assert_true(@qc.Calibration::from_csv(overflow) is Err(_))
}

///|
test "bad typed rows cannot slip through either batch API" {
  let bad : @qc.Observation = {
    kind: "standard",
    id: " ",
    concentration: Some(0.0),
    response: 1.0,
    row: 9,
  }
  assert_true(@qc.audit([bad], 10.0, 2) is Err(_))
  assert_true(@qc.fit([bad]) is Err(_))
  assert_true(@qc.Calibration::from_standards([bad]) is Err(_))
  assert_true(@qc.Calibration::from_csv("bad") is Err(_))
  assert_true(@qc.parse_records("bad") is Err(_))
  assert_true(@qc.audit_csv("bad", 10.0, 2) is Err(_))
  assert_true(@qc.parse_rsd_limit("not-a-number") is Err(_))
  assert_true(@qc.parse_rsd_limit("9e399") is Err(_))
  let a = { ..bad, id: "A", }
  let b = { ..bad, id: "B", concentration: Some(1.0), response: 2.0, row: 10, }
  let c = { ..bad, id: "C", concentration: Some(2.0), response: 3.0, row: 11, }
  let wrong = { ..b, kind: "sample", row: 12, }
  assert_true(@qc.Calibration::from_standards([a, b]) is Err(_))
  assert_true(@qc.Calibration::from_standards([a, b, c], curve_id="") is Err(_))
  guard @qc.fit([a, b, c]) is Ok(f) else { fail("fit") }
  assert_eq(f.intercept, 1.0)
  guard @qc.Calibration::from_standards([a, b, c]) is Ok(curve) else {
    fail("curve")
  }
  assert_true(curve.audit_samples([wrong], 5.0, 2) is Err(_))
  assert_true(@qc.analyze([a, b, c, wrong], 5.0, 2) is Err(_))
}

///|
test "typed unknown kind is identified by original row" {
  let input : @qc.Observation = {
    kind: "control",
    id: "C",
    concentration: None,
    response: 0.1,
    row: 42,
  }
  guard @qc.audit([input], 10.0, 2) is Err(msg) else { fail("kind") }
  assert_true(msg.has_prefix("row 42:"))
}
