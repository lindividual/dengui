///|
/// Pure, target-independent agent-native debug, diff, settle, and trace-replay
/// command engine. Works identically on native and JS targets and directly
/// in headless `moon test` runs.
fn ok_json(fields : Map[String, Json]) -> String {
  fields["ok"] = Json::boolean(true)
  Json::object(fields).stringify()
}

///|
fn err_json(msg : String) -> String {
  Json::object({ "ok": Json::boolean(false), "error": Json::string(msg) }).stringify()
}

///|
fn diff_entry(path : String, op : String, value : Json) -> Json {
  Json::object({
    "path": Json::string(path),
    "op": Json::string(op),
    "value": value,
  })
}

///|
fn join_path(prefix : String, seg : String) -> String {
  if prefix == "" {
    seg
  } else {
    prefix + "." + seg
  }
}

///|
/// Recursive structural JSON diff producing concise `{path, op, value}` entries.
pub fn json_diff(
  old : Json,
  new : Json,
  path : String,
  out : Array[Json],
) -> Unit {
  if old == new {
    return
  }
  match (old, new) {
    (Object(a), Object(b)) => {
      let keys : Array[String] = []
      for k, _ in a {
        keys.push(k)
      }
      for k, _ in b {
        if !a.contains(k) {
          keys.push(k)
        }
      }
      keys.sort_by(fn(a, b) { a.lexical_compare(b) })
      for k in keys {
        let child_path = join_path(path, k)
        match (a.get(k), b.get(k)) {
          (Some(va), Some(vb)) => json_diff(va, vb, child_path, out)
          (None, Some(vb)) => out.push(diff_entry(child_path, "added", vb))
          (Some(_), None) =>
            out.push(diff_entry(child_path, "removed", Json::null()))
          (None, None) => ()
        }
      }
    }
    (Array(a), Array(b)) => {
      let max_len = if a.length() > b.length() {
        a.length()
      } else {
        b.length()
      }
      for i in 0..<max_len {
        let child_path = join_path(path, i.to_string())
        if i < a.length() && i < b.length() {
          json_diff(a[i], b[i], child_path, out)
        } else if i >= a.length() {
          out.push(diff_entry(child_path, "added", b[i]))
        } else {
          out.push(diff_entry(child_path, "removed", Json::null()))
        }
      }
    }
    _ =>
      out.push(diff_entry(if path == "" { "$" } else { path }, "changed", new))
  }
}

///|
/// Resolve a dot-separated path (object keys and non-negative array indices).
pub fn json_path(root : Json, path : String) -> Json? {
  if path == "" || path == "$" {
    return Some(root)
  }
  let mut current = root
  for part_view in path.split(".") {
    let part = part_view.to_owned()
    match current {
      Object(obj) =>
        match obj.get(part) {
          Some(v) => current = v
          None => return None
        }
      Array(items) => {
        let idx = @string.parse_int(part) catch { _ => return None }
        if idx < 0 || idx >= items.length() {
          return None
        }
        current = items[idx]
      }
      _ => return None
    }
  }
  Some(current)
}

///|
fn check_wait_match(value : Json?, obj : Map[String, Json]) -> Bool {
  match obj.get("equals") {
    Some(expected) =>
      match value {
        Some(actual) => actual == expected
        None => false
      }
    None =>
      match obj.get("contains") {
        Some(String(needle)) =>
          match value {
            Some(String(haystack)) => haystack.contains(needle)
            Some(other) => other.stringify().contains(needle)
            None => false
          }
        _ =>
          match obj.get("exists") {
            Some(False) => value is None
            _ =>
              match value {
                Some(Null) | None => false
                Some(_) => true
              }
          }
      }
  }
}

///|
fn[Model, Event] check_replay_rev(
  eobj : Map[String, Json],
  fresh : Core[Model, Event],
  op : String,
  errors : Array[Json],
) -> Bool {
  match eobj.get("rev_after") {
    Some(Number(expected_num, ..)) => {
      let expected = expected_num.to_int()
      if fresh.rev() != expected {
        errors.push(
          Json::string(
            "trace \{op} rev mismatch: expected \{expected}, got \{fresh.rev()}",
          ),
        )
        false
      } else {
        true
      }
    }
    _ => true
  }
}

