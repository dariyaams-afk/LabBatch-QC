///|
/// Plain-text CSV cells are quoted and get a leading apostrophe if they can
/// start a spreadsheet formula. Original unmodified values stay in JSON.
fn csv_text(s : String) -> String {
  let prefix = match s.trim_start().iter().next() {
    Some('=' | '+' | '-' | '@' | '＝' | '＋' | '－' | '＠') => "'"
    _ =>
      if s.has_prefix("\t") || s.has_prefix("\n") || s.has_prefix("\r") {
        "'"
      } else {
        ""
      }
  }
  "\"" + prefix + s.replace_all(old="\"", new="\"\"") + "\""
}

///|
fn field(value : Double?) -> String {
  match value {
    Some(v) => v.to_string()
    None => ""
  }
}

///|
/// Export one row per observation, in input order. Each sample carries the
/// aggregate for its own ID. Optional numeric fields remain empty if missing.
pub fn csv(a : @qc.Audit) -> String {
  let r = a.report
  let d = a.trace.diagnostics
  let qcs : Map[String, @qc.SampleQC] = Map([])
  for q in r.quality {
    qcs[q.sample_id] = q
  }
  let out = StringBuilder()
  out.write_string(
    "curve_id,kind,row,end_row,id,concentration,response,predicted,residual,inverse_raw,estimate,used,position,valid,flag,reason,n_total,n_valid,mean,sd,rsd_percent,qc_flags,rsd_limit_percent,min_replicates,slope,intercept,r2,min_x,max_x,n_standards,levels,sse,residual_sd,pure_error_ss,lack_of_fit_ss,df_pure_error,df_lack_of_fit,lack_of_fit_f,model_flags,x_unit,y_unit,note,raw_record",
  )
  if a.trace.weighting is Some(_) {
    out.write_string(",model,weight,weight_normalization")
  }
  out.write_string("\r\n")
  let f = r.fit
  let suffix = [
    r.rsd_limit_percent.to_string(),
    r.min_replicates.to_string(),
    f.slope.to_string(),
    f.intercept.to_string(),
    f.r2.to_string(),
    f.min_x.to_string(),
    f.max_x.to_string(),
    f.n.to_string(),
    d.levels.to_string(),
    field(d.sse),
    field(d.residual_sd),
    field(d.pure_error_ss),
    field(d.lack_of_fit_ss),
    d.df_pure_error.to_string(),
    d.df_lack_of_fit.to_string(),
    field(d.lack_of_fit_f),
    csv_text(d.flags.join("|")),
    csv_text(a.trace.x_unit),
    csv_text(a.trace.y_unit),
    csv_text(a.trace.note),
  ].join(",")
  let mut i = 0
  let mut j = 0
  for record in a.trace.records {
    let p = record.observation
    let cells = [
      csv_text(a.trace.curve_id),
      p.kind,
      p.row.to_string(),
      record.end_row.to_string(),
      csv_text(p.id),
      field(p.concentration),
      p.response.to_string(),
    ]
    if p.kind == "standard" {
      let std = r.standards[i]
      i += 1
      cells.push(std.predicted.to_string())
      cells.push(std.residual.to_string())
      for _ in 0..<13 {
        cells.push("")
      }
    } else {
      let sample = r.samples[j]
      let decision = a.trace.decisions[j]
      j += 1
      let group = qcs[p.id]
      cells.append([
        "",
        "",
        field(sample.concentration),
        field(decision.estimate),
        field(decision.used),
        decision.position,
        sample.valid.to_string(),
        sample.flag,
        decision.reason,
        group.n_total.to_string(),
        group.n_valid.to_string(),
        field(group.mean),
        field(group.sd),
        field(group.rsd_percent),
        csv_text(group.flags.join("|")),
      ])
    }
    cells.push(suffix)
    cells.push(csv_text(record.raw_record.unwrap_or("")))
    if a.trace.weighting is Some(w) {
      cells.push(w.model)
      cells.push(if p.kind == "standard" { w.weights[i - 1] } else { "" })
      cells.push(w.normalization)
    }
    out.write_string(cells.join(","))
    out.write_string("\r\n")
  }
  out.to_string()
}
