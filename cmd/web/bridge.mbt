///|
fn issue(message : String) -> String {
  Json::object({ "error": Json::string(message) }).stringify()
}

///|
#export_name("decodeFile")
pub fn decode_file(bytes : Bytes) -> String {
  match @qc.decode_csv(bytes) {
    Err(e) => issue(e)
    Ok(text) => Json::object({ "text": Json::string(text) }).stringify()
  }
}

///|
#export_name("evaluate")
pub fn evaluate(
  text : String,
  limit : String,
  repeats : String,
  curve : String,
  x_unit : String,
  y_unit : String,
  note : String,
  model : String,
) -> String {
  let threshold = match @qc.parse_rsd_limit(limit) {
    Err(e) => return issue(e)
    Ok(n) => n
  }
  if !repeats.all(c => c >= '0' && c <= '9') {
    return issue("invalid minimum replicate count")
  }
  let minimum = @string.parse_int(repeats[:], radix=10) catch {
    _ => return issue("invalid minimum replicate count")
  }
  if text.length() > 1048576 || text.split("\n").count() > 5000 {
    return issue("browser limit: 1 MiB, 5000 lines")
  }
  let audit = if model == "wls" {
    @qc.audit_weighted_csv(
      text,
      threshold,
      minimum,
      curve_id=curve,
      x_unit~,
      y_unit~,
      note~,
    )
  } else if model == "ols" {
    @qc.audit_csv(
      text,
      threshold,
      minimum,
      curve_id=curve,
      x_unit~,
      y_unit~,
      note~,
    )
  } else {
    return issue("unknown model")
  }
  match audit {
    Err(e) => issue(e)
    Ok(batch) => {
      let data = @json.to_json(batch)
      Json::object({
        "json": Json::string(data.stringify()),
        "csv": Json::string(@report.csv(batch)),
        "html": Json::string(@report.html(batch)),
      }).stringify()
    }
  }
}

///|
/// User-triggered diagnostic. Bind to the same core as --format validation.
#export_name("validateLevels")
pub fn validate_levels(text : String, model : String, curve : String) -> String {
  guard model is ("ols" | "wls") else { return issue("unknown model") }
  match @qc.validate_levels_csv(text, weighted=model == "wls", curve_id=curve) {
    Ok(validation) => @json.to_json(validation).stringify()
    Err(e) => issue(e)
  }
}
