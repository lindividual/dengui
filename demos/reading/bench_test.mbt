///|
fn live_steps() -> (Int32, Int32) {
  let c = @reading.runtime()
  ignore(c.snapshot())
  let mut units = 0
  let mut peak = 0
  for _ in 0..<40 {
    let step = c.dispatch(Log).to_json_string()
    units += step.length()
    peak = peak.max(step.length())
  }
  (units, peak)
}

///|
test "bench Reader live dispatch with closed history" (b : @bench.T) {
  let (units, peak) = live_steps()
  b.bench(name="40 logs, \{units} UTF-16 units, peak \{peak}", fn() {
    b.keep(live_steps())
  })
}
