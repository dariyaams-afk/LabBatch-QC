///|
const DEMO : String = "kind,id,concentration,response\nstandard,S0,0,1\nstandard,S1,1,3\nstandard,S2,2,5\nstandard,S3,3,7\nsample,A,,3\nsample,A,,3.2\nsample,B,,9"

///|
fn near(x : Double, y : Double) -> Bool {
  (x - y).abs() < 0.000000001
}

///|
test "linear calibration and retained residuals" {
  guard @qc.run_csv(DEMO, 10.0, 2) is Ok(r) else {
    fail("expected valid report")
  }
  assert_true(near(r.fit.slope, 2.0))
  assert_true(near(r.fit.intercept, 1.0))
  assert_true(near(r.fit.r2, 1.0))
  assert_eq(r.standards.length(), 4)
  for p in r.standards {
    assert_true(near(p.residual, 0.0))
  }
}

///|
test "unknown estimates and no silent deletion" {
  guard @qc.run_csv(DEMO, 10.0, 2) is Ok(r) else {
    fail("expected valid report")
  }
  assert_eq(r.samples.length(), 3)
  assert_eq(r.samples[0].concentration, Some(1.0))
  assert_eq(r.samples[2].concentration, Some(4.0))
  assert_eq(r.samples[2].flag, "out_of_range")
  assert_false(r.samples[2].valid)
  assert_eq(r.samples[2].row, 8)
}

///|
test "sample SD and RSD" {
  guard @qc.run_csv(DEMO, 10.0, 2) is Ok(r) else {
    fail("expected valid report")
  }
  guard r.quality[0].mean is Some(m) else { fail("mean missing") }
  guard r.quality[0].sd is Some(s) else { fail("SD missing") }
  guard r.quality[0].rsd_percent is Some(rsd) else { fail("RSD missing") }
  assert_true(near(m, 1.05))
  assert_true(near(s, 0.07071067811865475))
  assert_true(near(rsd, 6.734350297014738))
  assert_eq(r.quality[0].n_total, 2)
  assert_eq(r.quality[1].n_valid, 0)
  assert_true(r.quality[1].flags.contains("insufficient_replicates"))
  assert_true(r.quality[1].flags.contains("invalid_replicates"))
}

///|
test "configurable limit and repeat count" {
  guard @qc.run_csv(DEMO, 5.0, 3) is Ok(r) else {
    fail("expected valid report")
  }
  assert_true(r.quality[0].flags.contains("rsd_above_limit"))
  assert_true(r.quality[0].flags.contains("insufficient_replicates"))
  assert_true(@qc.run_csv(DEMO, -1.0, 2) is Err(_))
  assert_true(@qc.run_csv(DEMO, 5.0, 1) is Err(_))
}

///|
test "invalid csv header and rows" {
  assert_true(@qc.parse_csv("a,b,c,d\nstandard,A,1,2") is Err(_))
  assert_true(
    @qc.parse_csv("kind,id,concentration,response\nstandard,A,1") is Err(_),
  )
  assert_true(
    @qc.parse_csv("kind,id,concentration,response\nstandard,A,1,abc") is Err(_),
  )
  assert_true(
    @qc.parse_csv("kind,id,concentration,response\nstandard,A,-1,2") is Err(_),
  )
  assert_true(
    @qc.parse_csv("kind,id,concentration,response\nsample,A,1,2") is Err(_),
  )
  assert_true(
    @qc.parse_csv("kind,id,concentration,response\nsample,A,,NaN") is Err(_),
  )
  assert_true(
    @qc.parse_csv("kind,id,concentration,response\nsample,A,,Infinity")
    is Err(_),
  )
}

///|
test "degenerate standards" {
  assert_true(
    @qc.run_csv(
      "kind,id,concentration,response\nstandard,A,1,1\nstandard,B,1,2\nstandard,C,1,3",
      10.0, 2,
    )
    is Err(_),
  )
  assert_true(
    @qc.run_csv(
      "kind,id,concentration,response\nstandard,A,1,1\nstandard,B,2,1\nstandard,C,3,1",
      10.0, 2,
    )
    is Err(_),
  )
  assert_true(
    @qc.run_csv(
      "kind,id,concentration,response\nstandard,A,1,1\nstandard,B,2,2", 10.0, 2,
    )
    is Err(_),
  )
}

///|
test "zero concentration makes RSD undefined" {
  let input = "kind,id,concentration,response\nstandard,A,0,1\nstandard,B,1,3\nstandard,C,2,5\nsample,X,,1\nsample,X,,1"
  guard @qc.run_csv(input, 10.0, 2) is Ok(r) else {
    fail("expected valid report")
  }
  assert_eq(r.quality[0].mean, Some(0.0))
  assert_eq(r.quality[0].rsd_percent, None)
  assert_true(r.quality[0].flags.contains("undefined_rsd"))
}

///|
test "negative slope and endpoints" {
  let input = "kind,id,concentration,response\nstandard,A,0,5\nstandard,B,1,3\nstandard,C,2,1\nsample,X,,5\nsample,X,,1\nsample,Y,,0"
  guard @qc.run_csv(input, 10.0, 2) is Ok(r) else {
    fail("expected valid report")
  }
  assert_true(near(r.fit.slope, -2.0))
  assert_true(r.samples[0].valid)
  assert_true(r.samples[1].valid)
  assert_false(r.samples[2].valid)
}

///|
test "CRLF and unicode IDs" {
  let input = "kind,id,concentration,response\r\nstandard,标准一,0,1\r\nstandard,标准二,1,3\r\nstandard,标准三,2,5\r\nsample,样品甲,,2\r\n"
  guard @qc.run_csv(input, 10.0, 2) is Ok(r) else {
    fail("expected valid report")
  }
  assert_eq(r.samples[0].sample_id, "样品甲")
  assert_eq(r.samples[0].concentration, Some(0.5))
}
