///|
test "threshold equality, non-contiguous IDs and zero means" {
  let text =
    #|kind,id,concentration,response
    #|standard,S,0,0
    #|standard,S,1,1
    #|standard,S,2,2
    #|sample,A,,0
    #|sample,B,,0
    #|sample,A,,1
    #|sample,C,,2.1
    #|sample,A,,2
    #|sample,B,,0
  guard @qc.run_csv(text, 100.0, 3) is Ok(r) else { fail("batch") }
  assert_eq(r.quality.map(g => g.sample_id), ["A", "B", "C"])
  assert_eq(r.quality[0].rsd_percent, Some(100.0))
  assert_eq(r.quality[0].sd, Some(1.0))
  assert_true(r.quality[0].flags.is_empty())
  assert_eq(r.quality[1].mean, Some(0.0))
  assert_eq(r.quality[1].sd, Some(0.0))
  assert_eq(r.quality[1].rsd_percent, None)
  assert_eq(r.quality[1].flags, ["insufficient_replicates", "undefined_rsd"])
  assert_eq(r.quality[2].flags, [
    "invalid_replicates", "insufficient_replicates",
  ])
  guard @qc.run_csv(text, 99.99999999999999, 2) is Ok(low) else {
    fail("threshold")
  }
  assert_eq(low.quality[0].flags, ["rsd_above_limit"])
}

///|
test "extreme finite inputs yield explicit diagnostics, never numeric sentinels" {
  let text =
    #|kind,id,concentration,response
    #|standard,A,0,0
    #|standard,B,1,1e-300
    #|standard,C,2,2e-300
    #|sample,huge,,1e300
    #|sample,finite,,1e-300
  guard @qc.audit_csv(text, 10.0, 2) is Ok(a) else { fail("tiny slope") }
  assert_eq(a.report.fit.slope, 1.0e-300)
  assert_eq(a.report.samples[0].concentration, None)
  assert_eq(a.report.samples[0].flag, "non_finite")
  assert_eq(a.trace.decisions[0].position, "above_range")
  assert_eq(a.trace.decisions[0].estimate, None)
  assert_eq(a.report.quality[0].n_valid, 0)
  assert_eq(a.report.quality[1].mean, Some(1.0))
  assert_eq(a.report.quality[1].sd, None)
}

///|
test "tiny nonzero scatter cannot be reported as an observed zero variance" {
  let text =
    #|kind,id,concentration,response
    #|standard,A,0,0
    #|standard,B,1,1
    #|standard,C,2,2
    #|sample,tiny,,0
    #|sample,tiny,,5e-324
  guard @qc.run_csv(text, 10.0, 2) is Ok(a) else { fail("tiny mean") }
  assert_eq(a.quality[0].sd, Some(5.0e-324))
  assert_eq(a.quality[0].mean, Some(5.0e-324))
  assert_eq(a.quality[0].rsd_percent, Some(141.4213562373095))
}

///|
test "constant, zero covariance and unrepresentable straight lines fail explicitly" {
  for
    rows in [
      "standard,A,0,1\nstandard,B,1,2\nstandard,C,2,1", "standard,A,0,0\nstandard,B,1e-200,1e200\nstandard,C,2e-200,2e200",
      "standard,A,0,0\nstandard,B,1e200,1e-200\nstandard,C,2e200,2e-200", "standard,A,1,0\nstandard,B,1.0000000000000000001,1\nstandard,C,1.0000000000000000002,2",
    ] {
    assert_true(
      @qc.run_csv("kind,id,concentration,response\n" + rows, 10.0, 2) is Err(_),
    )
  }
  assert_true(@qc.fit([]) is Err(_))
  assert_true(@qc.analyze([], 10.0, 2) is Err(_))
}
