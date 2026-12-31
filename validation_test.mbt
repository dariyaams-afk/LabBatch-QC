///|
test "hold out all exact replicates once, ignoring unknowns and interleaving" {
  let batch =
    #|kind,id,concentration,response,weight
    #|standard,A,1.0,3,7
    #|sample,never_train,,3,
    #|standard,C,2,5,1
    #|standard,A,10e-1,3,2
    #|standard,L,0,1,2
    #|standard,H,3,7,3
  guard @qc.validate_levels_csv(batch, weighted=true, curve_id="W") is Ok(v) else {
    fail("holdout")
  }
  assert_eq(v.curve_id, "W")
  assert_eq(v.model, "wls")
  assert_eq(v.folds.length(), 4)
  assert_eq(v.folds[0].rows, [2, 5])
  assert_eq(v.interior_n, 3)
  assert_eq(v.interior_mae, Some(0.0))
  assert_eq(v.interior_extrapolations, 0)
  guard v.folds[0].fit is Some(f) else { fail("reduced") }
  assert_eq(f.n, 3)
  assert_eq(v.folds[2].readings[0].position, "below_range")
  assert_eq(v.folds[3].readings[0].position, "above_range")
  assert_true(v.folds[3].endpoint)
  guard v.folds[3].fit is Some(g) else { fail("high") }
  assert_eq(g.min_x, 0.0)
  assert_eq(g.max_x, 2.0)
  guard v.folds[2].fit is Some(h) else { fail("low") }
  assert_eq(h.min_x, 1.0)
}

///|
test "outlying known standards cannot disappear from the validation loss" {
  let batch =
    #|kind,id,concentration,response
    #|standard,A,0,1
    #|standard,A,1,11
    #|standard,B,1,3
    #|standard,B,2,5
    #|standard,C,2.0,5
  guard @qc.validate_levels_csv(batch) is Ok(v) else { fail("validation") }
  let held = v.folds[1]
  assert_eq(held.rows, [3, 4])
  assert_eq(held.readings[0].estimate, Some(5.0))
  assert_eq(held.readings[0].position, "above_range")
  assert_eq(held.readings[0].flag, "out_of_range")
  assert_eq(held.readings[0].error, Some(4.0))
  assert_eq(held.mae, Some(2.0))
  assert_eq(v.interior_mae, Some(2.0))
  assert_eq(v.interior_extrapolations, 1)
}

///|
test "decimal concentration levels stay distinct when display values collide" {
  let batch =
    #|kind,id,concentration,response
    #|standard,L,0,0
    #|standard,M,1,1
    #|standard,M,1.000000000000000001,1.000000000000000001
    #|standard,H,2,2
  guard @qc.Calibration::from_csv(batch) is Ok(c) else { fail("fit") }
  let v = c.validate_levels()
  assert_eq(v.folds.length(), 4)
  assert_eq(v.folds[1].concentration, v.folds[2].concentration)
  assert_eq(v.folds[1].rows, [3])
  assert_eq(v.folds[2].rows, [4])
  assert_eq(v.interior_mae, Some(0.0))
  assert_eq(v.folds[1].readings[0].error, Some(0.0))
}

///|
test "insufficient training rows and unidentifiable inner folds withhold the score" {
  let s = "kind,id,concentration,response\nstandard,L,0,1\nstandard,M,1,2\nstandard,H,2,3"
  guard @qc.validate_levels_csv(s) is Ok(a) else { fail("small") }
  assert_eq(a.interior_mae, None)
  assert_eq(a.unavailable, Some("incomplete_interior_folds"))
  assert_true(a.folds.all(f => f.fit is None && f.unavailable is Some(_)))
  let zero = "kind,id,concentration,response\nstandard,L,0,1\nstandard,M,1,5\nstandard,H,3,1\nstandard,H,3,1"
  guard @qc.validate_levels_csv(zero) is Ok(z) else { fail("degenerate fold") }
  assert_eq(
    z.folds[1].unavailable,
    Some("degenerate calibration: constant response"),
  )
  assert_eq(z.interior_mae, None)
  let two = "kind,id,concentration,response\nstandard,L,0,1\nstandard,L,0,2\nstandard,H,1,3\nstandard,H,1,3"
  guard @qc.validate_levels_csv(two) is Ok(b) else { fail("two levels") }
  assert_eq(b.unavailable, Some("no_interior_levels"))
  assert_true(@qc.validate_levels_csv("wrong header") is Err(_))
}

///|
test "row-weighted interior MAE is invariant to common weight rescaling" {
  let a =
    #|kind,id,concentration,response,weight
    #|standard,S0,0,1,2e-18
    #|standard,S1,1,3.2,3e-18
    #|standard,S2,2,4,4e-18
    #|standard,S2,2,4.5,5e-18
    #|standard,S3,3,7,1e-18
  guard @qc.validate_levels_csv(a, weighted=true) is Ok(x) else {
    fail("small")
  }
  guard @qc.validate_levels_csv(
      a.replace_all(old="e-18", new="e22"),
      weighted=true,
    )
    is Ok(y) else {
    fail("large")
  }
  assert_true(ToJson::to_json(x) == ToJson::to_json(y))
  guard x.interior_mae is Some(m) &&
    x.folds[1].mae is Some(p) &&
    x.folds[2].mae is Some(q) else {
    fail("score")
  }
  assert_true((m - (p + 2.0 * q) / 3.0).abs() < 1.0e-14)
  assert_true((m - (p + q) / 2.0).abs() > 1.0e-4)
}
