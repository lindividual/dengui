///|
#derive(Eq, Debug, ToJson)
pub struct UiMotionFrame {
  progress : Double
  opacity : Double
  offset_y : Double
  scale : Double
}

///|
fn UiCurve::progress(self : UiCurve, time : Double) -> Double {
  if time <= 0.0 || time >= 1.0 || self == Linear {
    return time
  }
  let x1 = if self == EaseOut { 0.0 } else { 0.42 }
  let mut lo = 0.0
  let mut hi = 1.0
  for _ in 0..<32 {
    let t = (lo + hi) / 2.0
    let u = 1.0 - t
    let x = 3.0 * u * t * (u * x1 + t * 0.58) + t * t * t
    if x < time {
      lo = t
    } else {
      hi = t
    }
  }
  let t = (lo + hi) / 2.0
  t * t * (3.0 - 2.0 * t)
}

///|
pub fn UiMotion::should_reveal(
  self : UiMotion,
  since_previous_ms? : Double,
) -> Bool {
  guard self.ms > 0 && (self.fade || self.rise != 0 || self.scale != 100) else {
    return false
  }
  match since_previous_ms {
    None => true
    Some(interval) => interval >= self.ms.to_double()
  }
}

///|
pub fn UiMotion::sample(
  self : UiMotion,
  elapsed_ms : Double,
  since_previous_ms? : Double,
) -> UiMotionFrame {
  let duration = self.ms.to_double()
  let p = if !self.should_reveal(since_previous_ms?) ||
    elapsed_ms.is_nan() ||
    elapsed_ms >= duration {
    1.0
  } else {
    self.curve.progress(elapsed_ms.max(0.0) / duration)
  }
  {
    progress: p,
    opacity: if self.fade {
      p
    } else {
      1.0
    },
    offset_y: self.rise.to_double() * (1.0 - p),
    scale: 1.0 + (self.scale.to_double() / 100.0 - 1.0) * (1.0 - p),
  }
}
