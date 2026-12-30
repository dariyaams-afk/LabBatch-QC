///|
test "axis labels and ties do not change the underlying precision" {
  assert_eq(compact(-0.0), "0")
  assert_eq(compact(1200.0), "1200")
  assert_eq(compact(1.23456789), "1.23457")
  assert_eq(compact(-0.0001234567), "−1.23457e-4")
  assert_eq(compact(9.99999999), "10")
  assert_eq(compact(1.0e200), "1e200")
  assert_eq(compact(5.0e-324), "5e-324")
  assert_eq(ratio(0.0, -1.0e308, 1.0e308), 0.5)
  assert_eq(ratio(1.0e308, -1.0e308, 1.0e308), 1.0)
  assert_eq(ratio(0.0, 0.0, 0.0), 0.5)
}

///|
test "formula prefixes in text are guarded; numeric fields stay numeric" {
  for input in ["=1+1", "+x", " -5", "@x", "＝1", "＋1", "＠1", "\nA"] {
    assert_true(csv_text(input).has_prefix("\"'"))
  }
  assert_eq(csv_text("样品 \"A\",B"), "\"样品 \"\"A\"\",B\"")
  assert_eq(field(Some(-1.0)), "-1")
  assert_eq(field(None), "")
}

///|
test "compact labels fall back when the ends are indistinguishable" {
  let (low, mid, high) = axis_labels(1000000000000000.0, 1000000000000001.0)
  assert_true(low != high)
  assert_eq(mid, "")
  assert_true(number(0.9999999999).contains("0.9999999999"))
  assert_eq(escape("x < y & z"), "x &lt; y &amp; z")
}