///|
fn[Model, Event] Core::replay_entries(
  self : Core[Model, Event],
  entries : Array[Json],
  use_checkpoint~ : Bool = false,
) -> String {
  let fresh = if use_checkpoint {
    match self.trace_checkpoint {
      Some(cp) => Core::from_checkpoint(self.spec, cp)
      None => {
        let f = Core::new(self.spec)
        ignore(f.snapshot())
        f
      }
    }
  } else {
    let f = Core::new(self.spec)
    ignore(f.snapshot())
    f
  }
  let errors : Array[Json] = []
  let mut replayed = 0
  for entry in entries {
    guard entry is Object(eobj) else {
      errors.push(Json::string("trace entry is not an object"))
      continue
    }
    let op = match eobj.get("op") {
      Some(String(s)) => s
      _ => {
        errors.push(Json::string("missing trace op"))
        continue
      }
    }
    match op {
      "dispatch" =>
        match eobj.get("event") {
          Some(ev) =>
            match fresh.dispatch_json_value(ev) {
              Ok(_) =>
                if check_replay_rev(eobj, fresh, op, errors) {
                  replayed = replayed + 1
                }
              Err(msg) => errors.push(Json::string(msg))
            }
          None =>
            errors.push(Json::string("dispatch trace entry missing event"))
        }
      "resolve" =>
        match eobj.get("id") {
          Some(Number(id_num, ..)) => {
            let eff_id = id_num.to_int()
            let prev_resolves = fresh.resolve_count
            let result_val = eobj.get("result").unwrap_or(Json::null())
            ignore(fresh.resolve_json_value(eff_id, result_val))
            if fresh.resolve_count == prev_resolves {
              errors.push(
                Json::string(
                  "resolve trace entry references unknown/stale effect id \{eff_id}",
                ),
              )
            } else if check_replay_rev(eobj, fresh, op, errors) {
              replayed = replayed + 1
            }
          }
          _ => errors.push(Json::string("resolve trace entry missing id"))
        }
      "set_env" =>
        match eobj.get("env") {
          Some(env_val) => {
            ignore(fresh.set_env(parse_environment(env_val.stringify())))
            if check_replay_rev(eobj, fresh, op, errors) {
              replayed = replayed + 1
            }
          }
          None => errors.push(Json::string("set_env trace entry missing env"))
        }
      other => errors.push(Json::string("unknown trace op: " + other))
    }
  }
  ok_json({
    "verified": Json::boolean(errors.length() == 0),
    "replayed": Json::number(replayed.to_double()),
    "final_rev": Json::number(fresh.rev().to_double()),
    "view_model": fresh.view_model(),
    "pending_effects": Json::number(
      fresh.pending_effects().length().to_double(),
    ),
    "errors": Json::array(errors),
  })
}

