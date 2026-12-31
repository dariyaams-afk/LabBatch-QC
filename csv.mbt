///|
/// Maximum UTF-8 byte length for CLI files and decoded byte buffers.
pub const MAX_CSV_BYTES : Int32 = 16777216

///|
priv enum FieldState {
  Start
  Unquoted
  Quoted
  AfterQuote
  Trailing
}

///|
fn cell_value(buf : StringBuilder, state : FieldState) -> String {
  let contents = buf.to_string()
  buf.reset()
  match state {
    AfterQuote | Trailing => contents
    _ => contents.trim().to_owned()
  }
}

///|
fn read_decimal(
  cell : String,
  row : Int32,
  name : String,
) -> Result[(Decimal, Double), String] {
  let exact = match decimal(cell.trim().to_owned(), row) {
    Err(e) => return Err("\{e} (\{name})")
    Ok(d) => d
  }
  let value = quotient(exact.coefficient, pow10(exact.places))
  if !value.is_finite() || (value == 0.0 && !exact.coefficient.is_zero()) {
    return Err("row \{row}: \{name} outside binary64 range")
  }
  Ok((exact, value))
}

///|
fn make_input(
  fields : Array[String],
  row : Int32,
  end_row : Int32,
  raw_record : String,
) -> Result[Input, String] {
  let kind = fields[0].trim().to_owned()
  let id = fields[1]
  if id.trim() == "" || id.contains_char('\t') {
    return Err("row \{row}: invalid id")
  }
  let (x, concentration) = match kind {
    "standard" =>
      match read_decimal(fields[2], row, "concentration") {
        Ok((d, v)) => {
          if v < 0.0 {
            return Err("row \{row}: negative concentration")
          }
          (d, Some(v))
        }
        Err(e) => return Err(e)
      }
    "sample" => {
      if fields[2].trim() != "" {
        return Err("row \{row}: sample concentration must be blank")
      }
      ({ coefficient: int_of(0), places: 0, }, None)
    }
    _ => return Err("row \{row}: expected standard or sample")
  }
  let (y, response) = match read_decimal(fields[3], row, "response") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let weight = if fields.length() == 5 {
    if kind == "sample" {
      if fields[4].trim() != "" {
        return Err("row \{row}: sample weight must be blank")
      }
      None
    } else {
      match read_weight(fields[4], row) {
        Ok(w) => Some(w)
        Err(e) => return Err(e)
      }
    }
  } else {
    None
  }
  let observation = { kind, id, concentration, response, row, }
  Ok({ observation, x, y, weight, raw_record: Some(raw_record), end_row, })
}

