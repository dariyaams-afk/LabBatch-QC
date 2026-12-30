///|
test "CSV text, automatic path and named CLI arguments are distinct" {
  guard options(["qc", EXAMPLE, "5", "3"]) is Ok(text) else {
    fail("v0.1 syntax")
  }
  assert_true(text.input is Text(_))
  assert_eq(text.rsd, 5.0)
  assert_eq(text.minimum, 3)
  guard options([
      "qc", "--rsd", "5e0", "--file", "样,品.csv", "--curve-id", "UV-A", "--out",
      "x.json",
    ])
    is Ok(opts) else {
    fail("named syntax")
  }
  assert_true(opts.input is File("样,品.csv"))
  assert_eq(opts.curve, "UV-A")
  assert_eq(opts.out, Some("x.json"))
  assert_eq(opts.minimum, 2)
  assert_eq(opts.rsd, 5.0)
  assert_true(options(["qc", "a.CSV"]) is Ok({ input: File("a.CSV"), .. }))
}

///|
test "reject ambiguous inputs and lossy limits" {
  for
    args in [
      ["qc", "--file"],
      ["qc", "--file", "a", "--text", "b"],
      ["qc", "--unknown", "1"],
      ["qc", "--out", "x"],
      ["qc", "a", "-1"],
      ["qc", "a", "NaN"],
      ["qc", "a", "1e-400"],
      ["qc", "a", "2.00000000000000000001"],
      ["qc", "a", "5", "1"],
      ["qc", "a", "5", "2", "extra"],
      ["qc", "a", "--out", "--rsd", "3"],
    ] {
    assert_true(options(args) is Err(_))
  }
}
