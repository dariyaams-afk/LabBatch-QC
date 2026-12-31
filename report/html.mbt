///|
const STYLE : String =
  #|:root{color-scheme:light;--ink:#142e39;--paper:#fff;--teal:#006963;--line:#d9e4e1;--muted:#51686e;--clay:#9a421d}
  #|*{box-sizing:border-box}body{margin:0;background:#edf2f1;color:var(--ink);font:14px/1.55 system-ui,"Microsoft YaHei",sans-serif}
  #|main{max-width:1160px;margin:24px auto;background:var(--paper);padding:30px 38px 24px;box-shadow:0 4px 24px #1534370a}
  #|header{display:flex;justify-content:space-between;align-items:flex-start;gap:18px;padding-bottom:20px;border-bottom:2px solid var(--ink)}
  #|h1,h2,h3,p,figure{margin:0}h1{font-size:28px;line-height:1.3;letter-spacing:.02em}h2{font-size:18px;margin:22px 0 10px;display:flex;gap:10px;align-items:center}h2 i{font:600 13px Consolas,monospace;color:var(--teal)}h3{font-size:15px}
  #|.brand{font-weight:750;letter-spacing:.11em;font-size:12px;color:var(--teal);margin-bottom:6px}.identity{max-width:55%;text-align:right;overflow-wrap:anywhere}.identity strong{display:block;font-size:16px}.meta,.help,.na,small{color:var(--muted);font-size:12px}.help{margin-top:8px}.source{margin-top:12px;padding-left:12px;border-left:3px solid #558f87;overflow-wrap:anywhere}
  #|.summary{display:grid;grid-template-columns:repeat(4,1fr);gap:1px;margin:18px 0;background:var(--line);border:1px solid var(--line)}
  #|.summary>div{padding:12px 15px;background:#f4f8f7}.summary b{display:block;font-size:22px;font-variant-numeric:tabular-nums;line-height:1.35}.review{color:var(--clay)}.ok{color:var(--teal)}
  #|.formula,.tags{display:flex;flex-wrap:wrap;gap:6px 20px;align-items:baseline;color:var(--muted);font-variant-numeric:tabular-nums}.formula strong{color:var(--ink);font-size:16px;overflow-wrap:anywhere}.tags{margin:6px 0}.tags b{color:var(--ink);font-weight:600}
  #|.charts{display:grid;grid-template-columns:repeat(2,minmax(0,1fr));gap:12px;margin:13px 0}.charts>figure{border:1px solid var(--line);padding:12px 12px 5px;break-inside:avoid}figure h3{display:flex;gap:8px;justify-content:space-between;flex-wrap:wrap}figure small{font-weight:400;overflow-wrap:anywhere}svg{width:100%;height:auto;display:block}
  #|.scroll{overflow-x:auto}table{border-collapse:collapse;width:100%;font-variant-numeric:tabular-nums;line-height:1.45;font-size:13px}th,td{text-align:right;white-space:nowrap;border-bottom:1px solid var(--line);padding:9px 10px}th{font-weight:600;background:#eff5f4;color:#324f56;font-size:12px}td:first-child,th:first-child,.left{text-align:left}.wrap{min-width:95px;max-width:300px;white-space:pre-wrap;overflow-wrap:anywhere;text-align:left}
  #|tr.alert{background:#fffbf6}tr:target{outline:2px solid var(--teal);outline-offset:-2px}.badge{display:inline-block;border-radius:4px;margin:1px 5px 1px 0;padding:2px 7px;font-size:12px;white-space:nowrap;background:#fbebde;color:#8d3d18}.clear{color:#00655f;background:#e4f3ef}
  #|a{color:var(--teal);text-decoration:underline;text-underline-offset:3px}details{margin:20px 0}summary{cursor:pointer;font-weight:600}code{font:12px/1.5 Consolas,monospace;white-space:pre-wrap;overflow-wrap:anywhere}.raw{white-space:normal;text-align:left}
  #|footer{border-top:1px solid var(--line);padding-top:12px;margin-top:20px;font-size:12px;color:var(--muted)}.diagnostic{padding:8px 12px;background:#f6f8f8;overflow-wrap:anywhere}.diagnostic p{margin-top:4px}
  #|@media(max-width:780px){body{background:white}main{margin:0;padding:18px 14px;box-shadow:none}.charts{grid-template-columns:1fr}.summary{grid-template-columns:1fr 1fr}.summary>div{padding:10px}.summary b{font-size:19px}h1{font-size:22px}header{display:block}.identity{text-align:left;margin-top:8px;max-width:none}tr{font-size:12px}}
  #|@page{size:A4;margin:13mm 12mm}@media print{body,main{background:white;margin:0;padding:0;box-shadow:none}body{font-size:10pt}header,h2,h3{break-after:avoid}tr,figure,.summary,.diagnostic{break-inside:avoid}h2{margin:14px 0 7px;font-size:13pt}.summary{grid-template-columns:repeat(4,1fr)}.summary b{font-size:14pt}.charts{grid-template-columns:1fr 1fr;gap:6px}.charts>figure{padding:7px 4px 0}table{table-layout:auto}th,td{font-size:8pt;padding:5px 4px;white-space:normal;overflow-wrap:anywhere}.wrap{min-width:0;max-width:33mm}.scroll{overflow:visible}.badge{font-size:8pt;padding:0 3px}details:not([open]){display:none}a{text-decoration:none;color:inherit}*{print-color-adjust:exact}}

