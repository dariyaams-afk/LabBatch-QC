///|
test "interval example requires a declared model for non-demo inputs" {
  assert_true(example([]) is Ok({ df: 3, .. }))
  assert_true(example(["--ols-normal", STANDARDS, "4.5"]) is Ok(_))
  assert_true(example(["--wls-normal", "1", STANDARDS, "4.5"]) is Err(_))
  assert_true(example(["--ols-normal", STANDARDS]) is Err("no_sample_readings"))
  assert_true(example(["--guess", STANDARDS, "3"]) is Err(_))
}
