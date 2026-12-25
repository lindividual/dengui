///|
struct Driver[Model, Event] {
  mut core : @core.Core[Model, Event]
  factory : (() -> @core.Core[Model, Event])?
  strings : @i18n.StringSpec?
  key : String
  session : @ui.UiSession
  mut clock : @testing.VirtualClock
  records : @testing.MemoryStorage
  secure_records : Map[String, String]
  mock_permissions : Map[String, String]
  mut mock_biometrics : String
  mut mock_clipboard : String?
  mut storage : @testing.StorageQueue
  conflicts : Array[@testing.DbConflict]
  mut conflict_count : Int64
  mut pending : Int32
  mut subscriptions : Int32
}

///|
pub fn[Model, Event] Driver::new(
  core : @core.Core[Model, Event],
  key~ : String = "main",
  restart? : () -> @core.Core[Model, Event],
  strings? : @i18n.StringSpec,
) -> Result[Driver[Model, Event], String] {
  let driver = {
    core,
    factory: restart,
    strings,
    key,
    session: @ui.UiSession::new(),
    clock: @testing.VirtualClock::new(),
    records: @testing.MemoryStorage::new(),
    secure_records: Map([]),
    mock_permissions: Map([]),
    mock_biometrics: "authenticated",
    mock_clipboard: None,
    storage: @testing.StorageQueue::new(),
    conflicts: [],
    conflict_count: 0L,
    pending: 0,
    subscriptions: 0,
  }
  let initial = core.snapshot()
  guard initial.slices.contains(key) else {
    return Err("missing initial screen slice '" + key + "' (use a fresh core)")
  }
  driver.present(initial).map(_ => driver)
}

///|
fn[Model, Event] Driver::present(
  self : Driver[Model, Event],
  step : @core.StepResult,
  resolved? : Int32,
) -> Result[Unit, String] {
  self.clock.record(step, resolved?)
  self.storage.record(step, resolved?)
  self.render_step(step)
}

///|
fn[Model, Event] Driver::render_step(
  self : Driver[Model, Event],
  step : @core.StepResult,
) -> Result[Unit, String] {
  self.pending = step.pending_effects
  self.subscriptions = step.active_subscriptions
  for issue in @testing.db_conflicts(self.core, step) {
    self.conflict_count += 1L
    if self.conflicts.length() < 32 {
      self.conflicts.push(issue)
    }
  }
  guard step.changed_slices.contains(self.key) else { return Ok(()) }
  match step.slices.get(self.key) {
    Some(screen) =>
      match self.session.present_json(screen) {
        Ok(_) => Ok(())
        Err(msg) => {
          self.session.clear()
          Err("invalid UI slice '" + self.key + "': " + msg)
        }
      }
    None => {
      self.session.clear()
      Err("screen slice removed: " + self.key)
    }
  }
}

///|
fn[Model, Event] Driver::error(
  self : Driver[Model, Event],
  message : String,
) -> Json {
  let out = match self.session.command({ "cmd": "state" }) {
    Object(state) => state
    _ => Map([])
  }
  out["ok"] = false
  out["error"] = Json(message)
  Json::object(out)
}

///|
fn positive(value : Json) -> Double? {
  guard value is Number(n, ..) && n > 0.0 && n.is_finite() else { return None }
  Some(n)
}

