///|
test "weighted CLI is explicit, unambiguous and shares all three exporters" {
  let text = "kind,id,concentration,response,weight\nstandard,A,0,1,1\nstandard,B,1,4,2\nstandard,C,2,5,1"
  guard options(["qc", "--text", text, "--model", "wls"]) is Ok(o) else {
    fail("options")
  }
  assert_true(o.weighted)
  assert_true(render(EXAMPLE, o) is Err(_))
  assert_true(render(text, o) is Ok(json) && json.contains("\"intercept\":1.5"))
  assert_true(
    render(text, { ..o, format: "csv", }) is Ok(csv) &&
    csv.contains("wls,2,mean_one"),
  )
  assert_true(
    render(text, { ..o, format: "html", }) is Ok(html) &&
    html.contains("WLS 显式加权"),
  )
  assert_true(
    options(["qc", EXAMPLE, "--model", "ols"]) is Ok({ weighted: false, .. }),
  )
  assert_true(
    options(["qc", EXAMPLE, "--model", "wls", "--model", "ols"]) is Err(_),
  )
  assert_true(options(["qc", EXAMPLE, "--model", "auto"]) is Err(_))
}
