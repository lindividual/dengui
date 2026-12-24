///|
#derive(Eq, Debug)
pub(all) enum StorageStatus {
  Restoring
  Ready
  Saving
  ReadFailed
  WriteFailed
  InvalidRecord
  UnsupportedVersion(Int32)
  InvalidConfiguration
}

///|
pub(all) enum StorageAction {
  Retry
  ReplaceInvalid
}

///|
struct Storage[Model, Data] {
  key : String
  version : Int32
  select : (Model) -> Data
  restore : (Model, Data) -> Model
  migrate : ((Int32, Json) -> Result[Data, String])?
  merge : ((Data, Data, Data) -> Data)?
}

///|
pub fn[Model, Data] storage(
  key : String,
  select~ : (Model) -> Data,
  restore~ : (Model, Data) -> Model,
  version~ : Int32 = 1,
  migrate? : (Int32, Json) -> Result[Data, String],
  merge? : (Data, Data, Data) -> Data,
) -> Storage[Model, Data] {
  { key, version, select, restore, migrate, merge, }
}

///|
pub fn[Model] local_state(
  key : String,
  version~ : Int32 = 1,
  migrate? : (Int32, Json) -> Result[Model, String],
  merge? : (Model, Model, Model) -> Model,
) -> Storage[Model, Model] {
  storage(
    key,
    select=m => m,
    restore=(_, data) => data,
    version~,
    migrate?,
    merge?,
  )
}

///|
pub struct Stored[Model, Data] {
  model : Model
  status : StorageStatus
  priv checkpoint : Data
  priv edited : Bool
}

///|
pub enum StoredEvent[Event] {
  UserEvent(Event)
  DidRead(Json)
  DidWrite(Bool)
}

///|
pub fn[Event] StoredEvent::send(event : Event) -> StoredEvent[Event] {
  UserEvent(event)
}

///|
fn[Model, Data, Event] Storage::read(
  self : Storage[Model, Data],
  state : Stored[Model, Data],
) -> UpdateResult[Stored[Model, Data], StoredEvent[Event]] {
  with_effect(
    { ..state, status: Restoring, },
    effect_storage_get(self.key, result => Some(DidRead(result))),
  )
}

///|
fn[Model, Data : ToJson, Event] Storage::write(
  self : Storage[Model, Data],
  state : Stored[Model, Data],
  data : Data,
) -> UpdateResult[Stored[Model, Data], StoredEvent[Event]] {
  let value = Json::object({
    "version": Json(self.version),
    "data": data.to_json(),
  }).stringify()
  with_effect(
    { ..state, status: Saving, checkpoint: data, edited: false, },
    effect_storage_set(
      self.key,
      value,
      on_result=Some(reply => Some(DidWrite(reply is { "ok": true, .. }))),
    ),
  )
}

///|
fn[Model, Data : FromJson] Storage::decode(
  self : Storage[Model, Data],
  value : String,
) -> Result[(Data, Bool), StorageStatus] {
  let raw = @json.parse(value) catch { _ => return Err(InvalidRecord) }
  guard raw is { "version": Number(n, ..), "data": data, .. } &&
    n >= 1 &&
    n <= 2147483647 &&
    n == n.to_int().to_double() else {
    return Err(InvalidRecord)
  }
  let version = n.to_int()
  if version != self.version {
    guard version < self.version &&
      self.migrate is Some(upgrade) &&
      upgrade(version, data) is Ok(result) else {
      return Err(UnsupportedVersion(version))
    }
    return Ok((result, true))
  }
  let decoded : Data = @json.from_json(data) catch {
    _ => return Err(InvalidRecord)
  }
  Ok((decoded, false))
}

