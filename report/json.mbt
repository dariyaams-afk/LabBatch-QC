///|
/// Encode a bounded slice using the standard JSON serializer. Keep the
/// outer brackets once and put commas *only* between non-empty slices.
fn[T : ToJson] json_rows(rows : Array[T]) -> Iter[String] {
  if rows.is_empty() {
    return Iter::singleton("[]")
  }
  let mut offset = 0
  Iter(fn() {
    if offset == rows.length() {
      return None
    }
    let start = offset
    offset = (start + 256).min(rows.length())
    let text = ToJson::to_json(rows[start:offset].to_owned()).stringify()
    let last = if offset == rows.length() {
      text.length()
    } else {
      text.length() - 1
    }
    let prefix = if start == 0 { "[" } else { "," }
    Some(prefix + text[1:last].to_owned())
  })
}

///|
/// A lazy, ordered stream of JSON fragments. Concatenation reproduces
/// ToJson::to_json(a).stringify(). Consume once without mutating the Audit.
/// This bounds the temporary JSON tree, not the resident audit itself.
pub fn json_chunks(a : @qc.Audit) -> Iter[String] {
  let r = a.report
  let t = a.trace
  let version = if t.weighting is Some(_) { "0.3.0" } else { "0.2.0" }
  let begin = "{\"schema_version\":\"\{version}\",\"fit\":" +
    ToJson::to_json(r.fit).stringify() +
    ",\"standards\":"
  let meta = ",\"rsd_limit_percent\":" +
    ToJson::to_json(r.rsd_limit_percent).stringify() +
    ",\"min_replicates\":" +
    ToJson::to_json(r.min_replicates).stringify() +
    ",\"trace\":{\"curve_id\":" +
    Json::string(t.curve_id).stringify() +
    ",\"basis\":" +
    Json::string(t.basis).stringify() +
    ",\"x_unit\":" +
    Json::string(t.x_unit).stringify() +
    ",\"y_unit\":" +
    Json::string(t.y_unit).stringify() +
    ",\"note\":" +
    Json::string(t.note).stringify() +
    ",\"records\":"
  let tail = ",\"diagnostics\":" + ToJson::to_json(t.diagnostics).stringify()
  let end = match t.weighting {
    None => Iter::singleton(tail + "}}")
    Some(w) =>
      Iter::singleton(
        tail +
        ",\"weighting\":{\"model\":" +
        Json::string(w.model).stringify() +
        ",\"weights\":",
      )
      .concat(json_rows(w.weights))
      .concat(
        Iter::singleton(
          ",\"normalization\":" +
          Json::string(w.normalization).stringify() +
          "}}}",
        ),
      )
  }
  Iter::singleton(begin)
  .concat(json_rows(r.standards))
  .concat(Iter::singleton(",\"samples\":"))
  .concat(json_rows(r.samples))
  .concat(Iter::singleton(",\"quality\":"))
  .concat(json_rows(r.quality))
  .concat(Iter::singleton(meta))
  .concat(json_rows(t.records))
  .concat(Iter::singleton(",\"decisions\":"))
  .concat(json_rows(t.decisions))
  .concat(end)
}
