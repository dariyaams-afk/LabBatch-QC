///|
test "binary64 halfway cases round to even, including across a binade" {
  let n = int_of(1) << 53
  assert_eq(quotient(n + int_of(1), n), 1.0)
  assert_eq(
    quotient(n + int_of(3), n).reinterpret_as_uint64(),
    0x3ff0000000000002UL,
  )
  assert_eq(quotient((n << 1) - int_of(1), n), 2.0)
  assert_eq(quotient(-n - int_of(1), n), -1.0)
  assert_eq(root_quotient((n + int_of(1)) * (n + int_of(1)), n * n), 1.0)
  assert_eq(
    root_quotient((n + int_of(3)) * (n + int_of(3)), n * n).reinterpret_as_uint64(),
    0x3ff0000000000002UL,
  )
}

///|
test "subnormals, signed ratios, overflow and square-root scaling" {
  let one = int_of(1)
  let tiny = one << 1074
  assert_eq(quotient(one, tiny).reinterpret_as_uint64(), 1UL)
  assert_eq(quotient(one, tiny << 1), 0.0)
  assert_eq(quotient(int_of(3), tiny << 1).reinterpret_as_uint64(), 2UL)
  assert_eq(root_quotient(one, tiny * tiny).reinterpret_as_uint64(), 1UL)
  assert_eq(root_quotient(one, (tiny * tiny) << 2), 0.0)
  assert_eq(
    root_quotient(int_of(9), (tiny * tiny) << 2).reinterpret_as_uint64(),
    2UL,
  )
  assert_eq(quotient(one << 1024, one), @double.infinity)
  assert_eq(quotient(-one << 1024, one), @double.neg_infinity)
  assert_eq(quotient((one << 1024) - (one << 971), one), @double.max_value)
  assert_eq(root_quotient(one << 2048, one), @double.infinity)
}

///|
test "decimal grammar never silently folds malformed numbers into zero" {
  for
    bad in [
      "", "1.2.3", "1e401", "-.", "--1", "++4", "1e+", "nan", "infinity", "2_1",
      "0x1p2", "1.1e1-2", "1e+4e3", " 0",
    ] {
    assert_true(decimal(bad, 99) is Err(_))
  }
  for good in ["-0.0015", "-.00150", "-15E-4", "-1.5e-03"] {
    guard decimal(good, 2) is Ok(d) else { fail(good) }
    assert_eq(d.scaled(6), int_of(-1500))
  }
}

///|
test "all nonfinite typed values rejected before fitting or grouping" {
  for v in [@double.not_a_number, @double.infinity, @double.neg_infinity] {
    let bad : Observation = {
      kind: "standard",
      id: "S",
      concentration: Some(v),
      response: 5.0,
      row: 11,
    }
    assert_true(typed_inputs([bad]) is Err(_))
    assert_true(
      typed_inputs([{ ..bad, concentration: Some(1.0), response: v, }])
      is Err(_),
    )
    assert_true(
      typed_inputs([
        { ..bad, kind: "sample", concentration: None, response: v, },
      ])
      is Err(_),
    )
    assert_true(analyze([], v, 2) is Err("invalid QC settings"))
  }
}
