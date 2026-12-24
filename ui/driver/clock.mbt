///|
fn[Model, Event] Driver::clock_state(
  self : Driver[Model, Event],
  error? : String,
  fired? : Int32,
) -> Json {
  let state = match error {
    Some(message) => self.error(message)
    None => self.session.command({ "cmd": "state" })
  }
  if state is Object(fields) {
    fields["now_ms"] = Json(self.clock.now_ms().to_double())
    fields["next_ms"] = match self.clock.next_ms() {
      Some(ms) => Json(ms.to_double())
      None => Json::null()
    }
    fields["scheduled"] = Json(self.clock.scheduled())
    if fired is Some(count) {
      fields["fired"] = Json(count)
    }
  }
  state
}

///|
fn[Model, Event] Driver::advance(
  self : Driver[Model, Event],
  input : Json,
) -> Json {
  guard input is Object(fields) &&
    fields.get("ms") is Some(delta) &&
    integer(delta, 0, 2147483647) is Some(ms) &&
    integer(fields.get("max_steps").unwrap_or(1000), 1, 10000) is Some(limit) else {
    return self.clock_state(
      error="expected nonnegative integer ms and max_steps in 1..10000",
    )
  }
  if fields.get("from_ms") is Some(from) &&
    from != Json(self.clock.now_ms().to_double()) {
    return self.clock_state(error="stale or invalid from_ms")
  }
  let mut fired = 0
  let result = self.clock.advance(self.core, ms, max_steps=limit, on_step=step => {
    fired += 1
    self.storage.record(step)
    self.render_step(step)
  })
  match result {
    Ok(_) => self.clock_state(fired~)
    Err(message) => self.clock_state(error=message, fired~)
  }
}
