///|
fn escape(s : String) -> String {
  s
  .replace_all(old="&", new="&amp;")
  .replace_all(old="<", new="&lt;")
  .replace_all(old=">", new="&gt;")
  .replace_all(old="\"", new="&quot;")
  .replace_all(old="'", new="&#39;")
}

///|
/// Compact labels only. The audit and editable export always use full values.
/// Work with decimal digits so neither very small nor very large labels
/// overflow when constructing a display scale.
fn compact(x : Double) -> String {
  if x == 0.0 {
    return "0"
  }
  let sign = if x < 0.0 { "−" } else { "" }
  let text = x.abs().to_string()
  let (mantissa, exponent) = match text.split_once("e") {
    None => (text, 0)
    Some((m, e)) => {
      let power = @string.parse_int(e) catch { _ => return x.to_string() }
      (m.to_owned(), power)
    }
  }
  let (integer, fraction) = match mantissa.split_once(".") {
    Some((i, f)) => (i.to_owned(), f.to_owned())
    None => (mantissa, "")
  }
  let digits = integer + fraction
  let all = digits.trim_start(chars="0").to_owned()
  if all == "" {
    return "0"
  }
  let mut power = exponent +
    integer.length() -
    1 -
    (digits.length() - all.length())
  let mut keep = all
  if all.length() > 6 {
    let first = @string.parse_int(all[:6], radix=10) catch {
      _ => return x.to_string()
    }
    let rounded = first + (if all[6] >= 53 { 1 } else { 0 })
    if rounded == 1000000 {
      power += 1
      keep = "1"
    } else {
      keep = rounded.to_string()
    }
  }
  keep = keep.trim_end(chars="0").to_owned()
  let n = keep.length()
  if power < -3 || power >= 6 {
    let tail = if n > 1 { "." + keep[1:].to_owned() } else { "" }
    sign + keep[:1].to_owned() + tail + "e" + power.to_string()
  } else if power < 0 {
    sign + "0." + String::make(-power - 1, '0') + keep
  } else if power + 1 >= n {
    sign + keep + String::make(power + 1 - n, '0')
  } else {
    sign + keep[:power + 1].to_owned() + "." + keep[power + 1:].to_owned()
  }
}

///|
fn number(x : Double) -> String {
  let s = compact(x)
  let label = if x > 0.0 && x < 1.0 && s == "1" { x.to_string() } else { s }
  "<span title=\"\{x}\">\{label}</span>"
}

///|
fn value(v : Double?) -> String {
  match v {
    None => "<span class=\"na\">—</span>"
    Some(x) => number(x)
  }
}

///|
fn unit(s : String) -> String {
  if s == "" {
    "未指定"
  } else {
    escape(s)
  }
}
