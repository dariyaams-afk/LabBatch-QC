///|
/// Node only supplies bytes and exclusive file creation. UTF-8, CSV, the
/// calculation and report formatting are shared with the other targets.
extern "js" fn read_local(path : String, limit : Int32) -> Bytes =
  #| (path, limit) => {
  #|   const enc = new TextEncoder();
  #|   try {
  #|     const fs = process.getBuiltinModule("node:fs");
  #|     const fd = path === "-" ? 0 : fs.openSync(path, "r");
  #|     const chunks = [];
  #|     let size = 0;
  #|     try {
  #|       while (true) {
  #|         const block = Buffer.allocUnsafe(Math.min(65536, limit - size + 1));
  #|         const n = fs.readSync(fd, block, 0, block.length, null);
  #|         if (n === 0) break;
  #|         size += n;
  #|         if (size > limit) throw new Error("CSV exceeds 16 MiB input limit");
  #|         chunks.push(block.subarray(0, n));
  #|       }
  #|     } finally { if (path !== "-") fs.closeSync(fd); }
  #|     const bytes = Buffer.concat(chunks, size);
  #|     const out = new Uint8Array(bytes.length + 1);
  #|     out.set(bytes, 1);
  #|     return out;
  #|   } catch (error) { return enc.encode("!" + String(error)); }
  #| }

///|
extern "js" fn create_local(path : String, pull : () -> String) -> String =
  #| (path, pull) => {
  #|   try {
  #|     const fs = process.getBuiltinModule("node:fs");
  #|     const fd = fs.openSync(path, "wx");
  #|     try {
  #|       for (let text = pull(); text !== ""; text = pull()) fs.writeFileSync(fd, text);
  #|       fs.fsyncSync(fd);
  #|     } finally { fs.closeSync(fd); }
  #|     return "";
  #|   } catch (error) { return String(error); }
  #| }

///|
fn main {
  let opt = start()
  let text = match opt.input {
    Text(csv) => csv
    File(path) => {
      let buffer = read_local(path, @qc.MAX_CSV_BYTES)
      let body = decode(buffer[1:].to_owned())
      if buffer[0] != b'\x00' {
        abort_cli("cannot read \{path}: \{body}")
      }
      body
    }
  }
  match opt.out {
    None => println(result(text, opt))
    Some(path) => {
      let pieces = if opt.format == "json" {
        match audit_input(text, opt) {
          Ok(a) => @report.json_chunks(a)
          Err(e) => abort_cli(e)
        }
      } else {
        Iter::singleton(result(text, opt))
      }
      let error = create_local(path, () => pieces.next().unwrap_or(""))
      if error != "" {
        abort_cli("cannot create \{path}: \{error}")
      }
    }
  }
}
