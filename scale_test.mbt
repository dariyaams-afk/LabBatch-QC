///|
test "vary x and y scales without squaring into infinity or zero" {
  for scale in ["1e-200", "1e-12", "1", "1e12", "1e200"] {
    let csv = "kind,id,concentration,response\nstandard,S0,0,0\nstandard,S1,\{scale},\{scale}\nstandard,S2,\{scale},\{scale}\nsample,X,,0\nsample,X,,\{scale}"
    guard @qc.run_csv(csv, 150.0, 2) is Ok(r) else { fail("scale \{scale}") }
    assert_eq(r.fit.slope, 1.0)
    assert_eq(r.fit.intercept, 0.0)
    assert_eq(r.fit.r2, 1.0)
    assert_eq(r.quality[0].n_valid, 2)
    guard r.quality[0].rsd_percent is Some(v) else { fail("RSD missing") }
    assert_true((v - 141.4213562373095).abs() < 1.0e-12)
    guard r.quality[0].sd is Some(sd) else { fail("SD missing") }
    assert_true(sd > 0.0 && sd.is_finite())
  }
}

///|
test "a small positive lower bound stays positive" {
  let csv =
    #|kind,id,concentration,response
    #|standard,low,1e-27,1e-27
    #|standard,mid,2e-27,2e-27
    #|standard,high,3e-27,3e-27
    #|sample,X,,0
    #|sample,X,,1e-27
    #|sample,X,,3e-27
    #|sample,X,,4e-27
  guard @qc.run_csv(csv, 100.0, 2) is Ok(r) else { fail("tiny range") }
  assert_eq(r.samples.map(p => p.valid), [false, true, true, false])
  assert_eq(r.quality[0].mean, Some(2.0e-27))
}

///|
test "high offset and very small differences do not widen the interval" {
  let csv =
    #|kind,id,concentration,response
    #|standard,A,1000000000000000,1000000000000000
    #|standard,B,1000000000000001,1000000000000001
    #|standard,C,1000000000000002,1000000000000002
    #|sample,X,,999999999999999.9
    #|sample,X,,1000000000000000
    #|sample,X,,1000000000000002
    #|sample,X,,1000000000000002.1
  guard @qc.run_csv(csv, 1.0, 2) is Ok(r) else { fail("offset range") }
  assert_eq(r.samples.map(p => p.valid), [false, true, true, false])
  assert_eq(r.quality[0].sd, Some(2.0.sqrt()))
}
