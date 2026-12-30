///|
fn main {
  let opt = start()
  if opt.out is Some(_) {
    abort_cli("Wasm GC has no core file I/O. Use --target wasm or native.")
  }
  match opt.input {
    Text(csv) => println(result(csv, opt))
    File(path) =>
      abort_cli(
        "Wasm GC cannot read \{path}. It supports --text. For files use --target wasm or native.",
      )
  }
}