///|
fn meaning(s : String) -> String {
  match s {
    "invalid_replicates" => "含无效测定"
    "insufficient_replicates" => "有效复测不足"
    "rsd_above_limit" => "RSD 超限"
    "undefined_rsd" => "均值为零，RSD 未定义"
    "numeric_range_error" => "统计量超出数值范围"
    "no_replicated_levels" => "无同浓度复测，无法估计纯误差"
    "only_two_levels" => "仅两个浓度水平，无法检验失拟"
    "zero_pure_error" => "纯误差为零，F 未定义"
    "diagnostic_denominator_limit" =>
      "分解分母超过预算，未报告纯误差、失拟及 F"
    "diagnostic_range_error" => "部分诊断量超出数值范围"
    "below_range" => "低于下界"
    "above_range" => "高于上界"
    "lower_endpoint" => "下端点"
    "upper_endpoint" => "上端点"
    "interior" => "区间内"
    "in_range" => "计入"
    "rounded_inverse" => "计入 · 舍入差"
    "roundoff_recovered" => "计入 · 舍入纠正"
    "exact_extrapolation" => "排除 · 外推"
    "non_finite" => "排除 · 反算溢出"
    "numeric_underflow" => "排除 · 反算下溢"
    _ => escape(s)
  }
}

///|
fn badges(flags : Array[String]) -> String {
  if flags.is_empty() {
    return "<span class=\"badge clear\">未触发分组规则</span>"
  }
  flags
  .map(s => "<span class=\"badge\" title=\"\{escape(s)}\">\{meaning(s)}</span>")
  .join("")
}

///|
fn group_table(a : @qc.Audit, out : StringBuilder) -> Unit {
  let first : Map[String, Int32] = Map([])
  for i, p in a.report.samples {
    if !first.contains(p.sample_id) {
      first[p.sample_id] = i
    }
  }
  out.write_string(
    (
      #|<h2><i>02</i> 平行样质控</h2>
      #|<div class="scroll"><table id="groups"><thead><tr><th>样品 ID</th><th>有效 / 总数</th><th>均值</th><th>样本 SD</th><th>RSD (%)</th><th class="left">复核提示</th></tr></thead><tbody>
    ),
  )
  for q in a.report.quality {
    let state = if q.flags.is_empty() { "" } else { "alert" }
    let id = escape(q.sample_id)
    let index = first[q.sample_id]
    out.write_string(
      (
        $|<tr class="\{state}"><td class="wrap"><a href="#r\{index}">\{id}</a></td><td>\{q.n_valid} / \{q.n_total}</td>
        $|<td>\{value(q.mean)}</td><td>\{value(q.sd)}</td><td>\{value(q.rsd_percent)}</td><td class="wrap">\{badges(q.flags)}</td></tr>
      ),
    )
  }
  out.write_string(
    "</tbody></table></div><p class=\"help\">均值与 SD 采用浓度单位。RSD = 100 × 样本 SD / |均值|。未定义的量以 — 表示。点击样品 ID 跳转到首次测定。</p>",
  )
}