///|
/// Parse one physical line at a time. Quotes may span lines. Keep record
/// boundaries in the original UTF-16 string so a report can cite the exact
/// input, including spaces, quoting and any embedded CRLF.
fn csv_inputs(
  text : String,
  weighted~ : Bool = false,
) -> Result[Array[Input], String] {
  if text.length() > MAX_CSV_BYTES {
    return Err("CSV exceeds 16777216 UTF-16 code units")
  }
  let names = ["kind", "id", "concentration", "response"]
  if weighted {
    names.push("weight")
  }
  let expected = if weighted {
    "five fields (WLS requires weight)"
  } else {
    "four fields (for a weight column select WLS)"
  }
  let inputs = []
  let fields : Array[String] = []
  let field = StringBuilder()
  let mut state = Start
  let mut physical = 0
  let mut start_row = 1
  let mut start_offset = 0
  let mut header = false
  for raw in text.split("\n") {
    physical += 1
    let offset = raw.start_offset()
    let next = offset + raw.length()
    let crlf = next < text.length() && raw.has_suffix("\r")
    let end = if crlf { next - 1 } else { next }
    let first = if physical == 1 && raw.has_prefix("\u{FEFF}") {
      offset + 1
    } else {
      offset
    }
    let line = text[first:end]
    if state is Quoted {
      field.write_char('\n')
    } else {
      if line.trim() == "" && !line.contains_char('\r') {
        continue
      }
      start_row = physical
      start_offset = first
    }
    if end - start_offset > 8192 {
      return Err("row \{start_row}: CSV record exceeds 8192 UTF-16 code units")
    }
    for ch in line {
      if (ch.to_int() < 32 && ch != '\t') || ch == '\u{FEFF}' || ch == '\u{7F}' {
        return Err(
          "row \{physical}: unexpected control character or misplaced BOM",
        )
      }
      match (state, ch) {
        (Quoted, '"') => state = AfterQuote
        (Quoted, _) => field.write_char(ch)
        (AfterQuote, '"') => {
          field.write_char('"')
          state = Quoted
        }
        (_, ',') => {
          fields.push(cell_value(field, state))
          if fields.length() >= names.length() {
            return Err("row \{start_row}: expected \{expected}")
          }
          state = Start
        }
        (Start, '"') => state = Quoted
        (Start, ' ' | '\t') => ()
        (AfterQuote | Trailing, ' ' | '\t') => state = Trailing
        (AfterQuote | Trailing, _) =>
          return Err("row \{physical}: text after closing quote")
        (Unquoted, '"') => return Err("row \{physical}: unexpected quote")
        _ => {
          field.write_char(ch)
          state = Unquoted
        }
      }
    }
    if state is Quoted {
      continue
    }
    fields.push(cell_value(field, state))
    state = Start
    if fields.length() != names.length() {
      return Err("row \{start_row}: expected \{expected}")
    }
    if !header {
      if fields.map(s => s.trim().to_owned()) != names {
        return Err("row \{start_row}: expected \{names.join(",")}")
      }
      header = true
    } else {
      if inputs.length() >= 100000 {
        return Err("row \{start_row}: CSV exceeds 100000 observations")
      }
      match
        make_input(
          fields,
          start_row,
          physical,
          text[start_offset:end].to_owned(),
        ) {
        Ok(input) => inputs.push(input)
        Err(e) => return Err(e)
      }
    }
    fields.clear()
  }
  if state is Quoted {
    return Err("row \{start_row}: unterminated quoted field")
  }
  if !header {
    return Err("row 1: missing header")
  }
  if inputs.is_empty() {
    return Err("row \{physical}: no observations")
  }
  Ok(inputs)
}

///|
/// Parse CSV into the original typed API. Use run_csv or audit_csv to retain
/// decimal precision beyond what a Double alone can encode.
pub fn parse_csv(text : String) -> Result[Array[Observation], String] {
  match csv_inputs(text) {
    Ok(rows) => Ok(rows.map(r => r.observation))
    Err(e) => Err(e)
  }
}

///|
/// Decode UTF-8 strictly. Report the physical line and one-based byte offset
/// of malformed input, including a possible prefix BOM in the byte count.
pub fn decode_csv(bytes : Bytes) -> Result[String, String] {
  if bytes.length() > MAX_CSV_BYTES {
    return Err("CSV exceeds 16 MiB input limit")
  }
  let text = @utf8.decode(bytes[:], ignore_bom=false) catch {
    _ => return Err(malformed_utf8(bytes))
  }
  Ok(text)
}

///|
/// Only scan the slow path on a decoding error. Do not depend on private
/// fields of the standard library's Malformed error.
fn malformed_utf8(bytes : Bytes) -> String {
  let mut line = 1
  let mut pos = 0
  while pos < bytes.length() {
    let b = bytes[pos]
    if b < b'\x80' {
      if b == b'\n' {
        line += 1
      }
      pos += 1
      continue
    }
    let width = if b < b'\xe0' { 2 } else if b < b'\xf0' { 3 } else { 4 }
    let end = (pos + width).min(bytes.length())
    let _ = @utf8.decode(bytes[pos:end], ignore_bom=false) catch {
      _ => return "row \{line}: invalid UTF-8 at byte \{pos + 1}"
    }
    pos = end
  }
  "row \{line}: invalid UTF-8"
}

///|
/// The observation row is the first physical line. An input created by the
/// typed API has no CSV spelling, so raw_record is then absent.
#derive(Debug, ToJson)
pub struct SourceRecord {
  observation : Observation
  end_row : Int32
  raw_record : String?
}

///|
fn Input::source_record(p : Input) -> SourceRecord {
  { observation: p.observation, end_row: p.end_row, raw_record: p.raw_record, }
}

///|
/// Get the input records in file order, without fitting the calibration.
pub fn parse_records(text : String) -> Result[Array[SourceRecord], String] {
  match csv_inputs(text) {
    Ok(rows) => Ok(rows.map(p => p.source_record()))
    Err(e) => Err(e)
  }
}
