///|
/// Bound the input before decoding, including non-seekable stdin.
async fn read_limited(reader : &@io.BinaryReader) -> Bytes {
  let buffer = @buffer.Buffer()
  while reader.read() is Some(chunk) {
    if chunk.length() > @qc.MAX_CSV_BYTES - buffer.length() {
      abort_cli("CSV exceeds 16 MiB input limit")
    }
    buffer.write_bytesview(chunk[:])
  }
  buffer.to_bytes()
}

///|
async fn read_path(path : String) -> Bytes {
  let file = @fs.open(path[:], mode=ReadOnly)
  defer file.close()
  read_limited(file)
}

///|
/// Finish validation before creating anything. Do not construct a second
/// full object graph for large JSON files. Flush data once after the last chunk.
async fn write_json_file(path : String, a : @qc.Audit) -> Unit {
  let file = @fs.open(
    path[:],
    mode=WriteOnly,
    create_mode=CreateNew,
    sync=NoSync,
  )
  defer file.close()
  for piece in @report.json_chunks(a) {
    file.text.write(piece[:])
  }
  file.sync(only_data=true)
}

///|
async fn main {
  let opt = start()
  let text = match opt.input {
    Text(csv) => csv
    File(path) => {
      let bytes = if path == "-" {
        read_limited(@stdio.stdin) catch {
          _ => abort_cli("cannot read from stdin")
        }
      } else {
        read_path(path) catch {
          e => abort_cli("cannot read \{path}: \{e}")
        }
      }
      decode(bytes)
    }
  }
  if opt.format == "json" && opt.out is Some(path) {
    let audit = match audit_input(text, opt) {
      Err(e) => abort_cli(e)
      Ok(a) => a
    }
    write_json_file(path, audit) catch {
      e => abort_cli("cannot create or write \{path}: \{e}")
    }
    return
  }
  let output = result(text, opt)
  match opt.out {
    None => println(output)
    Some(path) =>
      @fs.write_text(path[:], output[:], create_mode=CreateNew) catch {
        e => abort_cli("cannot create \{path}: \{e}")
      }
  }
}
