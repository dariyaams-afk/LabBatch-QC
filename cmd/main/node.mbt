///|
/// Node only supplies bytes and exclusive file creation. UTF-8, CSV, the
/// calculation and report formatting are shared with the other targets.
extern "js" fn read_local(path : String) -> Bytes =
  #| (path) => {
  #|   const enc = new TextEncoder();
  #|   try {
  #|     const fs = process.getBuiltinModule("node:fs");
  #|     const bytes = fs.readFileSync(path === "-" ? 0 : path);
  #|     const out = new Uint8Array(bytes.length + 1);
  #|     out.set(bytes, 1);
  #|     return out;
  #|   } catch (error) { return enc.encode("!" + String(error)); }
  #| }

///|
extern "js" fn create_local(path : String, contents : String) -> String =
  #| (path, contents) => {
  #|   try {
  #|     process.getBuiltinModule("node:fs").writeFileSync(path, contents, { flag: "wx" });
  #|     return "";
  #|   } catch (error) { return String(error); }
  #| }

///|
fn main {
  let opt = start()
  let text = match opt.input {
    Text(csv) => csv
    File(path) => {
      let buffer = read_local(path)
      let body = decode(buffer[1:].to_owned())
      if buffer[0] != b'\x00' {
        abort_cli("cannot read \{path}: \{body}")
      }
      body
    }
  }
  let output = result(text, opt)
  match opt.out {
    None => println(output)
    Some(path) => {
      let error = create_local(path, output)
      if error != "" {
        abort_cli("cannot create \{path}: \{error}")
      }
    }
  }
}
