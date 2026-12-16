///|
priv struct ExploreConfig {
  max_states : Int32
  max_depth : Int32
  max_actions_per_state : Int32
  include_destructive : Bool
  include_rows : Bool
  contrast : Bool
  contrast_minimum : Double
  widths : Array[Double]?
}

///|
priv struct ExploreNode[Model, Event] {
  core : @core.Core[Model, Event]
  session : @ui.UiSession
  depth : Int32
  path : Array[Json]
}

///|
fn parse_explore_bool(
  fields : Map[String, Json],
  key : String,
  default : Bool,
) -> Result[Bool, String] {
  match fields.get(key) {
    None => Ok(default)
    Some(True) => Ok(true)
    Some(False) => Ok(false)
    _ => Err("expected boolean " + key)
  }
}

///|
fn parse_explore_config(input : Json) -> Result[ExploreConfig, String] {
  guard input is Object(fields) else {
    return Err("expected explore command object")
  }
  guard integer(fields.get("max_states").unwrap_or(32), 1, 100)
    is Some(max_states) else {
    return Err("expected max_states in 1..100")
  }
  guard integer(fields.get("max_depth").unwrap_or(4), 0, 12) is Some(max_depth) else {
    return Err("expected max_depth in 0..12")
  }
  guard integer(fields.get("max_actions_per_state").unwrap_or(20), 1, 50)
    is Some(max_actions_per_state) else {
    return Err("expected max_actions_per_state in 1..50")
  }
  let include_destructive = match
    parse_explore_bool(fields, "include_destructive", false) {
    Ok(v) => v
    Err(msg) => return Err(msg)
  }
  let include_rows = match parse_explore_bool(fields, "include_rows", false) {
    Ok(v) => v
    Err(msg) => return Err(msg)
  }
  let contrast = match parse_explore_bool(fields, "contrast", true) {
    Ok(v) => v
    Err(msg) => return Err(msg)
  }
  guard fields.get("contrast_minimum").unwrap_or(4.5)
    is Number(contrast_minimum, ..) &&
    contrast_minimum >= 1.0 &&
    contrast_minimum <= 21.0 &&
    contrast_minimum.is_finite() else {
    return Err("expected contrast_minimum in 1..21")
  }
  let widths = match fields.get("widths") {
    None => None
    Some(Array(raw_widths)) if raw_widths.length() >= 1 &&
      raw_widths.length() <= 8 => {
      let parsed : Array[Double] = []
      for w in raw_widths {
        guard positive(w) is Some(val) else {
          return Err("expected positive finite numbers in widths")
        }
        parsed.push(val)
      }
      Some(parsed)
    }
    _ => return Err("expected widths array with 1..8 positive numbers")
  }
  Ok({
    max_states,
    max_depth,
    max_actions_per_state,
    include_destructive,
    include_rows,
    contrast,
    contrast_minimum,
    widths,
  })
}

///|
fn strip_rev(cmd : Json) -> Json {
  guard cmd is Object(obj) else { return cmd }
  let out : Map[String, Json] = Map([])
  for k, v in obj {
    if k != "rev" {
      out[k] = v
    }
  }
  Json::object(out)
}

///|
fn[Model, Event] row_slice_fingerprint(
  core : @core.Core[Model, Event],
  key : String,
) -> String {
  match core.slice_raw(key) {
    None => ""
    Some(raw) =>
      match (@json.parse(raw) catch { _ => Json::null() }) {
        { "count": Number(n, ..), "generation": Number(_, ..), .. } =>
          n.to_int().to_string()
        _ => raw
      }
  }
}

///|
fn[Model, Event] explore_fingerprint(
  core : @core.Core[Model, Event],
  slice_key : String,
  state : Map[String, Json],
) -> String {
  let screen_slice = core.slice_raw(slice_key).unwrap_or("")
  let row_slice = match state.get("row_source") {
    Some(String(rk)) => row_slice_fingerprint(core, rk)
    _ => ""
  }
  let page_row_slice = match state.get("page_row_source") {
    Some(String(pk)) => row_slice_fingerprint(core, pk)
    _ => ""
  }
  let sheet = state.get("sheet").unwrap_or(Json::null()).stringify()
  let confirm = state.get("confirm").unwrap_or(Json::null()).stringify()
  let split = state.get("split").unwrap_or(Json::boolean(false)).stringify()
  Json::array([
    Json(screen_slice),
    Json(row_slice),
    Json(page_row_slice),
    Json(sheet),
    Json(confirm),
    Json(split),
  ]).stringify()
}

