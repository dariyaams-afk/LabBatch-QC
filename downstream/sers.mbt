///|
/// One experimental unit. Five positions are spatial observations.
#derive(ToJson)
priv struct Substrate {
  areas : Array[Double]
  response : Double
}

///|
fn anchor(
  x : Array[Double],
  y : Array[Double],
  lo : Double,
  hi : Double,
) -> (Double, Double) raise {
  let xs = []
  let ys = []
  for i, shift in x {
    if shift >= lo && shift <= hi {
      xs.push(shift)
      ys.push(y[i])
    }
  }
  guard xs.length() >= 2 else { fail("incomplete baseline window") }
  (@prep.mean(xs), @prep.mean(ys))
}

///|
/// Protocol for the published AITC water spectra only. The input is a
/// numeric slice with increasing shifts, no header or quoted columns.
/// It is assembled by verification/downstream.py from the pinned XLSX cells.
fn substrate(text : String) -> Substrate raise {
  let x = []
  let intensities : Array[Array[Double]] = [[], [], [], [], []]
  let window = []
  for line in text.split("\n") {
    let values = line.split(",").collect()
    guard values.length() == 6 else {
      fail("need a shift and five intensities")
    }
    let shift = @string.parse_double(values[0])
    guard shift.is_finite() && (x.is_empty() || shift > x[x.length() - 1]) else {
      fail("expected ascending shifts")
    }
    x.push(shift)
    if shift >= 2100.0 && shift <= 2185.0 {
      window.push(shift)
    }
    for j in 0..<5 {
      intensities[j].push(@string.parse_double(values[j + 1]))
    }
  }
  guard window.length() > 2 else { fail("missing band") }
  let areas = []
  for y in intensities {
    let spectrum = @prep.spectrum(x, y)
    let (a, u) = anchor(x, y, 2060.0, 2085.0)
    let (b, v) = anchor(x, y, 2200.0, 2225.0)
    let baseline = x.map(shift => u + (v - u) * (shift - a) / (b - a))
    let corrected = spectrum.subtract_baseline(baseline)
    let band = @prep.integrate_band(
      corrected,
      window[0],
      window[window.length() - 1],
    )
    areas.push(band.area)
  }
  { areas, response: @prep.mean(areas), }
}
