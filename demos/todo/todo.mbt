///|
/// Reference v2 application: Todos with persistent host storage, timed toast
/// notifications, responsive `Environment` layout hints, and zero UI op code.
let storage_key : String = "dengui.todo.items"

///|
#derive(Eq)
pub(all) enum Filter {
  All
  Active
  Done
}

///|
#derive(Eq)
pub(all) struct TodoItem {
  id : Int32
  title : String
  done : Bool
}

///|
pub(all) struct TodoModel {
  items : Array[TodoItem]
  draft : String
  filter : Filter
  next_id : Int32
  toast : String?
  toast_seq : Int32
  hydrated : Bool
  storage_error : String?
}

///|
pub(all) enum TodoEvent {
  EditDraft(String)
  Add
  Toggle(Int32)
  Delete(Int32)
  ClearCompleted
  SetFilter(Filter)
  Hydrated(String?)
  StorageFailed(String)
  DismissToast(Int32)
}

///|
fn seed_items() -> Array[TodoItem] {
  [
    { id: 1, title: "Read the architecture docs", done: true, },
    { id: 2, title: "Build something with dengui", done: false, },
    { id: 3, title: "Ship it", done: false, },
  ]
}

///|
fn encode_items(items : Array[TodoItem]) -> String {
  Json::array(
    items.map(fn(item) {
      Json::object({
        "id": Json::number(item.id.to_double()),
        "title": Json::string(item.title),
        "done": Json::boolean(item.done),
      })
    }),
  ).stringify()
}

///|
fn decode_items(raw : String) -> Array[TodoItem]? {
  let parsed = @json.parse(raw) catch { _ => return None }
  guard parsed is Array(arr) else { return None }
  let items : Array[TodoItem] = []
  for entry in arr {
    guard entry is Object(obj) else { return None }
    let id = match obj.get("id") {
      Some(Number(n, ..)) => n.to_int()
      _ => return None
    }
    let title = match obj.get("title") {
      Some(String(s)) => s
      _ => return None
    }
    let done = match obj.get("done") {
      Some(True) => true
      Some(False) => false
      _ => return None
    }
    items.push({ id, title, done, })
  }
  Some(items)
}

///|
fn max_next_id(items : Array[TodoItem]) -> Int32 {
  let mut max_id = 0
  for item in items {
    if item.id > max_id {
      max_id = item.id
    }
  }
  max_id + 1
}

///|
fn handle_storage_get_result(res : Json) -> TodoEvent? {
  match res {
    Object(obj) =>
      match obj.get("ok") {
        Some(False) => {
          let err = match obj.get("error") {
            Some(String(s)) => s
            _ => "storage read failed"
          }
          Some(StorageFailed(err))
        }
        _ =>
          match obj.get("value") {
            Some(String(raw)) => Some(Hydrated(Some(raw)))
            _ => Some(Hydrated(None))
          }
      }
    String(raw) => Some(Hydrated(Some(raw)))
    Null => Some(Hydrated(None))
    _ => Some(Hydrated(None))
  }
}

///|
fn handle_storage_set_result(res : Json) -> TodoEvent? {
  match res {
    Object(obj) =>
      match obj.get("ok") {
        Some(False) => {
          let err = match obj.get("error") {
            Some(String(s)) => s
            _ => "storage write failed"
          }
          Some(StorageFailed(err))
        }
        _ => None
      }
    _ => None
  }
}

///|
pub fn todo_init() -> @core.UpdateResult[TodoModel, TodoEvent] {
  let model : TodoModel = {
    items: seed_items(),
    draft: "",
    filter: All,
    next_id: 4,
    toast: None,
    toast_seq: 0,
    hydrated: false,
    storage_error: None,
  }
  @core.with_effect(
    model,
    @core.effect_storage_get(storage_key, handle_storage_get_result),
  )
}

///|
fn persist_with_toast(
  model : TodoModel,
  items : Array[TodoItem],
  toast_msg : String,
) -> @core.UpdateResult[TodoModel, TodoEvent] {
  let seq = model.toast_seq + 1
  let next_model = {
    ..model,
    items,
    toast: Some(toast_msg),
    toast_seq: seq,
    storage_error: None,
  }
  @core.with_effects(next_model, [
    @core.effect_storage_set(
      storage_key,
      encode_items(items),
      on_result=Some(handle_storage_set_result),
    ),
    @core.effect_debounce("toast", 2500, fn() { Some(DismissToast(seq)) }),
  ])
}

