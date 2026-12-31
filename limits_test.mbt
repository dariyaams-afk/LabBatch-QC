///|
test "bounded CSV records count embedded physical breaks and UTF-16 units" {
  let header = "kind,id,concentration,response\n"
  let first = "sample,\""
  let last = "\",,1"
  let text = first +
    String::make(8192 - first.length() - last.length() - 2, 'X') +
    "\r\n" +
    last
  guard @qc.parse_records(header + text) is Ok(rows) else { fail("at budget") }
  assert_eq(rows[0].end_row, 3)
  assert_eq(rows[0].raw_record, Some(text))
  guard @qc.parse_records(header + text + "0") is Err(msg) else {
    fail("oversize")
  }
  assert_true(msg.contains("row 2") && msg.contains("8192"))
  let emoji = "sample,\"" + String::make(4100, '🍋') + "\",,1"
  assert_true(@qc.parse_csv(header + emoji) is Err(_))
}

///|
test "block control codes and misplaced BOM even inside weighted quoted IDs" {
  let csv = "kind,id,concentration,response,weight\nstandard,L,0,1,1\n"
  for char in ["\u{0000}", "\u{007f}", "\u{FEFF}", "\r"] {
    guard @qc.audit_weighted_csv(csv + "sample,\"X\n" + char + "\",,1,", 5.0, 2)
      is Err(e) else {
      fail("control")
    }
    assert_true(e.contains("row 4"))
  }
}

///|
test "metadata copied to every CSV record has explicit size limits" {
  let source = "kind,id,concentration,response\nstandard,A,0,1\nstandard,B,1,2\nstandard,C,2,3"
  let long = String::make(128, 'T')
  assert_true(
    @qc.audit_csv(
      source,
      5.0,
      2,
      curve_id=long,
      note=String::make(512, '文'),
      x_unit=String::make(64, 'A'),
    )
    is Ok(_),
  )
  assert_true(@qc.audit_csv(source, 5.0, 2, curve_id=long + "X") is Err(_))
  assert_true(@qc.Calibration::from_csv(source, curve_id=long + "X") is Err(_))
  assert_true(@qc.audit_csv(source, 5.0, 2, y_unit=long) is Err(_))
  assert_true(
    @qc.audit_csv(source, 5.0, 2, note=String::make(513, '文')) is Err(_),
  )
}

///|
test "typed and CSV standards can accept new exact sample CSV without row leakage" {
  let source = "kind,id,concentration,response\nstandard,A,0,1\nstandard,B,1,2\nstandard,C,2,3"
  guard @qc.parse_csv(source) is Ok(rows) else { fail("parse") }
  guard @qc.Calibration::from_standards(rows) is Ok(c) else { fail("curve") }
  let sample = "kind,id,concentration,response\nsample,\"A,\nB\",,3.00000000000000001"
  guard c.audit_sample_csv(sample, 10.0, 2) is Ok(a) else {
    fail("decimal sample")
  }
  assert_eq(a.trace.basis, "double_standards_csv_samples")
  assert_eq(a.trace.records[3].end_row, 3)
  assert_eq(a.trace.decisions[0].position, "above_range")
  assert_eq(a.report.quality[0].n_valid, 0)
  assert_true(c.audit_sample_csv("other", 10.0, 2) is Err(_))
}
