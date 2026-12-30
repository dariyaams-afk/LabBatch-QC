///|
/// Avoid overflow on axes crossing zero near the largest finite values.
fn ratio(x : Double, low : Double, high : Double) -> Double {
  if low == high {
    return 0.5
  }
  let range = high - low
  if range.is_finite() {
    (x - low) / range
  } else {
    (x * 0.5 - low * 0.5) / (high * 0.5 - low * 0.5)
  }
}

///|
fn midpoint(low : Double, high : Double) -> Double {
  if (high - low).is_finite() {
    low + (high - low) * 0.5
  } else {
    low * 0.5 + high * 0.5
  }
}

///|
fn pixel(x : Double) -> String {
  ((x * 100.0).to_int().to_double() / 100.0).to_string()
}

///|
fn axis_labels(lo : Double, hi : Double) -> (String, String, String) {
  if lo == hi {
    return ("", compact(lo), "")
  }
  let a = compact(lo)
  let b = compact(hi)
  if a == b {
    return (lo.to_string(), "", hi.to_string())
  }
  let m = compact(midpoint(lo, hi))
  (a, if m == a || m == b { "" } else { m }, b)
}

///|
fn chart(r : @qc.Report, residual : Bool) -> String {
  let out = StringBuilder()
  let f = r.fit
  let mut lo = r.standards[0].observed
  let mut hi = lo
  let mut left = r.standards[0]
  let mut right = left
  let mut error = 0.0
  for p in r.standards {
    if p.concentration < left.concentration {
      left = p
    }
    if p.concentration > right.concentration {
      right = p
    }
    for y in [p.observed, p.predicted] {
      if y < lo {
        lo = y
      }
      if y > hi {
        hi = y
      }
    }
    if p.residual.abs() > error {
      error = p.residual.abs()
    }
  }
  if residual {
    lo = -error
    hi = error
  }
  let label = if residual { "标准点残差" } else { "校准曲线" }
  let color = if residual { "#af4a28" } else { "#00716c" }
  let py = y => pixel(186.0 - 157.0 * ratio(y, lo, hi))
  let (x0, x1, x2) = axis_labels(f.min_x, f.max_x)
  let (y0, y1, y2) = axis_labels(lo, hi)
  let width = y0.length().max(y1.length()).max(y2.length())
  let start = (width * 8 + 17).max(48).min(211)
  let label_at = start - 9
  let px = x => {
    pixel(
      start.to_double() + (520 - start).to_double() * ratio(x, f.min_x, f.max_x),
    )
  }
  let mid = (start + 520) / 2
  let q1 = (start + mid) / 2
  let q3 = (mid + 520) / 2
  out.write_string(
    (
      $|<svg viewBox="0 0 562 238" role="img" aria-label="\{label}，横轴为浓度，共 \{f.n} 个标准点" xmlns="http://www.w3.org/2000/svg">
      $|<title>\{label} · \{f.n} 个标准点</title>
      $|<g fill="none" stroke="#dce6e4" stroke-width="1">
      $|<path d="M\{start} 29H520M\{start} 68.25H520M\{start} 107.5H520M\{start} 146.75H520M\{start} 186H520"/>
      $|<path d="M\{start} 29V186M\{q1} 29V186M\{mid} 29V186M\{q3} 29V186M520 29V186" stroke-dasharray="3 4"/>
      $|</g><g fill="#4c6069" font-size="12" font-family="Consolas,monospace">
      $|<text x="\{start}" y="211">\{x0}</text><text x="\{mid}" y="211" text-anchor="middle">\{x1}</text><text x="520" y="211" text-anchor="end">\{x2}</text>
      $|<text x="\{label_at}" y="33" text-anchor="end">\{y2}</text><text x="\{label_at}" y="111.5" text-anchor="end">\{y1}</text><text x="\{label_at}" y="190" text-anchor="end">\{y0}</text></g>
    ),
  )
  if residual {
    out.write_string(
      "<path d=\"M\{start} 107.5H520\" stroke=\"#74858d\" stroke-dasharray=\"5 4\"/>",
    )
  } else {
    out.write_string(
      "<path class=\"fit\" d=\"M\{start} \{py(left.predicted)}L520 \{py(right.predicted)}\" stroke=\"#006d68\" stroke-width=\"2.6\" fill=\"none\"/>",
    )
  }
  for p in r.standards {
    let y = if residual { p.residual } else { p.observed }
    let cy = py(y)
    let cx = px(p.concentration)
    if residual {
      out.write_string(
        "<path d=\"M\{cx} 107.5V\{cy}\" stroke=\"#d59674\" stroke-width=\"2\"/>",
      )
    }
    out.write_string(
      (
        $|<circle data-row="\{p.row}" cx="\{cx}" cy="\{cy}" r="4.7" fill="\{color}" stroke="white" stroke-width="1.4"><title>行 \{p.row} · \{escape(p.id)} · x=\{p.concentration}, y=\{y}</title></circle>
      ),
    )
  }
  out.write_string("</svg>")
  out.to_string()
}
