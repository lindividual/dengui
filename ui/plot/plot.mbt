///|
/// Shared coordinates for irregularly spaced observations. Column zero is
/// the measurement time. All subsequent series use the same vertical scale.
#derive(ToJson)
pub struct Series {
  points : Array[Array[Double]]
  breaks : Array[Int32]
  baseline : Double
}

///|
/// Break before a row whose timestamp gap exceeds the allowed interval.
/// Only actual observations can be selected, including after a gap.
pub fn series(
  rows : Array[Array[Double]],
  left~ : Double,
  right~ : Double,
  top~ : Double,
  bottom~ : Double,
  gap~ : Double,
  flat? : Double,
  reference? : Double,
) -> Series? {
  guard !rows.is_empty() &&
    rows[0].length() >= 2 &&
    left < right &&
    top < bottom &&
    gap > 0.0 &&
    [left, right, top, bottom, gap].all(n => n.is_finite()) else {
    return None
  }
  let width = rows[0].length()
  let mut low = rows[0][1]
  let mut high = low
  let breaks = []
  for i, row in rows {
    guard row.length() == width && row.all(n => n.is_finite()) else {
      return None
    }
    if i > 0 {
      let delta = row[0] - rows[i - 1][0]
      guard delta > 0.0 else { return None }
      if delta > gap {
        breaks.push(i)
      }
    }
    for j in 1..<width {
      low = low.min(row[j])
      high = high.max(row[j])
    }
  }
  let origin = rows[0][0]
  let span = rows[rows.length() - 1][0] - origin
  let middle = flat.unwrap_or((top + bottom) / 2.0)
  let y = fn(value : Double) {
    if high == low {
      middle
    } else {
      bottom - (value - low) / (high - low) * (bottom - top)
    }
  }
  let baseline = y(reference.unwrap_or(rows[0][1]))
  guard baseline.is_finite() &&
    span.is_finite() &&
    (high - low).is_finite() &&
    (right - left).is_finite() &&
    (bottom - top).is_finite() else {
    return None
  }
  let points = rows.map(row => {
    Array::makei(width, j => {
      if j != 0 {
        y(row[j])
      } else if span == 0.0 {
        left + (right - left) / 2.0
      } else {
        left + (row[0] - origin) / span * (right - left)
      }
    })
  })
  Some({ points, breaks, baseline, })
}

///|
/// Nearest data point, preferring the earlier observation at a tie.
pub fn nearest(xs : Array[Double], x : Double) -> Int32? {
  guard !xs.is_empty() && x.is_finite() else { return None }
  let mut best = 0
  for i, at in xs {
    guard at.is_finite() else { return None }
    if (at - x).abs() < (xs[best] - x).abs() {
      best = i
    }
  }
  Some(best)
}