///|
fn push_unique_str(list : Array[String], value : Json?) -> Unit {
  if value is Some(String(s)) && s != "" && !list.contains(s) {
    list.push(s)
  }
}

///|
fn push_capped_error(errors : Array[String], message : String) -> Unit {
  if errors.length() < 32 {
    errors.push(message)
  }
}

///|
fn[Model, Event] Driver::explore(
  self : Driver[Model, Event],
  input : Json,
) -> Json {
  let cfg = match parse_explore_config(input) {
    Ok(c) => c
    Err(msg) => return self.error(msg)
  }
  let root_state = self.session.command({ "cmd": "state" })
  guard root_state is Object(root_fields) &&
    root_fields.get("screen") is Some(String(_)) else {
    return self.error("no screen presented")
  }
  let start_core = self.core.fork()
  let start_session = self.session.fork()
  let start_fp = explore_fingerprint(start_core, self.key, root_fields)
  let visited_map : Map[String, Int32] = Map([])
  visited_map[start_fp] = 0
  let queue : Array[ExploreNode[Model, Event]] = [
    { core: start_core, session: start_session, depth: 0, path: [], },
  ]
  let mut head = 0
  let mut transitions = 0
  let mut truncated = false
  let mut audit_conflicts = 0
  let screens : Array[String] = []
  let sheets : Array[String] = []
  let contrast_problems : Array[Json] = []
  let seen_contrast : Map[String, Bool] = Map([])
  let errors : Array[String] = []
  let states : Array[Json] = []

  while head < queue.length() {
    let node = queue[head]
    head += 1
    let state_json = node.session.command({ "cmd": "state" })
    guard state_json is Object(state_fields) else { continue }
    let screen_val = state_fields.get("screen").unwrap_or(Json::null())
    let sheet_val = state_fields.get("sheet").unwrap_or(Json::null())
    let confirm_val = state_fields.get("confirm").unwrap_or(Json::null())
    let is_split = state_fields.get("split") == Some(Json::boolean(true))
    push_unique_str(screens, Some(screen_val))
    push_unique_str(sheets, Some(sheet_val))

    let title_val = if confirm_val is Object(cfields) {
      cfields.get("title").unwrap_or(Json::null())
    } else {
      match node.session.command({ "cmd": "content", "limit": 1 }) {
        { "ok": true, "title": t, .. } => t
        _ => Json::null()
      }
    }

    let actions_res = @rows.command(node.session, node.core, {
      "cmd": "actions",
      "offset": 0,
      "limit": Json(cfg.max_actions_per_state),
    })
    let action_items = match actions_res {
      { "ok": true, "items": Array(items), .. } => items
      _ => []
    }
    let actions_count = match actions_res {
      { "ok": true, "total": Number(n, ..), .. } => n.to_int()
      _ => action_items.length()
    }

    let state_summary : Map[String, Json] = {
      "index": Json(states.length()),
      "depth": Json(node.depth),
      "path": Json::array(node.path),
      "screen": screen_val,
      "sheet": sheet_val,
      "split": Json(is_split),
      "confirm": confirm_val,
      "title": title_val,
      "actions_count": Json(actions_count),
      "pending_effects": Json(node.core.pending_effects().length()),
      "active_subscriptions": Json(node.core.active_subscriptions().length()),
    }

    if cfg.contrast && node.session.style() is Some(style) {
      let pairs = contrast_pairs(style)
      let problems = pairs.filter(pair => pair.ratio < cfg.contrast_minimum)
      state_summary["contrast_passed"] = Json(problems.is_empty())
      for p in problems {
        let key = p.mode +
          "|" +
          p.foreground +
          "|" +
          p.background +
          "|" +
          p.text +
          "|" +
          p.fill
        if !seen_contrast.contains(key) {
          seen_contrast[key] = true
          if contrast_problems.length() < 32 {
            contrast_problems.push(Json(p))
          }
        }
      }
    }

    if cfg.widths is Some(ws) && confirm_val is Null {
      let env = node.core.environment()
      let layouts : Array[Json] = []
      for w in ws {
        let lres = node.session.command({
          "cmd": "layout",
          "width": Json(w),
          "font_scale": Json(env.font_scale),
          "reduce_motion": Json(env.reduce_motion),
        })
        if lres is { "ok": true, "groups": Array(groups), .. } {
          let cols : Array[Json] = []
          for g in groups {
            if g is { "columns": c, .. } {
              cols.push(c)
            }
          }
          layouts.push(
            Json::object({ "width": Json(w), "columns": Json::array(cols) }),
          )
        }
      }
      state_summary["layouts"] = Json::array(layouts)
    }

    states.push(Json::object(state_summary))

    // Collect candidate commands for BFS expansion.
    let candidates : Array[Json] = []
    for item in action_items {
      guard item is Object(entry) else { continue }
      if entry.get("needs_value") == Some(Json::boolean(true)) {
        continue
      }
      if !cfg.include_destructive &&
        entry.get("role") == Some(Json::string("confirm")) &&
        entry.get("destructive") == Some(Json::boolean(true)) {
        continue
      }
      if entry.get("command") is Some(Object(_) as cmd) {
        candidates.push(cmd)
      }
    }

    if cfg.include_rows && confirm_val is Null {
      let row_keys : Array[String] = []
      push_unique_str(row_keys, state_fields.get("row_source"))
      push_unique_str(row_keys, state_fields.get("page_row_source"))
      for rk in row_keys {
        let row_res = @rows.command(node.session, node.core, {
          "cmd": "actions",
          "key": Json(rk),
          "offset": 0,
          "limit": 3,
        })
        if row_res is { "ok": true, "items": Array(ritems), .. } {
          for ritem in ritems {
            if ritem is { "command": Object(_) as cmd, .. } {
              candidates.push(cmd)
            }
          }
        }
      }
    }

    for cmd in candidates {
      let next_core = node.core.fork()
      let next_session = node.session.fork()
      transitions += 1
      let step_res = @rows.command(next_session, next_core, cmd)
      if step_res is { "event_json": event, .. } {
        let step = match next_core.dispatch_json(event.stringify()) {
          Ok(s) => s
          Err(_) => {
            push_capped_error(errors, "application rejected the control event")
            continue
          }
        }
        let issues = @testing.db_conflicts(next_core, step)
        audit_conflicts += issues.length()
        if step.changed_slices.contains(self.key) {
          match step.slices.get(self.key) {
            Some(screen) =>
              if next_session.present_json(screen) is Err(msg) {
                push_capped_error(
                  errors,
                  "invalid UI slice '" + self.key + "': " + msg,
                )
                continue
              }
            None => {
              push_capped_error(errors, "screen slice removed: " + self.key)
              continue
            }
          }
        }
      } else if step_res is { "ok": false, .. } {
        let err_msg = match step_res {
          { "error": String(msg), .. } => msg
          _ => "action failed"
        }
        push_capped_error(errors, err_msg)
        continue
      }

      let next_state = next_session.command({ "cmd": "state" })
      guard next_state is Object(next_fields) else { continue }
      let fp = explore_fingerprint(next_core, self.key, next_fields)
      if !visited_map.contains(fp) {
        if node.depth >= cfg.max_depth || visited_map.length() >= cfg.max_states {
          truncated = true
        } else {
          visited_map[fp] = states.length() + (queue.length() - head)
          let next_path = node.path.copy()
          next_path.push(strip_rev(cmd))
          queue.push({
            core: next_core,
            session: next_session,
            depth: node.depth + 1,
            path: next_path,
          })
        }
      }
    }
  }

  screens.sort_by(fn(a, b) { a.lexical_compare(b) })
  sheets.sort_by(fn(a, b) { a.lexical_compare(b) })

  let passed = errors.is_empty() &&
    audit_conflicts == 0 &&
    contrast_problems.is_empty()

  let out = root_fields.copy()
  out["visited"] = Json(states.length())
  out["transitions"] = Json(transitions)
  out["truncated"] = Json(truncated)
  out["screens"] = Json::array(screens.map(Json::string))
  out["sheets"] = Json::array(sheets.map(Json::string))
  out["passed"] = Json(passed)
  out["contrast_problems"] = Json::array(contrast_problems)
  out["audit_conflicts"] = Json(audit_conflicts)
  out["errors"] = Json::array(errors.map(Json::string))
  out["states"] = Json::array(states)
  Json::object(out)
}
