///|
/// A known standard was withheld together with all other standards at its
/// exact concentration. The error is the signed inverse minus the known x.
#derive(Debug, ToJson)
pub struct HeldReading {
  row : Int32
  estimate : Double?
  error : Double?
  position : String
  flag : String
}

///|
/// A reduced fit can be degenerate even when the original fit exists.
/// Keep the omitted physical rows and a reason instead of a partial result.
#derive(Debug, ToJson)
pub struct LevelFold {
  concentration : Double
  rows : Array[Int32]
  endpoint : Bool
  fit : Fit?
  readings : Array[HeldReading]
  mae : Double?
  unavailable : String?
}

///|
/// Leave one exact concentration level out. Score all inner reference rows
/// including poor predictions. Never silently drop hard folds. Endpoints
/// are shown separately and never contribute to the interior MAE.
#derive(Debug, ToJson)
pub struct LevelValidation {
  curve_id : String
  model : String
  folds : Array[LevelFold]
  interior_n : Int32
  interior_extrapolations : Int32
  interior_mae : Double?
  unavailable : String?
}

///|
priv struct Omitted {
  totals : Moments
  points : Array[Input]
}

///|
fn Omitted::new() -> Omitted {
  { totals: Moments::new(), points: [], }
}

///|
priv struct FoldScore {
  mut n : Int32
  mut outside : Int32
  mut sum : BigInt
  mut den : BigInt
  mut issue : String?
}

///|
/// The common denominator is exact. Stop expanding it on expensive
/// designs, but continue returning every fold and its predictions.
fn FoldScore::add(self : FoldScore, amount : BigInt, den : BigInt) -> Unit {
  if self.issue is Some(_) || amount.is_zero() {
    return
  }
  let reduce = common_factor(amount, den)
  let d = den / reduce
  let factor = common_factor(self.den, d)
  let step = d / factor
  let next = self.den * step
  if next.bit_length() > 16384 {
    self.issue = Some("mae_denominator_limit")
    return
  }
  self.sum = self.sum * step + amount / reduce * (self.den / factor)
  self.den = next
}

///|
/// Holding out a level removes its entire information contribution. The
/// full original grids are merely units. Unknown samples never enter a fold.
pub fn Calibration::validate_levels(self : Calibration) -> LevelValidation {
  let base = self.model
  let groups : Map[BigInt, Omitted] = Map([])
  let order = []
  let full = Moments::new()
  let mut second_lo = base.hi
  let mut second_hi = base.lo
  for p in self.standards {
    let x = p.x.scaled(base.x_places)
    let y = p.y.scaled(base.y_places)
    let w = p.mass(base.weight_places)
    if x > base.lo && x < second_lo {
      second_lo = x
    }
    if x < base.hi && x > second_hi {
      second_hi = x
    }
    let group = groups.get_or_init(x, () => {
      order.push(x)
      Omitted::new()
    })
    group.totals.add(x, y, w)
    group.points.push(p)
    full.add(x, y, w)
  }
  let score : FoldScore = {
    n: 0,
    outside: 0,
    sum: int_of(0),
    den: int_of(1),
    issue: None,
  }
  let folds = []
  for x in order {
    let group = groups[x]
    let lo = if x == base.lo { second_lo } else { base.lo }
    let hi = if x == base.hi { second_hi } else { base.hi }
    let endpoint = x == base.lo || x == base.hi
    let concentration = group.points[0].observation.concentration.unwrap()
    let rows = group.points.map(p => p.observation.row)
    if !endpoint {
      score.n += rows.length()
    }
    let reduced = full.without(group.totals)
    let fit = reduced.solve(
      base.x_places,
      base.y_places,
      base.weight_places,
      lo,
      hi,
    )
    match fit {
      Err(reason) => {
        if !endpoint {
          score.issue = Some("incomplete_interior_folds")
        }
        folds.push(LevelFold::{
          concentration,
          rows,
          endpoint,
          fit: None,
          readings: [],
          mae: None,
          unavailable: Some(reason),
        })
      }
      Ok(line) => {
        let readings = []
        let mut amount = int_of(0)
        for p in group.points {
          let (reading, decision, num) = line.classify(p, self.curve_id)
          let error = num - x * line.nc.abs()
          if !endpoint && decision.position is ("below_range" | "above_range") {
            score.outside += 1
          }
          amount = amount + error.abs()
          readings.push(HeldReading::{
            row: decision.row,
            estimate: decision.estimate,
            error: ratio_value(error, line.inverse_den),
            position: decision.position,
            flag: reading.flag,
          })
        }
        let mae = ratio_value(amount, int_of(rows.length()) * line.inverse_den)
        if !endpoint {
          score.add(amount, line.inverse_den)
        }
        folds.push(LevelFold::{
          concentration,
          rows,
          endpoint,
          fit: Some(line.fit),
          readings,
          mae,
          unavailable: if mae is None {
            Some("fold_mae_numeric_range")
          } else {
            None
          },
        })
      }
    }
  }
  if score.n == 0 {
    score.issue = Some("no_interior_levels")
  }
  let interior_mae = if score.issue is None {
    let value = ratio_value(score.sum, score.den * int_of(score.n))
    if value is None {
      score.issue = Some("mae_numeric_range")
    }
    value
  } else {
    None
  }
  {
    curve_id: self.curve_id,
    model: if self.standards[0].weight is Some(_) {
      "wls"
    } else {
      "ols"
    },
    folds,
    interior_n: score.n,
    interior_extrapolations: score.outside,
    interior_mae,
    unavailable: score.issue,
  }
}

///|
/// Validate a full batch or standards-only CSV. Validate the file syntax
/// first. Only standard rows contribute, with no model choice or reweighting.
pub fn validate_levels_csv(
  text : String,
  weighted~ : Bool = false,
  curve_id~ : String = "C1",
) -> Result[LevelValidation, String] {
  let inputs = match csv_inputs(text, weighted~) {
    Ok(rows) => rows
    Err(e) => return Err(e)
  }
  let standards = inputs.filter(p => p.observation.kind == "standard")
  make_curve(standards, curve_id, "csv_standards_csv_samples").map(c => {
    c.validate_levels()
  })
}
