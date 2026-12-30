///|
async fn main {
  let opt = start()
  let text = match opt.input {
    Text(csv) => csv
    File(path) => {
      let bytes = if path == "-" {
        @stdio.stdin.read_all() catch {
          _ => abort_cli("cannot read from stdin")
        }
      } else {
        @fs.read_binary(path[:]) catch {
          e => abort_cli("cannot read \{path}: \{e}")
        }
      }
      decode(bytes)
    }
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
