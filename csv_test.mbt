///|
test "BOM, leading whitespace, quoted header, CRLF, Unicode and escaped quotes" {
  let text = "\u{FEFF}  \"kind\", id, concentration , \"response\" \r\n\r\nstandard,标准⚗, .0, +1.0e-1\r\n standard ,S,1.,.2\r\nstandard,S,2,3E-1\r\nsample, \"A, \"\"甲\"\" 🎯\" , , 0.1 \r\n"
  guard @qc.parse_records(text) is Ok(records) else { fail("quoted records") }
  assert_eq(records.length(), 4)
  assert_eq(records[0].observation.row, 3)
  assert_eq(records[0].observation.id, "标准⚗")
  assert_eq(records[0].observation.response, 0.1)
  assert_eq(records[1].observation.id, "S")
  assert_eq(records[3].observation.id, "A, \"甲\" 🎯")
  assert_eq(
    records[3].raw_record,
    Some("sample, \"A, \"\"甲\"\" 🎯\" , , 0.1 "),
  )
  assert_eq(records[3].end_row, 6)
}

///|
test "multiline IDs preserve start and end lines and unmodified record spelling" {
  let text = "kind,id,concentration,response\r\nsample,\"A,\r\nB\",,3\r\nsample,\"A,\nB\",,3.0"
  guard @qc.parse_records(text) is Ok(rows) else { fail("multiline") }
  assert_eq(rows.length(), 2)
  assert_eq(rows[0].observation.id, "A,\nB")
  assert_eq(rows[0].observation.row, 2)
  assert_eq(rows[0].end_row, 3)
  assert_eq(rows[0].raw_record, Some("sample,\"A,\r\nB\",,3"))
  assert_eq(rows[1].observation.row, 4)
  assert_eq(rows[1].end_row, 5)
  assert_eq(rows[1].observation.id, rows[0].observation.id)
}

///|
test "quotation, row shape and numerical failures identify the physical line" {
  for
    bad in [
      "sample,\"abc,,1", "sample,a\"b,,1", "sample,\"a\" x,,1", "sample,\"a\" \"b\",,1",
      "sample,A,1,2", "sample,, ,0", "sample,A,,1,2", "sample,A,,1\r2", "sample,B,,1e500",
      "sample,B,,1e-350", "sample,C,,NaN", "sample,C,,Inf", "sample,C,,0x2", "sample,C,,1_0",
      "sample,C,,1e+", "standard,S, ,2", "standard,S,-1,5", "unknown,X,,2", "sample,A\u{0},,2",
      "sample,\u{FEFF}S,,2",
    ] {
    let text = "kind,id,concentration,response\nstandard,S,0,1\n\n" + bad
    guard @qc.parse_csv(text) is Err(msg) else { fail(bad) }
    assert_true(msg.has_prefix("row 4:"))
  }
  assert_true(@qc.parse_csv("") is Err(_))
  assert_true(@qc.parse_csv("  \n\t\n") is Err(_))
  assert_true(@qc.parse_csv("kind,id,concentration,response\n") is Err(_))
}

///|
test "bad UTF-8 is rejected even when it occurs inside a sample ID" {
  guard @qc.decode_csv(b"a\r\nb\nC\xFF") is Err(msg) else {
    fail("malformed UTF-8")
  }
  assert_eq(msg, "row 3: invalid UTF-8 at byte 7")
  assert_true(@qc.decode_csv(b"\xC0\x80") is Err(_))
  assert_eq(@qc.decode_csv(b"\xEF\xBB\xBFok"), Ok("\u{FEFF}ok"))
}

///|
test "a real extrapolation can round to exactly the same Double as an endpoint" {
  let text =
    #|kind,id,concentration,response
    #|standard,S0,0,0.1
    #|standard,S1,1,0.2
    #|standard,S2,2,0.3
    #|sample,A,,0.099999999999999999999
    #|sample,A,,0.100000000000000000000
    #|sample,A,,0.299999999999999999999
    #|sample,A,,0.300000000000000000001
  guard @qc.run_csv(text, 150.0, 2) is Ok(r) else { fail("precise decimals") }
  assert_eq(r.samples.map(p => p.response), [0.1, 0.1, 0.3, 0.3])
  assert_eq(r.samples.map(p => p.valid), [false, true, true, false])
  assert_eq(r.quality[0].n_valid, 2)
  assert_eq(r.quality[0].flags, ["invalid_replicates"])
}