///|
/// Execute one newline-JSON debug command and return a single-line JSON response.
pub fn[Model, Event] Core::debug_command(
  self : Core[Model, Event],
  line : String,
) -> String {
  let parsed = @json.parse(line) catch {
    err => return err_json("invalid JSON command: \{err}")
  }
  guard parsed is Object(obj) else {
    return err_json("command must be a JSON object")
  }
  let cmd = match obj.get("cmd") {
    Some(String(s)) => s
    _ => return err_json("missing cmd")
  }
  match cmd {
    "ping" =>
      ok_json({ "pong": Json::boolean(true), "version": Json::number(2.0) })
    "view_model" =>
      ok_json({
        "rev": Json::number(self.rev.to_double()),
        "view_model": self.last_vm,
      })
    "view_model_diff" => {
      let changes : Array[Json] = []
      match self.last_diff_vm {
        Some(prev) => json_diff(prev, self.last_vm, "", changes)
        None => changes.push(diff_entry("$", "added", self.last_vm))
      }
      self.last_diff_vm = Some(self.last_vm)
      ok_json({
        "rev": Json::number(self.rev.to_double()),
        "changes": Json::array(changes),
      })
    }
    "dispatch" =>
      match obj.get("event") {
        Some(ev_val) =>
          match self.dispatch_json_value(ev_val) {
            Ok(step) => ok_json({ "step": step.to_json_value() })
            Err(msg) => err_json(msg)
          }
        None => err_json("missing event")
      }
    "resolve" =>
      match obj.get("id") {
        Some(Number(id_num, ..)) => {
          let result_val = obj.get("result").unwrap_or(Json::null())
          let step = self.resolve_json_value(id_num.to_int(), result_val)
          ok_json({ "step": step.to_json_value() })
        }
        _ => err_json("missing numeric effect id")
      }
    "set_env" =>
      match obj.get("env") {
        Some(env_val) => {
          let step = self.set_env_json(env_val.stringify())
          ok_json({ "step": step.to_json_value() })
        }
        None => err_json("missing env")
      }
    "pending_effects" => {
      let list = self.pending_effects().map(fn(e) { e.to_json_value() })
      ok_json({ "effects": Json::array(list) })
    }
    "active_subscriptions" => {
      let list = self.active_subscriptions().map(fn(s) { s.to_json_value() })
      ok_json({ "subscriptions": Json::array(list) })
    }
    "settle" | "wait_settle" =>
      ok_json({
        "settled": Json::boolean(self.is_settled()),
        "rev": Json::number(self.rev.to_double()),
        "pending_effects": Json::number(self.pending.length().to_double()),
        "active_subscriptions": Json::number(
          self.active_subs.length().to_double(),
        ),
      })
    "wait_for" => {
      let path = match obj.get("path") {
        Some(String(s)) => s
        _ => return err_json("missing path")
      }
      let value = json_path(self.last_vm, path)
      let matched = check_wait_match(value, obj)
      ok_json({
        "matched": Json::boolean(matched),
        "rev": Json::number(self.rev.to_double()),
        "value": value.unwrap_or(Json::null()),
      })
    }
    "env" => ok_json({ "env": self.env.to_json_value() })
    "stats" =>
      ok_json({
        "rev": Json::number(self.rev.to_double()),
        "dispatches": Json::number(self.dispatch_count.to_double()),
        "resolves": Json::number(self.resolve_count.to_double()),
        "effects_emitted": Json::number(self.effects_emitted.to_double()),
        "pending_effects": Json::number(self.pending.length().to_double()),
        "active_subscriptions": Json::number(
          self.active_subs.length().to_double(),
        ),
      })
    "trace_start" => {
      self.tracing = true
      self.trace.clear()
      self.trace_seq = 0
      self.trace_start_rev = self.rev
      self.trace_from_initial = self.dispatch_count == 0 &&
        self.resolve_count == 0 &&
        self.env == Environment::default()
      self.trace_checkpoint = Some(self.capture_checkpoint())
      ok_json({
        "tracing": Json::boolean(true),
        "start_rev": Json::number(self.rev.to_double()),
        "from_initial": Json::boolean(self.trace_from_initial),
      })
    }
    "trace_stop" => {
      self.tracing = false
      ok_json({
        "tracing": Json::boolean(false),
        "count": Json::number(self.trace.length().to_double()),
      })
    }
    "trace_export" => {
      let entries = self.trace.map(fn(e) { e.to_json_value() })
      ok_json({
        "entries": Json::array(entries),
        "start_rev": Json::number(self.trace_start_rev.to_double()),
        "from_initial": Json::boolean(self.trace_from_initial),
      })
    }
    "trace_replay" =>
      match obj.get("entries") {
        Some(Array(arr)) => self.replay_entries(arr, use_checkpoint=false)
        _ =>
          self.replay_entries(
            self.trace.map(fn(e) { e.to_json_value() }),
            use_checkpoint=true,
          )
      }
    other => err_json("unknown cmd: " + other)
  }
}