///|
fn viewport(
  input : Json,
  env : @core.Environment,
) -> Result[@core.Environment, String] {
  guard input
    is {
      "width": w,
      "height"? : h,
      "safe_area"? : insets,
      "font_scale"? : s,
      "reduce_motion"? : r,
      "locale"? : language,
      "color_scheme"? : theme,
      "capabilities"? : raw_caps,
      ..
    } &&
    positive(w) is Some(width) else {
    return Err("expected positive viewport width")
  }
  let height = match h {
    None => env.viewport_height
    Some(n) =>
      match positive(n) {
        Some(v) => v
        None => return Err("expected positive viewport height")
      }
  }
  guard positive(s.unwrap_or(Json(env.font_scale))) is Some(font_scale) else {
    return Err("expected positive font_scale")
  }
  let reduce_motion = match r {
    None => env.reduce_motion
    Some(True) => true
    Some(False) => false
    _ => return Err("expected boolean reduce_motion")
  }
  let locale = match language {
    None => env.locale
    Some(String(raw)) => {
      let tag = raw.replace_all(old="_", new="-")
      guard @i18n.is_valid_locale_tag(tag) else {
        return Err("invalid locale tag")
      }
      tag
    }
    _ => return Err("expected a locale tag")
  }
  let color_scheme = match theme {
    None => env.color_scheme
    Some(String("light" | "dark" as scheme)) => scheme
    _ => return Err("expected light or dark color_scheme")
  }
  let edges = match insets {
    None =>
      [
        env.safe_area_top,
        env.safe_area_leading,
        env.safe_area_bottom,
        env.safe_area_trailing,
      ]
    Some(Object(area)) => {
      let sides = ["top", "leading", "bottom", "trailing"]
      if area.keys().any(k => !sides.contains(k)) {
        return Err("expected top, leading, bottom or trailing in safe_area")
      }
      let values = []
      for side in sides {
        guard area.get(side).unwrap_or(0) is Number(n, ..) &&
          n >= 0 &&
          n.is_finite() else {
          return Err("expected nonnegative safe_area." + side)
        }
        values.push(n)
      }
      values
    }
    _ => return Err("expected a safe_area object")
  }
  if edges[1] + edges[3] >= width ||
    (edges[0] + edges[2] > 0 && edges[0] + edges[2] >= height) {
    return Err("safe_area must leave a positive content viewport")
  }
  let capabilities = match raw_caps {
    None => env.capabilities
    Some(raw) =>
      match parse_capability_list(raw) {
        Ok(list) => list
        Err(msg) => return Err(msg)
      }
  }
  Ok(
    {
      ..env,
      viewport_width: width,
      viewport_height: height,
      safe_area_top: edges[0],
      safe_area_leading: edges[1],
      safe_area_bottom: edges[2],
      safe_area_trailing: edges[3],
      horizontal_size_class: if width - edges[1] - edges[3] < 600 {
        "compact"
      } else {
        "regular"
      },
      vertical_size_class: if height <= 0 {
        env.vertical_size_class
      } else if height - edges[0] - edges[2] < 480 {
        "compact"
      } else {
        "regular"
      },
      font_scale,
      reduce_motion,
      locale,
      color_scheme,
    }.with_capabilities(capabilities),
  )
}

///|
pub fn[Model, Event] Driver::command(
  self : Driver[Model, Event],
  input : Json,
) -> Json {
  guard input is { "expect": expected, .. } else {
    return self.localize(self.execute(input))
  }
  guard expected is Object(_) else {
    return self.localize(self.error("expect must be an object"))
  }
  let result = self.localize(self.execute(input))
  if result is { "ok": true, .. } &&
    mismatch(expected, result) is Some((path, reason)) {
    let failure = self.error("response did not match expect")
    if failure is Object(fields) {
      fields["mismatch"] = Json(path)
      fields["mismatch_reason"] = Json(reason)
      if input is { "cmd": "contrast", .. } &&
        result is { "problems": problems, .. } {
        fields["problems"] = problems
      }
      if input is { "cmd": "audit", .. } {
        self.audit_fields(fields)
      }
    }
    return self.localize(failure)
  }
  result
}

