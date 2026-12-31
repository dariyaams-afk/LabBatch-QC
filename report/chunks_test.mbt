///|
test "chunked JSON and the structured audit agree across every slice boundary" {
  let head = "kind,id,concentration,response,weight"
  for size in [255, 256, 257, 512, 513] {
    let rows = [head]
    for i in 0..<size {
      rows.push("standard,S\{i},\{i},\{2*i+1},\{i+1}")
      rows.push("sample,\"T\{i},🍋\"\"\",,3,")
    }
    guard @qc.audit_weighted_csv(
        rows.join("\r\n"),
        0.0,
        2,
        curve_id="a\"b",
        note="[] \\ \" — 例",
      )
      is Ok(a) else {
      fail("batch")
    }
    let expected = ToJson::to_json(a).stringify()
    assert_eq(@report.json_chunks(a).join(""), expected)
  }
}

///|
test "chunked OLS has empty sample arrays without dangling separators" {
  let text = "kind,id,concentration,response\nstandard,A,0,1\nstandard,B,1,3\nstandard,C,2,5"
  guard @qc.audit_csv(text, 2.5, 3) is Ok(a) else { fail("calibration only") }
  assert_eq(@report.json_chunks(a).join(""), ToJson::to_json(a).stringify())
}
