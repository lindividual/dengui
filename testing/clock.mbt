///|
priv enum Alarm {
  Once
  Interval(period~ : Int64, tick~ : Int64)
}

///|
struct VirtualClock {
  mut now : Int64
  intervals : Bool
  queue : @sorted_map.SortedMap[(Int64, Int32), Alarm]
  deadlines : Map[Int32, Int64]
  mut advancing : Bool
}

///|
pub fn VirtualClock::new(intervals~ : Bool = true) -> VirtualClock {
  {
    now: 0L,
    intervals,
    queue: @sorted_map.from_array([]),
    deadlines: {},
    advancing: false,
  }
}

///|
pub fn VirtualClock::now_ms(self : VirtualClock) -> Int64 {
  self.now
}

///|
pub fn VirtualClock::next_ms(self : VirtualClock) -> Int64? {
  self.queue.first().map(entry => entry.0.0)
}

///|
pub fn VirtualClock::scheduled(self : VirtualClock) -> Int32 {
  self.deadlines.length()
}

///|
fn delay_ms(payload : Json, fallback : Int32) -> Int64 {
  guard payload is { "ms": Number(ms, ..), .. } && ms.is_finite() else {
    return fallback.to_int64()
  }
  ms.clamp(min=0.0, max=2147483647.0).to_int().to_int64()
}

///|
fn VirtualClock::remove(self : VirtualClock, id : Int32) -> Unit {
  if self.deadlines.get(id) is Some(due) {
    self.queue.remove((due, id))
    self.deadlines.remove(id)
  }
}

///|
fn VirtualClock::schedule(
  self : VirtualClock,
  id : Int32,
  due : Int64,
  alarm : Alarm,
) -> Unit {
  if self.deadlines.contains(id) {
    return
  }
  self.deadlines[id] = due
  self.queue[(due, id)] = alarm
}

///|
pub fn VirtualClock::record(
  self : VirtualClock,
  step : @core.StepResult,
  resolved? : Int32,
) -> Unit {
  if resolved is Some(id) &&
    self.deadlines.get(id) is Some(due) &&
    self.queue.get((due, id)) is Some(Once) {
    self.remove(id)
  }
  for id in step.cancelled_effects {
    self.remove(id)
  }
  for effect in step.effects {
    if effect.kind == "timer.after" && effect.expects_result {
      self.schedule(effect.id, self.now + delay_ms(effect.payload, 0), Once)
    }
  }
  if self.intervals {
    for op in step.sub_ops {
      match op {
        Start(id~, kind="interval", payload~, ..) => {
          let period = delay_ms(payload, 1000).max(10L)
          self.schedule(id, self.now + period, Interval(period~, tick=0L))
        }
        Stop(id~, ..) => self.remove(id)
        _ => ()
      }
    }
  }
}

///|
pub fn[Model, Event] VirtualClock::advance(
  self : VirtualClock,
  core : @core.Core[Model, Event],
  ms : Int32,
  max_steps~ : Int32 = 10000,
  on_step~ : (@core.StepResult) -> Result[Unit, String] = _ => Ok(()),
) -> Result[Int32, String] {
  guard !self.advancing else { return Err("clock advance is already active") }
  guard ms >= 0 && max_steps > 0 else {
    return Err("expected nonnegative ms and positive max_steps")
  }
  self.advancing = true
  defer {
    self.advancing = false
  }
  let target = self.now + ms.to_int64()
  let mut delivered = 0
  while self.queue.first() is Some(((due, id), alarm)) && due <= target {
    if delivered == max_steps {
      return Err("clock reached max_steps after \{delivered} callbacks")
    }
    self.now = due
    self.remove(id)
    let (kind, result) : (String, Json) = match alarm {
      Once => ("timer.after", { "ok": true })
      Interval(period~, tick~) => {
        self.schedule(id, due + period, Interval(period~, tick=tick + 1L))
        ("interval", { "tick": Json((tick + 1L).to_double()) })
      }
    }
    let step = match core.resolve_checked(id, kind~, result) {
      Ok(step) => step
      Err(message) => {
        self.remove(id)
        return Err(message)
      }
    }
    delivered += 1
    self.record(step)
    if on_step(step) is Err(message) {
      return Err(message)
    }
  }
  self.now = target
  Ok(delivered)
}
