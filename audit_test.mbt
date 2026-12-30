///|
test "replicated standards partition lack of fit and preserve curve identity" {
  let text =
    #|kind,id,concentration,response
    #|standard,F0-a,0,1000
    #|standard,F0-b,0,1004
    #|standard,F1-a,1,835
    #|standard,F1-b,1,831
    #|standard,F2-a,2,665
    #|standard,F2-b,2,669
    #|standard,F3-a,3,501
    #|standard,F3-b,3,497
    #|sample,P,,1008
    #|sample,P,,499
    #|sample,Q,,1001.5
  guard @qc.audit_csv(text, 5.0, 3, curve_id="FL-07") is Ok(a) else {
    fail("replicated standards")
  }
  let d = a.trace.diagnostics
  assert_eq(a.report.fit.slope, -167.5)
  assert_eq(a.report.fit.intercept, 1001.5)
  assert_eq(a.report.fit.r2, 0.9998752661730771)
  assert_eq(a.report.standards[0].residual, -1.5)
  assert_eq(d.levels, 4)
  assert_eq(d.df_pure_error, 4)
  assert_eq(d.df_lack_of_fit, 2)
  assert_eq(d.sse, Some(35.0))
  assert_eq(d.pure_error_ss, Some(32.0))
  assert_eq(d.lack_of_fit_ss, Some(3.0))
  assert_eq(d.lack_of_fit_f, Some(0.1875))
  assert_eq(d.residual_sd, Some(2.41522945769824))
  assert_true(d.flags.is_empty())
  assert_eq(a.trace.records.length(), 11)
  let trace = a.trace.decisions
  for i, dec in trace {
    assert_eq(dec.row, a.report.samples[i].row)
    assert_eq(dec.curve_id, "FL-07")
    assert_eq(dec.used is Some(_), a.report.samples[i].valid)
  }
  assert_eq(trace[0].position, "below_range")
  assert_eq(trace[0].reason, "exact_extrapolation")
  assert_eq(trace[0].used, None)
  assert_eq(trace[1].position, "upper_endpoint")
  assert_eq(trace[1].used, Some(3.0))
  assert_eq(trace[2].position, "lower_endpoint")
  assert_eq(trace[2].used, Some(0.0))
}

///|
test "two levels, unreplicated and zero pure-error fits have no F" {
  let base = "kind,id,concentration,response\nstandard,A,0,1\nstandard,B,1,2\n"
  for
    (extra, flag) in [
      ("standard,C,1,3", "only_two_levels"),
      ("standard,C,2,4", "no_replicated_levels"),
      ("standard,C,2,4\nstandard,D,2,4", "zero_pure_error"),
    ] {
    guard @qc.audit_csv(base + extra, 0.0, 2) is Ok(a) else { fail(flag) }
    assert_true(a.trace.diagnostics.flags.contains(flag))
    assert_eq(a.trace.diagnostics.lack_of_fit_f, None)
    assert_true(a.report.quality.is_empty())
  }
}

///|
test "decimal trace distinguishes input precision from binary display" {
  let text =
    #|kind,id,concentration,response
    #|standard,L,0,0.1
    #|standard,M,1,0.2
    #|standard,H,2,0.3
    #|sample,A,,0.099999999999999999999
    #|sample,A,,0.3
  guard @qc.audit_csv(text, 5.0, 2) is Ok(a) else { fail("precision") }
  let first = a.trace.decisions[0]
  assert_eq(a.report.samples[0].concentration, Some(0.0))
  assert_eq(first.estimate, Some(-1.0e-20))
  assert_eq(first.used, None)
  assert_true(first.classification_changed)
  assert_eq(
    a.trace.records[3].raw_record,
    Some("sample,A,,0.099999999999999999999"),
  )
  assert_eq(a.report.samples[1].concentration, Some(1.9999999999999998))
  assert_eq(a.trace.decisions[1].used, Some(2.0))
  assert_eq(a.trace.decisions[1].reason, "rounded_inverse")
  assert_eq(a.report.quality[0].mean, Some(2.0))
  assert_eq(a.report.quality[0].sd, None)
  assert_true(@qc.audit_csv(text, 5.0, 2, curve_id="  ") is Err(_))
}

///|
test "a binary inverse outside at an exact endpoint is rescued without clamping" {
  let text =
    #|kind,id,concentration,response
    #|standard,A,0,0.1
    #|standard,B,0.5,0.12
    #|standard,C,1,0.14
    #|sample,P,,0.14
    #|sample,P,,0.14000000000000001
  guard @qc.audit_csv(text, 5.0, 2) is Ok(a) else { fail("endpoint") }
  assert_eq(a.trace.decisions[0].position, "upper_endpoint")
  assert_eq(a.report.samples[0].concentration, Some(1.0000000000000002))
  assert_true(a.trace.decisions[0].classification_changed)
  assert_eq(a.trace.decisions[0].reason, "roundoff_recovered")
  assert_eq(a.trace.decisions[0].used, Some(1.0))
  assert_eq(a.trace.decisions[1].position, "above_range")
  assert_eq(a.trace.decisions[1].used, None)
}
