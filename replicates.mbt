///|
/// All inverse estimates in one batch have the same positive denominator.
/// Sufficient statistics are integers, so grouping order cannot change flags.
priv struct Repeats {
  mut total : Int32
  mut valid : Int32
  mut sum : BigInt
  mut sum_sq : BigInt
}

///|
fn Repeats::new() -> Repeats {
  { total: 0, valid: 0, sum: int_of(0), sum_sq: int_of(0), }
}

///|
fn Repeats::add(group : Repeats, numerator : BigInt, valid : Bool) -> Unit {
  group.total += 1
  if valid {
    group.valid += 1
    group.sum = group.sum + numerator
    group.sum_sq = group.sum_sq + numerator * numerator
  }
}

///|
fn Repeats::summarize(
  group : Repeats,
  id : String,
  den : BigInt,
  limit : Decimal,
  minimum : Int32,
) -> SampleQC {
  let n = group.valid
  let flags = []
  if n < group.total {
    flags.push("invalid_replicates")
  }
  if n < minimum {
    flags.push("insufficient_replicates")
  }
  let size = int_of(n)
  let mut mean = None
  let mut sd = None
  let mut rsd_percent = None
  let mut invalid = false
  if n > 0 {
    let m = quotient(group.sum, size * den)
    if m.is_finite() && (m != 0.0 || group.sum.is_zero()) {
      mean = Some(m)
    } else {
      invalid = true
    }
  }
  if n >= 2 {
    let v = size * group.sum_sq - group.sum * group.sum
    let df = int_of(n - 1)
    let s = root_quotient(v, size * df * den * den)
    if s.is_finite() && (s != 0.0 || v.is_zero()) {
      sd = Some(s)
    } else {
      invalid = true
    }
    if group.sum.is_zero() {
      flags.push("undefined_rsd")
    } else {
      let top = int_of(10000) * size * v
      let bottom = df * group.sum * group.sum
      let r = root_quotient(top, bottom)
      if r.is_finite() && (r != 0.0 || top.is_zero()) {
        rsd_percent = Some(r)
      } else {
        invalid = true
      }
      // Strict ">" in the exact squared domain. A rounded display value need
      // not be a reliable way of deciding which side of the threshold we are on.
      if top * pow10(2 * limit.places) >
        bottom * limit.coefficient * limit.coefficient {
        flags.push("rsd_above_limit")
      }
    }
  }
  if invalid {
    flags.push("numeric_range_error")
  }
  {
    sample_id: id,
    n_total: group.total,
    n_valid: n,
    mean,
    sd,
    rsd_percent,
    flags,
  }
}
