///|
test "all formats keep the explicit weights in standard order across interleaved rows" {
  let data =
    #|kind,id,concentration,response,weight
    #|standard,A,0,1,1e-100
    #|sample,"@risk",,1.5,
    #|standard,A,1,4,2e-100
    #|sample,"</title><svg onload=evil()>",,5.5000000000000001,
    #|standard,B,2,5,1e-100
  guard @qc.audit_weighted_csv(data, 5.0, 2, curve_id="=bad", note="@cmd")
    is Ok(a) else {
    fail("weighted")
  }
  let csv = @report.csv(a)
  let lines = csv.split("\r\n").collect()
  assert_true(
    lines[0].has_suffix("raw_record,model,weight,weight_normalization"),
  )
  assert_true(lines[1].has_suffix(",wls,1e-100,mean_one"))
  assert_true(lines[2].has_suffix(",wls,,mean_one"))
  assert_true(lines[3].has_suffix(",wls,2e-100,mean_one"))
  assert_true(
    lines[4].contains("above_range,false,out_of_range,exact_extrapolation"),
  )
  assert_true(lines[5].has_suffix(",wls,1e-100,mean_one"))
  assert_true(
    csv.contains("\"'@risk\"") &&
    csv.contains("\"'=bad\"") &&
    csv.contains("\"'@cmd\""),
  )
  let html = @report.html(a)
  assert_true(
    html.contains("WLS 显式加权") && html.contains("<td>2e-100</td>"),
  )
  assert_false(html.contains("<svg onload"))
  assert_true(html.contains("&lt;svg onload"))
  let json = ToJson::to_json(a).stringify()
  assert_true(json.contains("\"schema_version\":\"0.3.0\""))
  assert_true(json.contains("\"weights\":[\"1e-100\",\"2e-100\",\"1e-100\"]"))
}

///|
test "two-file report labels the source even with overlapping line numbers" {
  let standards = "kind,id,concentration,response,weight\nstandard,A,0,1,1\nstandard,A,1,4,2\nstandard,A,2,5,1"
  guard @qc.Calibration::from_weighted_csv(standards) is Ok(c) else {
    fail("fit")
  }
  guard c.audit_sample_csv(
      "kind,id,concentration,response\nsample,\"Q\nR\",,3", 5.0, 2,
    )
    is Ok(a) else {
    fail("read")
  }
  let html = @report.html(a)
  assert_true(
    html.contains("standard 2</td>") && html.contains("sample 2–3</td>"),
  )
  assert_true(html.contains("1.5"))
}

///|
test "typed standards and CSV samples render only records that have raw text" {
  let standards = "kind,id,concentration,response\nstandard,A,0,0\nstandard,B,1,1e308\nstandard,C,1,1e308"
  guard @qc.parse_csv(standards) is Ok(rows) else { fail("rows") }
  guard @qc.Calibration::from_standards(rows) is Ok(c) else { fail("fit") }
  guard c.audit_sample_csv(
      "kind,id,concentration,response\nsample,Q,,-1\nsample,Q,,1e-300", 5.0, 2,
    )
    is Ok(a) else {
    fail("sample")
  }
  let html = @report.html(a)
  assert_true(html.contains("纯误差为零"))
  assert_true(html.contains("反算下溢") && html.contains("低于下界"))
  assert_true(html.contains("sample 2</td>"))
  assert_false(html.contains("standard 2</td>"))
}
