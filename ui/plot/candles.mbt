///|
/// Open, high, low, close and volume for one ordered observation.
pub(all) struct Bar {
  open : Double
  high : Double
  low : Double
  close : Double
  volume : Double
}

///|
#derive(ToJson)
pub struct Candle {
  center : Double
  high : Double
  low : Double
  close : Double
  body : Double
  height : Double
  falling : Bool
  volume : Double
}

///|
#derive(ToJson)
pub struct Candles {
  width : Double
  bars : Array[Candle]
  overlay : Array[(Int32, Double)]
}

///|
/// Equally spaced OHLC bars and an optional line on the same price scale.
/// The overlay preserves indices so a host can break at missing values.
/// Volume is returned as height measured from a separate baseline.
pub fn candles(
  bars : Array[Bar],
  left~ : Double,
  right~ : Double,
  top~ : Double,
  bottom~ : Double,
  volume_height~ : Double = 0.0,
  body_fraction~ : Double = 0.66,
  overlay~ : Array[Double?] = [],
) -> Candles? {
  guard !bars.is_empty() &&
    (overlay.is_empty() || overlay.length() == bars.length()) &&
    volume_height.is_finite() &&
    volume_height >= 0 &&
    body_fraction > 0 &&
    body_fraction <= 1 else {
    return None
  }
  let step = (right - left) / bars.length().to_double()
  guard step.is_finite() && step > 0 else { return None }
  let mut peak = 0.0
  let rows = []
  for i, b in bars {
    guard b.open >= b.low &&
      b.close >= b.low &&
      b.high >= b.open &&
      b.high >= b.close &&
      b.volume >= 0 &&
      b.volume.is_finite() else {
      return None
    }
    peak = peak.max(b.volume)
    let value = if overlay.is_empty() {
      b.close
    } else {
      overlay[i].unwrap_or(b.close)
    }
    rows.push([i.to_double(), b.open, b.high, b.low, b.close, value])
  }
  guard series(rows, left~, right~, top~, bottom~, gap=1.0) is Some(plan) else {
    return None
  }
  let points = []
  let line = []
  for i, row in plan.points {
    let b = bars[i]
    points.push({
      center: left + (i.to_double() + 0.5) * step,
      high: row[2],
      low: row[3],
      close: row[4],
      body: row[1].min(row[4]),
      height: (row[1] - row[4]).abs(),
      falling: b.close < b.open,
      volume: if peak == 0 {
        0.0
      } else {
        b.volume / peak * volume_height
      },
    })
    if !overlay.is_empty() && overlay[i] is Some(_) {
      line.push((i, row[5]))
    }
  }
  Some({ width: body_fraction * step, bars: points, overlay: line, })
}
