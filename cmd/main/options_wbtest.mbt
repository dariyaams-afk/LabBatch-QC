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

///|
test "format switch and labeled reports use one audited batch" {
  for fmt in ["html", "csv", "json"] {
    guard options([
        "qc",
        "--text",
        EXAMPLE,
        "--format",
        fmt,
        "--rsd",
        "5",
        "--min-replicates",
        "3",
        "--curve-id",
        "demo123",
        "--note",
        "check flag",
        "--x-unit",
        "mg/L",
        "--y-unit",
        "Abs",
      ])
      is Ok(o) else {
      fail("options")
    }
    let rendered = result(EXAMPLE, o)
    assert_true(rendered.contains("demo123"))
    assert_true(rendered.contains("check flag"))
    assert_true(rendered.contains("mg/L"))
    match fmt {
      "json" => {
        assert_true(rendered.contains("\"schema_version\":\"0.2.0\""))
        assert_true(rendered.contains("\"n_valid\":2"))
        assert_true(rendered.contains("\"position\":\"above_range\""))
      }
      "html" => assert_true(rendered.contains("有效复测不足"))
      _ => assert_true(rendered.contains("rsd_above_limit"))
    }
  }
  for bad in ["0", "1", "1_000", "+2", "3.0", "2147483648"] {
    assert_true(options(["qc", EXAMPLE, "--min-replicates", bad]) is Err(_))
  }
  assert_true(options(["qc", EXAMPLE, "--format", "xls"]) is Err(_))
  assert_true(
    options(["qc", EXAMPLE, "--format", "html", "--format", "csv"]) is Err(_),
  )
}
