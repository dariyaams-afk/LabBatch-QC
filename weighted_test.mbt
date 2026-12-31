///|
const W_HEADER : String = "kind,id,concentration,response,weight\n"

///|
const W_STANDARDS : String =
  #|kind,id,concentration,response,weight
  #|standard,A,0,1,1
  #|standard,A,1,4,2
  #|standard,C,2,5,1

///|
test "explicit WLS changes intercept and decisions without changing sample weights" {
  let text = W_STANDARDS + "\nsample,T,,1.4,\nsample,T,,1.5,\nsample,T,,5.5,"
  guard @qc.audit_weighted_csv(text, 10.0, 2) is Ok(a) else { fail("weighted") }
  assert_eq(a.report.fit.n, 3)
  assert_eq(a.report.fit.slope, 2.0)
  assert_eq(a.report.fit.intercept, 1.5)
  assert_eq(a.report.fit.r2, 8.0 / 9.0)
  assert_eq(a.trace.diagnostics.sse, Some(0.75))
  assert_eq(a.report.standards.map(s => s.residual), [-0.5, 0.5, -0.5])
  assert_eq(a.report.quality[0].n_valid, 2)
  assert_eq(a.report.quality[0].mean, Some(1.0))
  assert_eq(a.trace.decisions.map(d => d.position), [
    "below_range", "lower_endpoint", "upper_endpoint",
  ])
  guard a.trace.weighting is Some(w) else { fail("weight metadata") }
  assert_eq(w.weights, ["1", "2", "1"])
  assert_eq(w.model, "wls")
  assert_eq(w.normalization, "mean_one")
  assert_true(@qc.audit_csv(text, 10.0, 2) is Err(_))
  assert_true(@qc.parse_csv(text) is Err(_))
}

///|
test "unit WLS matches OLS including diagnostics and exact threshold flags" {
  let four =
    #|kind,id,concentration,response
    #|standard,S,0,1
    #|standard,S,0,2
    #|standard,B,1,4
    #|standard,C,2,5
    #|sample,X,,1.25
    #|sample,X,,2
    #|sample,X,,3
  let five =
    #|kind,id,concentration,response,weight
    #|standard,S,0,1,1
    #|standard,S,0,2,1.000
    #|standard,B,1,4,+1
    #|standard,C,2,5,10e-1
    #|sample,X,,1.25,
    #|sample,X,,2,
    #|sample,X,,3,
  guard @qc.audit_csv(four, 5.0, 3) is Ok(a) else { fail("ols") }
  guard @qc.audit_weighted_csv(five, 5.0, 3) is Ok(b) else { fail("wls") }
  assert_true(a.trace.weighting is None)
  assert_true(ToJson::to_json(a.report) == ToJson::to_json(b.report))
  assert_true(
    ToJson::to_json(a.trace.diagnostics) == ToJson::to_json(b.trace.diagnostics),
  )
  assert_true(
    ToJson::to_json(a.trace.decisions) == ToJson::to_json(b.trace.decisions),
  )
  assert_true(@qc.audit_weighted_csv(four, 5.0, 3) is Err(_))
}

///|
test "weighted partition uses within-level weights and physical degrees of freedom" {
  let batch =
    #|kind,id,concentration,response,weight
    #|standard,A,0,0,1
    #|standard,B,0,2,3
    #|standard,C,1,3.5,2
    #|standard,D,2,6.5,4
  guard @qc.audit_weighted_csv(batch, 0.0, 2) is Ok(a) else {
    fail("partition")
  }
  assert_eq(a.report.fit.slope, 2.5)
  assert_eq(a.report.fit.intercept, 1.4)
  let d = a.trace.diagnostics
  assert_eq(d.sse, Some(1.36))
  assert_eq(d.pure_error_ss, Some(1.2))
  assert_eq(d.lack_of_fit_ss, Some(0.16))
  assert_eq(d.df_pure_error, 1)
  assert_eq(d.df_lack_of_fit, 1)
  assert_eq(d.lack_of_fit_f, Some(2.0 / 15.0))
  assert_eq(d.flags, [])
}