///|
pub fn todo_update(
  event : TodoEvent,
  model : TodoModel,
) -> @core.UpdateResult[TodoModel, TodoEvent] {
  match event {
    EditDraft(text) => @core.pure({ ..model, draft: text, })
    Add => {
      let title = model.draft.trim().to_owned()
      if title == "" {
        return @core.pure(model)
      }
      let items = model.items.copy()
      items.push({ id: model.next_id, title, done: false, })
      let next_model = { ..model, draft: "", next_id: model.next_id + 1, }
      persist_with_toast(next_model, items, "Added \"" + title + "\"")
    }
    Toggle(id) => {
      let mut found = false
      let mut now_done = false
      let items = model.items.map(fn(item) {
        if item.id == id {
          found = true
          now_done = !item.done
          { ..item, done: !item.done, }
        } else {
          item
        }
      })
      if !found {
        return @core.pure(model)
      }
      let label = if now_done { "Completed task" } else { "Reopened task" }
      persist_with_toast(model, items, label)
    }
    Delete(id) => {
      let items = model.items.filter(fn(item) { item.id != id })
      if items.length() == model.items.length() {
        return @core.pure(model)
      }
      persist_with_toast(model, items, "Deleted task")
    }
    ClearCompleted => {
      let items = model.items.filter(fn(item) { !item.done })
      let cleared = model.items.length() - items.length()
      if cleared == 0 {
        return @core.pure(model)
      }
      persist_with_toast(
        model,
        items,
        "Cleared " + cleared.to_string() + " completed",
      )
    }
    SetFilter(filter) => @core.pure({ ..model, filter, })
    Hydrated(maybe_raw) =>
      match maybe_raw {
        Some(raw) =>
          match decode_items(raw) {
            Some(items) =>
              @core.pure({
                ..model,
                items,
                next_id: max_next_id(items),
                hydrated: true,
              })
            None => @core.pure({ ..model, hydrated: true, })
          }
        None => @core.pure({ ..model, hydrated: true, })
      }
    StorageFailed(err) => {
      let seq = model.toast_seq + 1
      @core.with_effect(
        {
          ..model,
          hydrated: true,
          storage_error: Some(err),
          toast: Some("Storage error: " + err),
          toast_seq: seq,
        },
        @core.effect_debounce("toast", 2500, fn() { Some(DismissToast(seq)) }),
      )
    }
    DismissToast(seq) =>
      if seq == model.toast_seq {
        @core.pure({ ..model, toast: None, })
      } else {
        @core.pure(model)
      }
  }
}

///|
fn filter_name(filter : Filter) -> String {
  match filter {
    All => "all"
    Active => "active"
    Done => "done"
  }
}

///|
pub fn todo_view_model(model : TodoModel, env : @core.Environment) -> Json {
  let visible = model.items.filter(fn(item) {
    match model.filter {
      All => true
      Active => !item.done
      Done => item.done
    }
  })
  let mut active_count = 0
  let mut done_count = 0
  for item in model.items {
    if item.done {
      done_count = done_count + 1
    } else {
      active_count = active_count + 1
    }
  }
  let empty_message = if visible.length() > 0 {
    ""
  } else {
    match model.filter {
      All => "Nothing here — add your first task below"
      Active => "All done — nothing left to do"
      Done => "Nothing completed yet"
    }
  }
  let toast_json = match model.toast {
    Some(msg) => Json::string(msg)
    None => Json::null()
  }
  Json::object({
    "items": Json::array(
      visible.map(fn(item) {
        Json::object({
          "id": Json::number(item.id.to_double()),
          "title": Json::string(item.title),
          "done": Json::boolean(item.done),
        })
      }),
    ),
    "draft": Json::string(model.draft),
    "can_add": Json::boolean(model.draft.trim() != ""),
    "filter": Json::string(filter_name(model.filter)),
    "counts": Json::object({
      "all": Json::number(model.items.length().to_double()),
      "active": Json::number(active_count.to_double()),
      "done": Json::number(done_count.to_double()),
    }),
    "can_clear_completed": Json::boolean(done_count > 0),
    "empty_message": Json::string(empty_message),
    "toast": toast_json,
    "hydrated": Json::boolean(model.hydrated),
    "compact": Json::boolean(env.is_compact()),
  })
}

///|
pub fn todo_decode_event(json : Json) -> Result[TodoEvent, String] {
  guard json is Object(obj) else { return Err("event must be a JSON object") }
  let event_type = match obj.get("type") {
    Some(String(s)) => s
    _ => return Err("missing event type")
  }
  match event_type {
    "edit_draft" =>
      match obj.get("text") {
        Some(String(text)) => Ok(EditDraft(text))
        _ => Err("edit_draft requires string text")
      }
    "add" => Ok(Add)
    "toggle" =>
      match obj.get("id") {
        Some(Number(n, ..)) => Ok(Toggle(n.to_int()))
        _ => Err("toggle requires numeric id")
      }
    "delete" =>
      match obj.get("id") {
        Some(Number(n, ..)) => Ok(Delete(n.to_int()))
        _ => Err("delete requires numeric id")
      }
    "clear_completed" => Ok(ClearCompleted)
    "set_filter" =>
      match obj.get("filter") {
        Some(String("all")) => Ok(SetFilter(All))
        Some(String("active")) => Ok(SetFilter(Active))
        Some(String("done")) => Ok(SetFilter(Done))
        _ => Err("set_filter requires all|active|done")
      }
    other => Err("unknown todo event: " + other)
  }
}

///|
pub fn spec() -> @core.AppSpec[TodoModel, TodoEvent] {
  @core.AppSpec::new(
    init=todo_init,
    update=todo_update,
    view_model=todo_view_model,
    decode_event=todo_decode_event,
  )
}

///|
pub fn register() -> Unit {
  ignore(@bridge.register(spec()))
}

///|
pub extend Filter with Eq::{equal, not_equal}

///|
pub extend TodoItem with Eq::{equal, not_equal}