///|
fn[Model, Event] Driver::execute(
  self : Driver[Model, Event],
  input : Json,
) -> Json {
  if input is { "cmd": "requests", .. } {
    return self.requests(input)
  }
  if input is { "cmd": "summary", .. } {
    return self.summary(input)
  }
  if input is { "cmd": "help", .. } {
    return self.help()
  }
  if input is { "cmd": "audit", .. } {
    let state = self.session.command({ "cmd": "state" })
    if state is Object(fields) {
      self.audit_fields(fields)
    }
    return state
  }
  if input is { "cmd": "contrast", .. } {
    return self.contrast(input)
  }
  if input is { "cmd": "clock", .. } {
    return self.clock_state()
  }
  if input is { "cmd": "explore", .. } {
    return self.explore(input)
  }
  if input is { "cmd": String(command), .. } &&
    command
    is ("viewport"
    | "resolve"
    | "advance"
    | "flush_storage"
    | "capabilities"
    | "flush_capabilities"
    | "restart") {
    guard self.session.command({ "cmd": "state" }) is { "rev": rev, .. } &&
      input is { "rev": given, .. } &&
      rev == given else {
      return self.error("stale or missing UI revision")
    }
    if command == "advance" {
      return self.advance(input)
    }
    if command == "flush_storage" {
      return self.flush_storage(input)
    }
    if command == "capabilities" {
      return self.capabilities_cmd(input)
    }
    if command == "flush_capabilities" {
      return self.flush_capabilities(input)
    }
    if command == "restart" {
      return self.restart()
    }
    if command == "resolve" {
      guard input is { "id": id, "kind": String(kind), "result": result, .. } &&
        integer(id, 1, 2147483647) is Some(request) else {
        return self.error("expected positive request ID, kind and result")
      }
      let step = match self.core.resolve_checked(request, kind~, result) {
        Ok(step) => step
        Err(message) => return self.error(message)
      }
      if self.present(step, resolved=request) is Err(message) {
        return self.error(message)
      }
      return self.session.command({ "cmd": "state" })
    }
    let env = match viewport(input, self.core.environment()) {
      Ok(env) => env
      Err(message) => return self.error(message)
    }
    if self.present(self.core.set_env(env)) is Err(message) {
      return self.error(message)
    }
    let state = self.session.command({ "cmd": "state" })
    if state is Object(fields) {
      fields["safe_width"] = Json(env.safe_width())
      fields["safe_height"] = Json(env.safe_height())
      fields["font_scale"] = Json(env.font_scale)
      fields["reduce_motion"] = Json(env.reduce_motion)
      fields["horizontal_size_class"] = Json(env.horizontal_size_class)
      if env.vertical_size_class != "" {
        fields["vertical_size_class"] = Json(env.vertical_size_class)
      }
      if env.locale != "" {
        fields["locale"] = Json(env.locale)
      }
      if env.color_scheme != "" {
        fields["color_scheme"] = Json(env.color_scheme)
      }
    }
    return state
  }
  let request = if input is Object(fields) &&
    fields.get("cmd") == Some("layout") {
    let env = self.core.environment()
    let query = fields.copy()
    query["width"] = fields.get("width").unwrap_or(Json(env.safe_width()))
    query["font_scale"] = fields
      .get("font_scale")
      .unwrap_or(Json(env.font_scale))
    query["reduce_motion"] = fields
      .get("reduce_motion")
      .unwrap_or(Json(env.reduce_motion))
    Json::object(query)
  } else {
    input
  }
  let result = @rows.command(self.session, self.core, request)
  guard result is { "event_json": event, .. } else { return result }
  let step = match self.core.dispatch_json(event.stringify()) {
    Ok(step) => step
    Err(_) => return self.error("application rejected the control event")
  }
  if self.present(step) is Err(message) {
    return self.error(message)
  }
  self.session.command({ "cmd": "state" })
}

///|
pub fn[Model, Event] run(
  core : @core.Core[Model, Event],
  commands : Array[Json],
  key~ : String = "main",
  restart? : () -> @core.Core[Model, Event],
  strings? : @i18n.StringSpec,
) -> Json {
  let driver = match Driver::new(core, key~, restart?, strings?) {
    Ok(driver) => driver
    Err(message) =>
      return Json::object({
        "ok": false,
        "error": Json(message),
        "slice": Json(key),
      })
  }
  let results : Array[Json] = []
  let mut ok = true
  for command in commands {
    let input = if command is Object(obj) &&
      obj.get("rev") == Some("current") &&
      driver.command({ "cmd": "state" }) is { "rev": rev, .. } {
      let step = obj.copy()
      step["rev"] = rev
      Json::object(step)
    } else {
      command
    }
    let response = driver.command(input)
    results.push(response)
    if response is { "ok": false, .. } {
      ok = false
      break
    }
  }
  let report : Map[String, Json] = {
    "ok": Json(ok),
    "slice": Json(key),
    "steps": Json::array(results),
    "ui": driver.command({ "cmd": "inspect" }),
    "pending_effects": Json(driver.pending),
    "active_subscriptions": Json(driver.subscriptions),
  }
  if !ok {
    report["failed_step"] = Json(results.length() - 1)
  }
  Json::object(report)
}
