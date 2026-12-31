///|
const BAND_OLS : String =
  #|kind,id,concentration,response
  #|standard,S0,0,0.98
  #|standard,S1,1,3.01
  #|standard,S2,2,5.04
  #|standard,S3,3,6.99
  #|standard,S4,4,8.98

///|
const BAND_WLS : String =
  #|kind,id,concentration,response,weight
  #|standard,S0,0,0.98,1
  #|standard,S1,1,3.01,2
  #|standard,S2,2,5.04,1
  #|standard,S3,3,6.99,4
  #|standard,S4,4,8.98,1

///|
test "OLS single-use inversion includes calibration and future-response variance" {
  guard @qc.Calibration::from_csv(BAND_OLS, curve_id="linear") is Ok(c) else {
    fail("OLS")
  }
  guard c.inverse_interval95(
      ["4.95", "5.02", "5.03"],
      noise=IndependentNormalEqualVariance,
    )
    is Ok(band) else {
    fail("interval")
  }
  assert_eq(band.estimate, 2.0)
  assert_eq(band.lower, 1.9660162471302656)
  assert_eq(band.upper, 2.0339837528697347)
  assert_eq(band.readings, 3)
  assert_eq(band.df, 3)
  assert_eq(band.curve_id, "linear")
  assert_eq(band.critical_t, "3.182446305283709593")
  guard c.inverse_interval95(["5"], noise=IndependentNormalEqualVariance)
    is Ok(one) else {
    fail("single")
  }
  assert_true(one.lower < band.lower && one.upper > band.upper)
}

///|
test "WLS sample relative precision is explicit and rescales with all standards" {
  guard @qc.Calibration::from_weighted_csv(BAND_WLS) is Ok(c) else {
    fail("curve")
  }
  let values = ["4.95", "5.02", "5.03"]
  guard c.inverse_interval95(
      values,
      noise=IndependentNormalKnownPrecisions("2.25"),
    )
    is Ok(band) else {
    fail("band")
  }
  assert_eq(band.estimate, 2.0006570841889117)
  assert_eq(band.lower, 1.975965144190452)
  assert_eq(band.upper, 2.0252734394156446)
  assert_eq(band.sample_weight, "2.25")
  let other =
    #|kind,id,concentration,response,weight
    #|standard,S0,0,0.98,1e-100
    #|standard,S1,1,3.01,2e-100
    #|standard,S2,2,5.04,1e-100
    #|standard,S3,3,6.99,4e-100
    #|standard,S4,4,8.98,1e-100
  guard @qc.Calibration::from_weighted_csv(other) is Ok(s) else {
    fail("scaled curve")
  }
  guard s.inverse_interval95(
      values,
      noise=IndependentNormalKnownPrecisions("2.25e-100"),
    )
    is Ok(scaled) else {
    fail("scaled band")
  }
  assert_eq(band.lower, scaled.lower)
  assert_eq(band.upper, scaled.upper)
}

///|
test "unverified noise model and inconsistent precisions cannot produce confidence bounds" {
  guard @qc.Calibration::from_weighted_csv(BAND_WLS) is Ok(c) else {
    fail("curve")
  }
  assert_true(
    c.inverse_interval95(["5"], noise=Unconfirmed)
    is Err("unconfirmed_error_model"),
  )
  assert_true(
    c.inverse_interval95(["5"], noise=IndependentNormalEqualVariance)
    is Err("calibration_noise_mismatch"),
  )
  for w in ["NaN", "0", "-1", "1e401", ""] {
    assert_true(
      c.inverse_interval95(["5"], noise=IndependentNormalKnownPrecisions(w))
      is Err("invalid_sample_precision"),
    )
  }
  guard @qc.Calibration::from_csv(BAND_OLS) is Ok(ols) else { fail("OLS") }
  assert_true(
    ols.inverse_interval95(["5"], noise=IndependentNormalKnownPrecisions("1"))
    is Err("calibration_noise_mismatch"),
  )
  assert_true(
    ols.inverse_interval95([], noise=IndependentNormalEqualVariance)
    is Err("no_sample_readings"),
  )
  assert_true(
    ols.inverse_interval95(["5", "inf"], noise=IndependentNormalEqualVariance)
    is Err(_),
  )
}

///|
test "outside readings and an interval crossing the boundary are not clipped" {
  guard @qc.Calibration::from_csv(BAND_OLS) is Ok(c) else { fail("curve") }
  assert_true(
    c.inverse_interval95(["5", "0", "6"], noise=IndependentNormalEqualVariance)
    is Err("reading 2: outside_calibration"),
  )
  assert_true(
    c.inverse_interval95(["1.01"], noise=IndependentNormalEqualVariance)
    is Err("interval_outside_calibration"),
  )
}

///|
test "weak slope and zero noise have distinct failure reasons" {
  let line =
    #|kind,id,concentration,response
    #|standard,A,0,1
    #|standard,B,1,3
    #|standard,C,2,5
  guard @qc.Calibration::from_csv(line) is Ok(a) else { fail("fit") }
  assert_true(
    a.inverse_interval95(["3"], noise=IndependentNormalEqualVariance)
    is Err("zero_residual_variance"),
  )
  let weak = line.replace_all(old="B,1,3", new="B,1,4")
  guard @qc.Calibration::from_csv(weak) is Ok(b) else { fail("fit") }
  assert_true(
    b.inverse_interval95(["3"], noise=IndependentNormalEqualVariance)
    is Err("unbounded_inverse_set"),
  )
}

///|
test "df beyond the verified t table is unavailable even when calibration works" {
  let rows = ["kind,id,concentration,response"]
  for i in 0..<131 {
    rows.push("standard,S,\{i},\{i+(i%2)}")
  }
  guard @qc.Calibration::from_csv(rows.join("\n")) is Ok(c) else {
    fail("large curve")
  }
  assert_true(
    c.inverse_interval95(["60"], noise=IndependentNormalEqualVariance)
    is Err("unsupported_df: expected 1..128"),
  )
}
