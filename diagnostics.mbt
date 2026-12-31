///|
/// Descriptive lack-of-fit partition using mean-one weights. F is absent when
/// there are no repeated levels, only two levels, or zero pure error.
#derive(Debug, ToJson)
pub struct Diagnostics {
  levels : Int32
  df_pure_error : Int32
  df_lack_of_fit : Int32
  sse : Double?
  residual_sd : Double?
  pure_error_ss : Double?
  lack_of_fit_ss : Double?
  lack_of_fit_f : Double?
  flags : Array[String]
}

///|
fn representable(v : Double, exact : BigInt) -> Double? {
  if v.is_finite() && (v != 0.0 || exact.is_zero()) {
    Some(v)
  } else {
    None
  }
}

///|
fn ratio_value(a : BigInt, b : BigInt) -> Double? {
  representable(quotient(a, b), a)
}

///|
fn common_factor(a : BigInt, b : BigInt) -> BigInt {
  for u = a, v = b {
    if v.is_zero() {
      break u
    }
    continue v, u % v
  }
}

///|
priv struct Level {
  mut mass : BigInt
  mut sum : BigInt
  mut sum_sq : BigInt
}

///|
fn Level::new() -> Level {
  { mass: int_of(0), sum: int_of(0), sum_sq: int_of(0), }
}

///|
/// Work in units of 1 / response_den. Within a level, subtracting the fitted
/// response is a constant shift, so the within-level variance is unchanged.
/// Use a common denominator across unequal total weights. Cap its growth:
/// a large collection of mutually prime masses must not force an unbounded
/// exact denominator. The fit, SSE and residual SD remain available.
fn Line::diagnostics(line : Line, inputs : Array[Input]) -> Diagnostics {
  let groups : Map[BigInt, Level] = Map([])
  let mut total = int_of(0)
  for p in inputs {
    if p.observation.kind != "standard" {
      continue
    }
    let x = p.x.scaled(line.x_places)
    let z = p.y.scaled(line.y_places) * line.nd - (x * line.nc + line.k)
    let w = p.mass(line.weight_places)
    let wz = w * z
    let term = wz * z
    total = total + term
    let g = groups.get_or_init(x, Level::new)
    g.mass = g.mass + w
    g.sum = g.sum + wz
    g.sum_sq = g.sum_sq + term
  }
  let mut pure = int_of(0)
  let mut scale = int_of(1)
  let mut partitioned = true
  for group in groups.values() {
    let within = group.mass * group.sum_sq - group.sum * group.sum
    if !within.is_zero() {
      let reduce = common_factor(group.mass, within)
      let m = group.mass / reduce
      let gcd = common_factor(m, scale)
      let next = scale * (m / gcd)
      if next.bit_length() > 16384 {
        partitioned = false
        break
      }
      pure = pure * (m / gcd) + within / reduce * (scale / gcd)
      scale = next
    }
  }
  let levels = groups.length()
  let df_pure_error = line.fit.n - levels
  let df_lack_of_fit = levels - 2
  let lack = total * scale - pure
  let n = int_of(line.fit.n)
  let ss_den = line.response_den * line.response_den * line.mass
  let sse = ratio_value(total * n, ss_den)
  let residual_sd = representable(
    root_quotient(total * n, ss_den * int_of(line.fit.n - 2)),
    total,
  )
  let pure_error_ss = if partitioned {
    ratio_value(pure * n, scale * ss_den)
  } else {
    None
  }
  let lack_of_fit_ss = if partitioned {
    ratio_value(lack * n, scale * ss_den)
  } else {
    None
  }
  let flags = []
  if df_pure_error == 0 {
    flags.push("no_replicated_levels")
  }
  if df_lack_of_fit == 0 {
    flags.push("only_two_levels")
  }
  if !partitioned {
    flags.push("diagnostic_denominator_limit")
  } else if df_pure_error > 0 && pure.is_zero() {
    flags.push("zero_pure_error")
  }
  let available = partitioned &&
    df_lack_of_fit > 0 &&
    df_pure_error > 0 &&
    !pure.is_zero()
  let lack_of_fit_f = if available {
    ratio_value(lack * int_of(df_pure_error), pure * int_of(df_lack_of_fit))
  } else {
    None
  }
  if sse is None ||
    residual_sd is None ||
    (partitioned && (pure_error_ss is None || lack_of_fit_ss is None)) ||
    (available && lack_of_fit_f is None) {
    flags.push("diagnostic_range_error")
  }
  {
    levels,
    df_pure_error,
    df_lack_of_fit,
    sse,
    residual_sd,
    pure_error_ss,
    lack_of_fit_ss,
    lack_of_fit_f,
    flags,
  }
}
