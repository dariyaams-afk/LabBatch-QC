///|
const SOURCE : String =
  #|kind,id,concentration,response
  #|standard,One,0,0.1
  #|sample,"=1+2",,0.1
  #|standard,"<script>bad()</script>",1,0.2
  #|standard,Three,2,0.3
  #|sample,"=1+2",,0.3
  #|sample,"B,""一""",,0.301

///|
test "exported rows are tied to observations, not regrouped by kind" {
  guard @qc.audit_csv(
      SOURCE,
      5.0,
      3,
      curve_id="A-1",
      x_unit="mg/L",
      y_unit="Abs",
    )
    is Ok(a) else {
    fail("audit")
  }
  let csv = @report.csv(a)
  let rows = csv.split("\r\n").collect()
  assert_true(csv.has_prefix("curve_id,kind,row,end_row,id"))
  assert_true(rows[1].contains("\"A-1\",standard,2,2,\"One\",0,0.1,0.1,0,"))
  assert_true(
    rows[2].contains(
      "\"A-1\",sample,3,3,\"'=1+2\",,0.1,,,0,0,0,lower_endpoint,true,ok",
    ),
  )
  assert_true(rows[3].contains("standard,4,4,"))
  assert_true(
    rows[5].contains(
      "1.9999999999999998,2,2,upper_endpoint,true,ok,rounded_inverse",
    ),
  )
  assert_true(
    rows[6].contains("above_range,false,out_of_range,exact_extrapolation,1,0"),
  )
  assert_true(rows[6].contains("\"B,\"\"一\"\"\""))
  assert_true(csv.contains("\"mg/L\",\"Abs\""))
}

///|
test "HTML has no executable content or unescaped input" {
  guard @qc.audit_csv(
      SOURCE,
      5.0,
      3,
      curve_id="<curve>",
      note="</title><img src=x onerror='1'>",
    )
    is Ok(a) else {
    fail("report")
  }
  let html = @report.html(a)
  assert_false(html.contains("<script"))
  assert_false(html.contains("<img"))
  assert_true(html.contains("&lt;script&gt;bad()&lt;/script&gt;"))
  assert_true(html.contains("&lt;curve&gt;"))
  assert_true(html.contains("data-row=\"4\""))
  assert_true(html.contains("排除 · 外推"))
  assert_true(html.contains("RSD 超限"))
  assert_true(html.contains("有效复测不足"))
  assert_eq(html.split("<circle ").count(), 7)
  assert_eq(html.split("<svg ").count(), 3)
  assert_true(html.contains("1.9999999999999998"))
}

///|
test "calibration only, constant residual plot and extreme numbers render without bogus axes" {
  let text =
    #|kind,id,concentration,response
    #|standard,1,0,-1e308
    #|standard,2,1,0
    #|standard,3,2,1e308
  guard @qc.audit_csv(text, 10.0, 2) is Ok(a) else { fail("extremes") }
  let html = @report.html(a)
  assert_true(html.contains("本批仅包含标准点"))
  assert_false(html.contains("NaN"))
  assert_false(html.contains("Infinity"))
  assert_false(html.contains("id=\"groups\""))
  assert_true(html.contains("无同浓度复测"))
}