///|
test "positive slope sees true extrapolation hidden by binary64 on both sides" {
  let samples =
    #|sample,T,,1.49999999999999999999999999999,
    #|sample,T,,1.5,
    #|sample,T,,1.50000000000000000000000000001,
    #|sample,T,,5.49999999999999999999999999999,
    #|sample,T,,5.5,
    #|sample,T,,5.50000000000000000000000000001,
  guard @qc.audit_weighted_csv(W_STANDARDS + "\n" + samples, 10.0, 3) is Ok(a) else {
    fail("endpoints")
  }
  assert_eq(a.report.samples.map(s => s.response), [
    1.5, 1.5, 1.5, 5.5, 5.5, 5.5,
  ])
  assert_eq(a.trace.decisions.map(d => d.position), [
    "below_range", "lower_endpoint", "interior", "interior", "upper_endpoint", "above_range",
  ])
  assert_eq(a.trace.decisions.map(d => d.classification_changed), [
    true, false, false, false, false, true,
  ])
  assert_eq(a.report.quality[0].n_valid, 4)
  assert_eq(a.report.quality[0].mean, Some(1.0))
}

///|
test "negative WLS order and rescaling by 10^400 keep exact classifications" {
  let text =
    #|kind,id,concentration,response,weight
    #|standard,R,2,1,1e400
    #|sample,T,,5.5000000000000000000001,
    #|standard,L,0,5,1e400
    #|standard,M,1,4,2e400
    #|sample,T,,5.5,
    #|sample,T,,1.5,
    #|sample,T,,1.4999999999999999999999,
  guard @qc.audit_weighted_csv(text, 5.0, 2) is Ok(a) else {
    fail("large scale")
  }
  let scaled = text.replace_all(old="e400", new="e-400")
  guard @qc.audit_weighted_csv(scaled, 5.0, 2) is Ok(b) else {
    fail("small scale")
  }
  assert_true(ToJson::to_json(a.report) == ToJson::to_json(b.report))
  assert_true(
    ToJson::to_json(a.trace.diagnostics) == ToJson::to_json(b.trace.diagnostics),
  )
  assert_eq(a.report.fit.slope, -2.0)
  assert_eq(a.trace.decisions.map(d => d.position), [
    "below_range", "lower_endpoint", "upper_endpoint", "above_range",
  ])
  assert_eq(b.report.quality[0].n_valid, 2)
  assert_eq(b.trace.diagnostics.sse, Some(0.75))
}

///|
test "WLS span of 800 decades preserves nonzero weighted design" {
  let text =
    #|kind,id,concentration,response,weight
    #|standard,A,0,1e-100,1e400
    #|standard,B,1e100,3e-100,1e-400
    #|standard,C,2e100,5e-100,1e-399
    #|sample,T,,5.00000000000000000001e-100,
    #|sample,T,,5e-100,
    #|sample,T,,1e-100,
  guard @qc.audit_weighted_csv(text, 5.0, 2) is Ok(a) else { fail("span") }
  assert_eq(a.report.fit.slope, 2.0e-200)
  assert_eq(a.report.fit.intercept, 1.0e-100)
  assert_eq(a.report.fit.r2, 1.0)
  assert_eq(a.trace.diagnostics.sse, Some(0.0))
  assert_eq(a.trace.decisions.map(d => d.position), [
    "above_range", "upper_endpoint", "lower_endpoint",
  ])
  assert_eq(a.report.quality[0].mean, Some(1.0e100))
}

///|
test "weighted input rejects missing, nonpositive, malformed and extra weights" {
  for
    bad in [
      "",
      "-0",
      "-1e-400",
      "0.00",
      "NaN",
      "inf",
      "1e401",
      "1e-401",
      "1e",
      "+",
      ".",
      "1_2",
      "=1",
      String::make(97, '8'),
    ] {
    let text = W_HEADER +
      "standard,A,0,1,1\nstandard,B,1,4," +
      bad +
      "\nstandard,C,2,5,1"
    guard @qc.audit_weighted_csv(text, 5.0, 3) is Err(e) else {
      fail("accepted " + bad)
    }
    assert_true(e.contains("row 3") && e.contains("weight"))
  }
  for
    row in ["sample,Q,,3,1", "sample,Q,,3", "sample,Q,,3,,", "standard,Q,1,3,"] {
    assert_true(
      @qc.audit_weighted_csv(W_STANDARDS + "\n" + row, 5.0, 2) is Err(_),
    )
  }
  assert_true(
    @qc.audit_weighted_csv(
      W_STANDARDS.replace_all(old="weight", new="weights"),
      5.0,
      2,
    )
    is Err(_),
  )
}

///|
test "invalid weighted designs do not become reusable curves" {
  for
    text in [
      "standard,A,0,1,1\nstandard,B,1,2,3", "standard,A,2,1,1\nstandard,B,2,2,3\nstandard,C,2,4,1",
      "standard,A,1,2,1\nstandard,B,2,2,3\nstandard,C,3,2,1", "standard,A,1,2,1\nstandard,B,2,3,3\nstandard,C,3,2,1",
      "standard,A,0,0,1\nstandard,B,1e-300,1e300,1\nstandard,C,2e-300,2e300,2",
    ] {
    assert_true(@qc.Calibration::from_weighted_csv(W_HEADER + text) is Err(_))
  }
  assert_true(
    @qc.Calibration::from_weighted_csv(W_STANDARDS + "\nsample,S,,3,") is Err(_),
  )
}

