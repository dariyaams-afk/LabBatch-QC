///|
const EXAMPLE : String =
  #|kind,id,concentration,response
  #|standard,S0,0,1
  #|standard,S1,1,3
  #|standard,S2,2,5
  #|standard,S3,3,7
  #|sample,A,,3
  #|sample,A,,3.2
  #|sample,B,,9

///|
const USAGE : String =
  #|LabBatch-QC 0.3.0
  #|  moon run cmd/main -- --file PATH [--rsd PERCENT] [--min-replicates N]
  #|  moon run cmd/main -- CSV_TEXT [PERCENT [N]]
  #|  moon run cmd/main -- --text CSV_TEXT [--curve-id ID] [--out PATH]
  #|  --model ols|wls defaults to OLS (four columns). WLS requires a fifth
  #|    weight column: positive decimal for every standard, empty for samples.
  #|  --format json|html|csv selects the report format (default json).
  #|  --format validation outputs leave-one-concentration-level-out JSON.
  #|  --x-unit UNIT --y-unit UNIT --note TEXT attach units and provenance
  #|With no arguments, run a synthetic example. Defaults are 10 percent and 2 repeats.
  #|Files use UTF-8. Existing output files are never replaced. Use --file - for stdin.
  #|File I/O requires Wasm, Native or Node.js 22.13+. Wasm GC supports CSV text.

///|
priv enum Input {
  Text(String)
  File(String)
}

///|
priv struct Options {
  input : Input
  out : String?
  rsd : Double
  minimum : Int32
  curve : String
  x_unit : String
  y_unit : String
  weighted : Bool
  format : String
  note : String
}

///|
fn options(args : Array[String]) -> Result[Options, String] {
  let mut input = None
  let mut out = None
  let mut limit = None
  let mut repeats = None
  let mut curve = None
  let mut x_unit = None
  let mut y_unit = None
  let mut model = None
  let mut format = None
  let mut note = None
  let mut i = 1
  while i < args.length() {
    let arg = args[i]
    i += 1
    if arg.has_prefix("--") {
      if i >= args.length() {
        return Err("missing value for \{arg}")
      }
      let value = args[i]
      if value.has_prefix("--") {
        return Err("missing value for \{arg}")
      }
      i += 1
      match arg {
        "--text" if input is None => input = Some(Text(value))
        "--file" if input is None && value != "" => input = Some(File(value))
        "--out" if out is None && value != "" => out = Some(value)
        "--rsd" if limit is None => limit = Some(value)
        "--min-replicates" if repeats is None => repeats = Some(value)
        "--x-unit" if x_unit is None => x_unit = Some(value)
        "--y-unit" if y_unit is None => y_unit = Some(value)
        "--model" if model is None && value is ("ols" | "wls") =>
          model = Some(value)
        "--format" if format is None &&
          value is ("csv" | "html" | "json" | "validation") =>
          format = Some(value)
        "--note" if note is None => note = Some(value)
        "--curve-id" if curve is None => curve = Some(value)
        _ => return Err("unknown, repeated or empty option \{arg}")
      }
    } else if input is None {
      input = if !arg.contains("\n") &&
        !arg.contains(",") &&
        arg.to_lower().has_suffix(".csv") {
        Some(File(arg))
      } else {
        Some(Text(arg))
      }
    } else if limit is None {
      limit = Some(arg)
    } else if repeats is None {
      repeats = Some(arg)
    } else {
      return Err("unexpected extra argument")
    }
  }
  if input is None && args.length() > 1 {
    return Err("specify --file PATH or --text CSV_TEXT")
  }
  let rsd = match @qc.parse_rsd_limit(limit.unwrap_or("10")) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if !repeats.unwrap_or("2").all(c => c >= '0' && c <= '9') {
    return Err("invalid minimum replicate count")
  }
  let minimum = @string.parse_int(repeats.unwrap_or("2")[:], radix=10) catch {
    _ => return Err("invalid minimum replicate count")
  }
  if !rsd.is_finite() || rsd < 0.0 || minimum < 2 {
    return Err("require finite non-negative RSD and at least 2 replicates")
  }
  Ok({
    input: input.unwrap_or(Text(EXAMPLE)),
    out,
    rsd,
    minimum,
    curve: curve.unwrap_or("C1"),
    weighted: model == Some("wls"),
    format: format.unwrap_or("json"),
    x_unit: x_unit.unwrap_or(""),
    y_unit: y_unit.unwrap_or(""),
    note: note.unwrap_or(if input is None { "内置合成样例" } else { "" }),
  })
}

///|
fn[T] abort_cli(reason : String) -> T {
  println("ERROR: \{reason}")
  @env.exit(2)
}

///|
#cfg(target="js")
fn arguments() -> Array[String] {
  // Node prepends both its executable and the entry script.
  @env.args()[1:].to_owned()
}

///|
#cfg(not(target="js"))
fn arguments() -> Array[String] {
  @env.args()
}

///|
fn start() -> Options {
  let args = arguments()
  if args.length() == 2 && (args[1] == "--help" || args[1] == "-h") {
    println(USAGE)
    @env.exit(0)
  }
  if args.length() == 2 && args[1] == "--version" {
    println("LabBatch-QC 0.3.0")
    @env.exit(0)
  }
  match options(args) {
    Ok(o) => o
    Err(e) => abort_cli(e)
  }
}

///|
#cfg(not(target="wasm-gc"))
fn decode(bytes : Bytes) -> String {
  match @qc.decode_csv(bytes) {
    Ok(s) => s
    Err(e) => abort_cli(e)
  }
}

///|
fn result(text : String, opt : Options) -> String {
  match render(text, opt) {
    Ok(data) => data
    Err(e) => abort_cli(e)
  }
}

///|
fn audit_input(text : String, opt : Options) -> Result[@qc.Audit, String] {
  if opt.weighted {
    @qc.audit_weighted_csv(
      text,
      opt.rsd,
      opt.minimum,
      curve_id=opt.curve,
      x_unit=opt.x_unit,
      y_unit=opt.y_unit,
      note=opt.note,
    )
  } else {
    @qc.audit_csv(
      text,
      opt.rsd,
      opt.minimum,
      curve_id=opt.curve,
      x_unit=opt.x_unit,
      y_unit=opt.y_unit,
      note=opt.note,
    )
  }
}

///|
fn render(text : String, opt : Options) -> Result[String, String] {
  if opt.format == "validation" {
    return @qc.validate_levels_csv(
      text,
      weighted=opt.weighted,
      curve_id=opt.curve,
    ).map(cv => @json.to_json(cv).stringify())
  }
  audit_input(text, opt).map(a => {
    match opt.format {
      "csv" => @report.csv(a)
      "html" => @report.html(a)
      _ => @json.to_json(a).stringify()
    }
  })
}