///|
fn[Model, Data : Eq + ToJson + FromJson, Event] Storage::finish_read(
  self : Storage[Model, Data],
  state : Stored[Model, Data],
  reply : Json,
) -> UpdateResult[Stored[Model, Data], StoredEvent[Event]] {
  let latest = (self.select)(state.model)
  match reply {
    { "ok": true, "found": false, "value": value, .. } if value != Json::null() =>
      pure({ ..state, status: ReadFailed, })
    { "ok": true, "found": false, .. } =>
      if state.edited {
        self.write(state, latest)
      } else {
        pure({ ..state, status: Ready, })
      }
    { "ok": true, "found": true, "value": String(value), .. } => {
      let (saved, upgraded) = match self.decode(value) {
        Ok(pair) => pair
        Err(status) => return pure({ ..state, status, })
      }
      let data = if !state.edited {
        saved
      } else if self.merge is Some(combine) {
        combine(state.checkpoint, saved, latest)
      } else {
        latest
      }
      let model = if data == latest {
        state.model
      } else {
        (self.restore)(state.model, data)
      }
      let current = if data == latest { latest } else { (self.select)(model) }
      let next : Stored[Model, Data] = {
        model,
        status: Ready,
        checkpoint: current,
        edited: false,
      }
      if upgraded || current != saved {
        self.write(next, current)
      } else {
        pure(next)
      }
    }
    _ => pure({ ..state, status: ReadFailed, })
  }
}

///|
fn[Model, Data : ToJson, Event] Storage::recover(
  self : Storage[Model, Data],
  state : Stored[Model, Data],
  action : StorageAction,
) -> UpdateResult[Stored[Model, Data], StoredEvent[Event]] {
  match (state.status, action) {
    (ReadFailed | InvalidRecord | UnsupportedVersion(_), Retry) =>
      self.read(state)
    (WriteFailed, Retry) | (InvalidRecord, ReplaceInvalid) =>
      self.write(state, (self.select)(state.model))
    _ => pure(state)
  }
}

///|
fn[Model, Data : Eq + ToJson, Event] Storage::changed(
  self : Storage[Model, Data],
  state : Stored[Model, Data],
) -> UpdateResult[Stored[Model, Data], StoredEvent[Event]] {
  match state.status {
    Saving | WriteFailed | InvalidConfiguration => pure(state)
    Ready => {
      let current = (self.select)(state.model)
      if current == state.checkpoint {
        pure(state)
      } else {
        self.write(state, current)
      }
    }
    Restoring | ReadFailed | InvalidRecord | UnsupportedVersion(_) => {
      let edited = state.edited ||
        (self.select)(state.model) != state.checkpoint
      pure({ ..state, edited, })
    }
  }
}

///|
pub fn[Model, Event, Data : Eq + FromJson + ToJson] AppSpec::with_storage(
  self : AppSpec[Model, Event],
  store : Storage[Model, Data],
  storage_action~ : (Event) -> StorageAction? = _ => None,
) -> AppSpec[Stored[Model, Data], StoredEvent[Event]] {
  AppSpec::new(
    init=() => {
      let initial = (self.init)()
      let state : Stored[Model, Data] = {
        model: initial.model,
        status: Restoring,
        checkpoint: (store.select)(initial.model),
        edited: false,
      }
      let load = if store.key.trim() == "" || store.version <= 0 {
        pure({ ..state, status: InvalidConfiguration, })
      } else {
        store.read(state)
      }
      forward_effects(load, initial.effects)
    },
    update=(event, state) => {
      match event {
        UserEvent(action) =>
          if storage_action(action) is Some(command) {
            store.recover(state, command)
          } else {
            let result = (self.update)(action, state.model)
            let next = store.changed({ ..state, model: result.model, })
            forward_effects(next, result.effects)
          }
        DidRead(reply) =>
          if state.status == Restoring {
            store.finish_read(state, reply)
          } else {
            pure(state)
          }
        DidWrite(ok) =>
          if state.status != Saving {
            pure(state)
          } else if !ok {
            pure({ ..state, status: WriteFailed, })
          } else {
            store.changed({ ..state, status: Ready, })
          }
      }
    },
    view_model=(state, env) => (self.view_model)(state.model, env),
    view_slices=(state, env) => (self.view_slices)(state.model, env),
    subscriptions=(state, env) => {
      (self.subscriptions)(state.model, env).map(sub => {
        sub.map(StoredEvent::send)
      })
    },
    decode_event=json => (self.decode_event)(json).map(StoredEvent::send),
  )
}

///|
fn[Model, Event] forward_effects(
  next : UpdateResult[Model, StoredEvent[Event]],
  effects : Array[Effect[Event]],
) -> UpdateResult[Model, StoredEvent[Event]] {
  if effects.is_empty() {
    return next
  }
  let lifted = effects.map(e => e.map(StoredEvent::send))
  if next.effects.is_empty() {
    with_effects(next.model, lifted)
  } else {
    next.and_effects(lifted)
  }
}