///|
fn measurements(a : @qc.Audit, out : StringBuilder) -> Unit {
  out.write_string(
    (
      #|<h2><i>03</i> 未知样逐次反算</h2>
      #|<div class="scroll"><table id="measurements"><thead><tr><th>原行</th><th class="left">样品 ID</th><th>响应</th><th>直接反算</th><th>精确式估计</th><th>统计采用</th><th>浓度位置</th><th class="left">处理</th></tr></thead><tbody>
    ),
  )
  for i, s in a.report.samples {
    let dec = a.trace.decisions[i]
    let state = if s.valid { "" } else { "alert" }
    let role = if s.valid { "badge clear" } else { "badge" }
    let raw = match s.concentration {
      Some(x) => x.to_string()
      None => "—"
    }
    out.write_string(
      (
        $|<tr id="r\{i}" class="\{state}"><td>\{s.row}</td><td class="wrap">\{escape(s.sample_id)}</td><td>\{number(s.response)}</td>
        $|<td>\{raw}</td><td>\{value(dec.estimate)}</td><td>\{value(dec.used)}</td><td>\{meaning(dec.position)}</td><td class="left"><span class="\{role}" title="\{dec.reason}">\{meaning(dec.reason)}</span></td></tr>
      ),
    )
  }
  out.write_string(
    "</tbody></table></div><p class=\"help\">直接反算保留浮点计算结果。工作区按十进制精确式判断，汇总采用未舍入的有效估计。外推值仅供追溯。舍入纠正不扩大标曲范围。</p>",
  )
}

///|
fn standards(a : @qc.Audit, out : StringBuilder, section : String) -> Unit {
  let extra = if a.trace.weighting is Some(_) {
    "<th>输入权重</th>"
  } else {
    ""
  }
  out.write_string(
    (
      $|<h2><i>\{section}</i> 标准点与残差</h2>
      $|<div class="scroll"><table id="standards"><thead><tr><th>原行</th><th class="left">标准 ID</th><th>浓度</th><th>实测响应</th><th>拟合响应</th><th>残差</th>\{extra}</tr></thead><tbody>
    ),
  )
  for i, s in a.report.standards {
    let weight = match a.trace.weighting {
      Some(w) => "<td>\{escape(w.weights[i])}</td>"
      None => ""
    }
    out.write_string(
      (
        $|<tr><td>\{s.row}</td><td class="wrap">\{escape(s.id)}</td><td>\{number(s.concentration)}</td><td>\{number(s.observed)}</td><td>\{number(s.predicted)}</td><td>\{number(s.residual)}</td>\{weight}</tr>
      ),
    )
  }
  out.write_string("</tbody></table></div>")
  if a.trace.records.any(r => r.raw_record is Some(_)) {
    out.write_string(
      "<details><summary>原始 CSV 数据行 · 按输入顺序展开</summary><div class=\"scroll\"><table><thead><tr><th>物理行</th><th class=\"left\">原始记录</th></tr></thead><tbody>",
    )
    for p in a.trace.records {
      if p.raw_record is None {
        continue
      }
      let start = p.observation.row
      let range = if start == p.end_row {
        start.to_string()
      } else {
        "\{start}–\{p.end_row}"
      }
      let source = if a.trace.basis == "csv_decimal" {
        ""
      } else {
        p.observation.kind + " "
      }
      out.write_string(
        "<tr><td>\{source}\{range}</td><td class=\"raw\"><code>\{escape(p.raw_record.unwrap_or(""))}</code></td></tr>",
      )
    }
    out.write_string("</tbody></table></div></details>")
  }
}

