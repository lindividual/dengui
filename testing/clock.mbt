///|
priv enum Alarm {
  Once
  Interval(period~ : Int64, tick~ : Int64)
}

///|
/// Virtual host for timer effects and interval subscriptions. A clock
/// belongs to one core. Feed it the initial snapshot and every later
/// external step using `record`. The clock tracks its own deliveries.
/// It stores only deadlines and IDs, never application data.
struct VirtualClock {
  mut now : Int64
  intervals : Bool
  queue : @sorted_map.SortedMap[(Int64, Int32), Alarm]
  deadlines : Map[Int32, Int64]
  mut advancing : Bool
}

///|
/// Start at time zero. With `intervals=false`, stream events are manual.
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
/// Elapsed virtual milliseconds, independent of the environment's wall time.
pub fn VirtualClock::now_ms(self : VirtualClock) -> Int64 {
  self.now
}

///|
/// Absolute deadline of the next callback, including any due now.
pub fn VirtualClock::next_ms(self : VirtualClock) -> Int64? {
  self.queue.first().map(entry => entry.0.0)
}

///|
/// Number of active timers and scheduled intervals. A recurring interval
/// occupies one slot regardless of the number of ticks already delivered.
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
  // Do not postpone a timer when a custom test host observes the same
  // request twice. An interval is removed before re-arming.
  if self.deadlines.contains(id) {
    return
  }
  self.deadlines[id] = due
  self.queue[(due, id)] = alarm
}

///|
/// Supply `resolved` for a manually delivered result. Resolving a timer
/// removes it. Delivering a subscription event leaves its cadence intact.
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
          // All three host implementations use a 10 ms minimum.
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
/// Deliver due callbacks in deadline and request ID order. A callback may
/// schedule or cancel other work before the next deadline. The optional
/// observer receives each step after the schedule has been updated.
/// If a limit or observer stops the run, earlier deliveries remain applied.
/// The clock stays at the last delivery so callers can inspect or resume.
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
        // Queue the next tick first. A Stop from this very callback can
        // then remove it or replace the subscription with a fresh ID.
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