///|
test "weighted decimal model reuse separates file rows and fresh decisions" {
  guard @qc.Calibration::from_weighted_csv(W_STANDARDS, curve_id="reuse")
    is Ok(c) else {
    fail("curve")
  }
  let h = "kind,id,concentration,response\n"
  guard c.audit_sample_csv(
      h + "sample,X,,1.49999999999999999999\nsample,X,,1.5",
      5.0,
      2,
    )
    is Ok(a) else {
    fail("first batch")
  }
  guard c.audit_sample_csv(h + "sample,Y,,3.5\nsample,Y,,3.5", 0.0, 2) is Ok(b) else {
    fail("second batch")
  }
  assert_eq(a.report.quality[0].n_valid, 1)
  assert_eq(a.trace.basis, "csv_standards_csv_samples")
  assert_eq(
    a.trace.records[3].raw_record,
    Some("sample,X,,1.49999999999999999999"),
  )
  assert_eq(a.trace.decisions[0].row, 2)
  assert_eq(a.trace.decisions[0].curve_id, "reuse")
  assert_eq(a.trace.decisions[0].position, "below_range")
  assert_eq(b.report.quality.length(), 1)
  assert_eq(b.report.quality[0].mean, Some(1.0))
  assert_eq(b.report.quality[0].flags, [])
  assert_true(c.audit_sample_csv(h + "standard,F,1,1", 5.0, 2) is Err(_))
  guard c.estimate("5.5", id="Z", row=30) is Ok((_, d)) else {
    fail("estimate")
  }
  assert_eq(d.position, "upper_endpoint")
}

///|
test "typed weights retain decimal spelling and caller mutations cannot refit" {
  let text = "kind,id,concentration,response\nstandard,A,0,1\nstandard,M,1,4\nstandard,C,2,5"
  guard @qc.parse_csv(text) is Ok(rows) else { fail("standards") }
  let weights = ["1", "2.00000000000000000001", "1"]
  guard @qc.Calibration::from_weighted_standards(rows, weights) is Ok(c) else {
    fail("typed")
  }
  weights[1] = "2"
  assert_true(
    @qc.Calibration::from_weighted_standards(rows, ["1", "2"]) is Err(_),
  )
  assert_true(
    @qc.Calibration::from_weighted_standards(rows, ["1", "2", "0"]) is Err(_),
  )
  guard c.estimate("1.5", id="T", row=2) is Ok((s, d)) else { fail("reading") }
  assert_false(s.valid)
  assert_eq(d.position, "below_range")
  assert_eq(c.fit.intercept, 1.5)
  guard c.audit_samples([], 5.0, 2) is Ok(a) else { fail("typed samples") }
  guard a.trace.weighting is Some(w) else { fail("missing weights") }
  assert_eq(w.weights[1], "2.00000000000000000001")
}

///|
test "weight validation is atomic at both reusable entry points" {
  let bad : @qc.Observation = {
    kind: "standard",
    id: "",
    concentration: Some(1.0),
    response: 1.0,
    row: 9,
  }
  assert_true(@qc.Calibration::from_weighted_standards([bad], ["1"]) is Err(_))
  assert_true(
    @qc.Calibration::from_weighted_csv(W_HEADER + "standard,A,0,2,0") is Err(_),
  )
}

///|
test "a large set of unequal within-level denominators leaves no partial partition" {
  let rows = ["kind,id,concentration,response,weight"]
  let seed = BigInt::from_int(1) << 225
  for i in 0..<110 {
    let w = seed + BigInt::from_int(i * 2)
    rows.push("standard,A,\{i},\{i*2},1")
    rows.push("standard,B,\{i},\{i*2+1},\{w}")
  }
  rows.push("sample,T,,30,")
  guard @qc.audit_weighted_csv(rows.join("\n"), 5.0, 2) is Ok(a) else {
    fail("design")
  }
  let d = a.trace.diagnostics
  assert_eq(d.flags, ["diagnostic_denominator_limit"])
  assert_eq(d.pure_error_ss, None)
  assert_eq(d.lack_of_fit_ss, None)
  assert_eq(d.lack_of_fit_f, None)
  assert_true(d.sse is Some(s) && s > 0.0)
  assert_true(a.report.samples[0].valid)
}
