///|
const EDGES : String =
  #|kind,id,concentration,response
  #|standard,S0,0,0.1
  #|standard,S1,1,0.2
  #|standard,S2,2,0.3
  #|sample,E,,0.1
  #|sample,E,,0.3
  #|sample,E,,0.099
  #|sample,E,,0.301

///|
test "decimal endpoints both count but true extrapolations remain visible" {
  guard @qc.run_csv(EDGES, 150.0, 2) is Ok(batch) else {
    fail("linear decimal standards must fit")
  }
  let ys = [0.1, 0.3, 0.099, 0.301]
  assert_eq(batch.samples.length(), ys.length())
  for i, p in batch.samples {
    assert_eq(p.row, i + 5)
    assert_eq(p.sample_id, "E")
    assert_eq(p.response, ys[i])
    assert_eq(p.valid, i < 2)
    assert_eq(p.flag, if i < 2 { "ok" } else { "out_of_range" })
    assert_eq(
      p.concentration,
      Some((p.response - batch.fit.intercept) / batch.fit.slope),
    )
  }
  let q = batch.quality[0]
  assert_eq(q.n_total, 4)
  assert_eq(q.n_valid, 2)
  assert_eq(q.mean, Some(1.0))
  assert_eq(q.sd, Some(2.0.sqrt()))
  assert_eq(q.flags, ["invalid_replicates"])
}

///|
test "negative slope reverses the endpoint roles" {
  let csv =
    #|kind,id,concentration,response
    #|standard,L,0,0.3
    #|standard,M,1,0.2
    #|standard,H,2,0.1
    #|sample,N,,0.301
    #|sample,N,,0.3
    #|sample,N,,0.1
    #|sample,N,,0.099
  guard @qc.run_csv(csv, 150.0, 2) is Ok(batch) else {
    fail("valid decreasing calibration")
  }
  assert_true(batch.fit.slope < 0.0)
  assert_eq(batch.samples.map(p => p.valid), [false, true, true, false])
  assert_eq(batch.quality[0].n_valid, 2)
  assert_eq(batch.quality[0].mean, Some(1.0))
}

///|
test "no fixed epsilon can admit the next decimal below or above a boundary" {
  let csv = EDGES +
    "\nsample,T,,0.09999999999999999\nsample,T,,0.30000000000000004"
  guard @qc.run_csv(csv, 10.0, 2) is Ok(batch) else {
    fail("valid calibration")
  }
  assert_eq(batch.samples[4].flag, "out_of_range")
  assert_eq(batch.samples[5].flag, "out_of_range")
  assert_eq(batch.quality[1].n_valid, 0)
  assert_eq(batch.quality[1].mean, None)
  assert_eq(batch.quality[1].sd, None)
  assert_eq(batch.quality[1].rsd_percent, None)
}