///|
/// A self-contained HTML report, with no script, network or image dependencies.
pub fn html(a : @qc.Audit) -> String {
  let out = StringBuilder()
  let r = a.report
  let f = r.fit
  let t = a.trace
  let d = t.diagnostics
  let mut valid = 0
  let mut flagged = 0
  for q in r.quality {
    valid += q.n_valid
    if !q.flags.is_empty() {
      flagged += 1
    }
  }
  let sign = if f.intercept < 0.0 { "−" } else { "+" }
  let review = if flagged > 0 { "review" } else { "ok" }
  let weighted = t.weighting is Some(_)
  let model = if weighted {
    "WLS 显式加权最小二乘"
  } else {
    "OLS 非加权最小二乘"
  }
  let context = if r.samples.is_empty() {
    "校准报告"
  } else {
    "实验批次质控报告"
  }
  let id = escape(t.curve_id)
  let xunit = unit(t.x_unit)
  let yunit = unit(t.y_unit)
  out.write_string(
    (
      $|<!doctype html><html lang="zh-CN"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
      $|<meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'unsafe-inline'; base-uri 'none'; form-action 'none'">
      $|<title>\{id} · \{context} · LabBatch-QC</title><style>\{STYLE}</style></head><body><main>
      $|<header><div><p class="brand">LABBATCH-QC / 0.3.0</p><h1>\{context}</h1></div><div class="identity"><strong>曲线　\{id}</strong>
      $|<p class="meta">浓度　\{xunit}　 /　 响应　\{yunit}</p>
      $|<p class="meta">RSD 上限 \{r.rsd_limit_percent}%　 /　 最少 \{r.min_replicates} 次有效测定</p></div></header>
    ),
  )
  if t.note != "" {
    out.write_string("<p class=\"source\">\{escape(t.note)}</p>")
  }
  out.write_string(
    (
      $|<section class="summary"><div><small>标准点 / 浓度水平</small><b>\{f.n} / \{d.levels}</b></div>
      $|<div><small>有效测定 / 未知样测定</small><b>\{valid} / \{r.samples.length()}</b></div>
      $|<div><small>排除的测定</small><b>\{r.samples.length()-valid}</b></div>
      $|<div><small>需复核 / 样品组</small><b class="\{review}">\{flagged} / \{r.quality.length()}</b></div></section>
      $|<h2><i>01</i> 校准与工作区 <small>\{model}</small></h2>
      $|<div class="formula"><strong>y = \{number(f.slope)} x \{sign} \{number(f.intercept.abs())}</strong><span>R²　\{number(f.r2)}</span><span>浓度区间　[\{f.min_x}, \{f.max_x}]</span><span>残差 SD　\{value(d.residual_sd)}</span></div>
      $|<div class="charts"><figure><h3>响应与拟合直线<small>横轴 浓度 · 纵轴 响应</small></h3>\{chart(r,false)}</figure>
      $|<figure><h3>标准点残差<small>实测响应 − 拟合响应</small></h3>\{chart(r,true)}</figure></div>
      $|<div class="diagnostic"><div class="tags"><span>残差平方和 <b>\{value(d.sse)}</b></span><span>纯误差平方和 <b>\{value(d.pure_error_ss)}</b></span><span>失拟平方和 <b>\{value(d.lack_of_fit_ss)}</b></span><span>失拟 F (\{d.df_lack_of_fit}, \{d.df_pure_error}) <b>\{value(d.lack_of_fit_f)}</b></span></div>
    ),
  )
  if !d.flags.is_empty() {
    out.write_string("<p>\{badges(d.flags)}</p>")
  }
  let assumptions = if weighted {
    "权重仅用于标准点，原值见下表。R² 按权重计算，平方和及残差 SD 使用平均值归一为 1 的权重。失拟 F 的推断要求固定的相对逆方差权重与独立正态误差。"
  } else {
    "失拟 F 的推断要求同条件独立复测及正态等方差误差。"
  }
  out.write_string(
    "<p class=\"help\">同浓度的点可能重叠，请按原行核对。\{assumptions}请结合残差和实验设计判断线性，不凭 R² 自动确认范围。</p></div>",
  )
  if r.samples.is_empty() {
    out.write_string(
      "<p class=\"source\">本批仅包含标准点，未提供未知样。</p>",
    )
    standards(a, out, "02")
  } else {
    group_table(a, out)
    measurements(a, out)
    standards(a, out, "04")
  }
  out.write_string(
    (
      $|<footer>LabBatch-QC 0.3.0　·　带截距的\{model}　·　\{t.basis}<br>图与汇总数字紧凑显示，悬停可查看原精度。执行复核请以 CSV 和 JSON 为准。阈值由使用者设置。本工具不提供医疗诊断或合规认证。</footer></main></body></html>
    ),
  )
  out.to_string()
}
