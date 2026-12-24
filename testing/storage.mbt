///|
struct MemoryStorage {
  values : Map[String, String]
}

///|
pub fn MemoryStorage::new(initial~ : Map[String, String] = {}) -> MemoryStorage {
  { values: initial.copy(), }
}

///|
pub fn MemoryStorage::get(self : MemoryStorage, key : String) -> String? {
  self.values.get(key)
}

///|
struct StorageQueue {
  pending : @sorted_map.SortedMap[Int32, @core.EffectRequest]
  mut flushing : Bool
  mut overflow : Bool
  mut processed : Int32
}

///|
pub fn StorageQueue::new() -> StorageQueue {
  {
    pending: @sorted_map.from_array([]),
    flushing: false,
    overflow: false,
    processed: 0,
  }
}

///|
pub fn StorageQueue::record(
  self : StorageQueue,
  step : @core.StepResult,
  resolved? : Int32,
) -> Unit {
  if self.overflow {
    return
  }
  if resolved is Some(id) {
    self.pending.remove(id)
  }
  for id in step.cancelled_effects {
    self.pending.remove(id)
  }
  for request in step.effects {
    match request.kind {
      "storage.get" | "storage.set" | "storage.remove" => {
        if self.pending.length() >= 10000 {
          self.pending.clear()
          self.overflow = true
          return
        }
        self.pending[request.id] = request
      }
      _ => ()
    }
  }
}

///|
pub fn StorageQueue::processed(self : StorageQueue) -> Int32 {
  self.processed
}

///|
fn MemoryStorage::reply(
  self : MemoryStorage,
  request : @core.EffectRequest,
) -> Json {
  guard request.payload is { "key": String(key), .. } && key != "" else {
    return { "ok": false, "error": "missing key" }
  }
  match request.kind {
    "storage.get" =>
      match self.values.get(key) {
        None => { "ok": true, "found": false, "value": Json::null() }
        Some(value) => { "ok": true, "found": true, "value": Json(value) }
      }
    "storage.set" if !(request.payload is { "value": String(_), .. }) =>
      { "ok": false, "error": "missing value" }
    _ => { "ok": true }
  }
}

///|
pub fn[Model, Event] StorageQueue::flush(
  self : StorageQueue,
  core : @core.Core[Model, Event],
  storage : MemoryStorage,
  max_steps~ : Int32 = 10000,
  on_step~ : (@core.StepResult) -> Result[Unit, String] = _ => Ok(()),
) -> Result[Int32, String] {
  guard !self.flushing else { return Err("storage flush is already active") }
  self.processed = 0
  guard max_steps > 0 else { return Err("expected positive max_steps") }
  self.flushing = true
  defer {
    self.flushing = false
  }
  while self.pending.first() is Some((id, request)) {
    if self.processed == max_steps {
      return Err("storage reached max_steps after \{self.processed} operations")
    }
    let result = storage.reply(request)
    self.pending.remove(id)
    let next = if request.expects_result {
      match core.resolve_checked(id, kind=request.kind, result) {
        Ok(step) => Some(step)
        Err(message) => return Err(message)
      }
    } else {
      None
    }
    if result is { "ok": true, .. } &&
      request.payload is { "key": String(key), .. } {
      match request.kind {
        "storage.set" if request.payload is { "value": String(value), .. } =>
          storage.values[key] = value
        "storage.remove" => storage.values.remove(key)
        _ => ()
      }
    }
    self.processed += 1
    if next is Some(step) {
      self.record(step)
      if on_step(step) is Err(message) {
        return Err(message)
      }
    }
  }
  if self.overflow {
    return Err(
      "storage queue exceeded 10000 pending operations, restart the session",
    )
  }
  Ok(self.processed)
}
