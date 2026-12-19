///|
/// A single state-changing host call. Payloads use the same JSON dialect
/// as the bridge, including batched dispatch and row actions.
pub(all) enum HostRequest {
  Snapshot
  Dispatch(String)
  Resolve(Int32, String)
  SetEnvironment(String)
}

///|
fn write_json_string(buf : StringBuilder, s : String) -> Unit {
  for c in s {
    if c < ' ' || c == '"' || c == '\\' {
      buf.write_string(Json::string(s).stringify())
      return
    }
  }
  buf.write_char('"')
  buf.write_string(s)
  buf.write_char('"')
}

///|
/// Run a request and encode the v2 reply before another step can advance
/// the core. This reuses the exact JSON retained for change detection.
/// Use the typed methods and StepResult::to_json_string for detached steps.
pub fn[Model, Event] Core::host_step(
  self : Core[Model, Event],
  request : HostRequest,
) -> String {
  let prev_wire_only = self.wire_only
  self.wire_only = !self.mirror
  let step = match request {
    Snapshot => self.snapshot()
    Dispatch(input) =>
      match self.dispatch_json(input) {
        Ok(step) => step
        Err(message) => {
          self.wire_only = prev_wire_only
          let buf = StringBuilder()
          buf.write_string("{\"version\":2,\"ok\":false,\"error\":")
          write_json_string(buf, message)
          buf.write_char('}')
          return buf.to_string()
        }
      }
    Resolve(id, result) => self.resolve(id, result)
    SetEnvironment(env) => self.set_env_json(env)
  }
  self.wire_only = prev_wire_only
  // Keep fields and order identical to StepResult::to_json_value. Only
  // generated JSON fragments can be inserted directly. Arbitrary input,
  // including slice names, always goes through the JSON encoder.
  let buf = StringBuilder(capacity=256)
  buf.write_string("{\"version\":2,\"rev\":")
  buf.write_string(step.rev.to_string())
  buf.write_string(",\"changed\":")
  buf.write_string(if step.changed { "true" } else { "false" })
  buf.write_string(",\"effects\":")
  if step.effects.is_empty() {
    buf.write_string("[]")
  } else {
    buf.write_char('[')
    for i, e in step.effects {
      if i > 0 {
        buf.write_char(',')
      }
      buf.write_string(e.to_json_value().stringify())
    }
    buf.write_char(']')
  }
  buf.write_string(",\"pending_effects\":")
  buf.write_string(step.pending_effects.to_string())
  buf.write_string(",\"sub_ops\":")
  if step.sub_ops.is_empty() {
    buf.write_string("[]")
  } else {
    buf.write_char('[')
    for i, op in step.sub_ops {
      if i > 0 {
        buf.write_char(',')
      }
      buf.write_string(op.to_json_value().stringify())
    }
    buf.write_char(']')
  }
  buf.write_string(",\"active_subscriptions\":")
  buf.write_string(step.active_subscriptions.to_string())
  buf.write_string(",\"changed_slices\":")
  if step.changed_slices.is_empty() {
    buf.write_string("[]")
  } else {
    buf.write_char('[')
    for i, name in step.changed_slices {
      if i > 0 {
        buf.write_char(',')
      }
      write_json_string(buf, name)
    }
    buf.write_char(']')
  }
  buf.write_string(",\"slices\":")
  self.append_slices(buf, step.slices, delta=true)
  buf.write_string(",\"cancelled_effects\":")
  if step.cancelled_effects.is_empty() {
    buf.write_string("[]")
  } else {
    buf.write_char('[')
    for i, id in step.cancelled_effects {
      if i > 0 {
        buf.write_char(',')
      }
      buf.write_string(id.to_string())
    }
    buf.write_char(']')
  }
  if step.changed {
    buf.write_string(",\"view_model\":")
    if self.mirror && step.view_model is Object(vm) {
      self.append_slices(buf, vm, delta=false)
    } else if self.mirror {
      buf.write_string(step.view_model.stringify())
    } else {
      buf.write_string(self.last_vm_str)
    }
  }
  buf.write_char('}')
  buf.to_string()
}

///|
fn[Model, Event] Core::append_slices(
  self : Core[Model, Event],
  buf : StringBuilder,
  slices : Map[String, Json],
  delta~ : Bool,
) -> Unit {
  if slices.is_empty() {
    buf.write_string("{}")
    return
  }
  buf.write_char('{')
  let mut comma = false
  for key, _ in slices {
    if comma {
      buf.write_char(',')
    }
    write_json_string(buf, key)
    buf.write_char(':')
    // Removed keys are absent from the cache and encoded as JSON null.
    // A mirrored view_model is always a snapshot, even on a patch step.
    let encoded = if delta && self.step_wire.get(key) is Some(wire) {
      wire
    } else {
      self.materialize_slice(key).unwrap_or("null")
    }
    buf.write_string(encoded)
    comma = true
  }
  buf.write_char('}')
}
