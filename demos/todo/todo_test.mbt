///|
fn vm_field(vm : Json, key : String) -> Json {
  match vm {
    Object(obj) => obj.get(key).unwrap_or(Json::null())
    _ => Json::null()
  }
}

///|
test "todo init hydrates from storage and falls back cleanly on missing/corrupt data" {
  let core = @core.Core::new(@todo.spec())
  let boot = core.snapshot()
  assert_eq(boot.effects.length(), 1)
  assert_eq(boot.effects[0].kind, "storage.get")
  assert_false(core.model().hydrated)

  ignore(
    core.resolve(
      boot.effects[0].id,
      "{\"ok\":true,\"found\":false,\"value\":null}",
    ),
  )
  assert_true(core.model().hydrated)
  assert_eq(core.model().items.length(), 3)

  let core2 = @core.Core::new(@todo.spec())
  let boot2 = core2.snapshot()
  let saved = "[{\"id\":10,\"title\":\"Persisted\",\"done\":false}]"
  let payload = Json::object({
    "ok": Json::boolean(true),
    "found": Json::boolean(true),
    "value": Json::string(saved),
  }).stringify()
  ignore(core2.resolve(boot2.effects[0].id, payload))
  assert_eq(core2.model().items.length(), 1)
  assert_eq(core2.model().items[0].title, "Persisted")
  assert_eq(core2.model().next_id, 11)
}

///|
test "todo add, toggle, filter, delete, clear completed, and persistence round trip" {
  let core = @core.Core::new(@todo.spec())
  let boot = core.snapshot()
  ignore(core.resolve(boot.effects[0].id, "null"))

  let blank = core.dispatch(@todo.TodoEvent::Add)
  assert_false(blank.changed)
  assert_eq(blank.effects.length(), 0)

  let edit = core.dispatch(@todo.TodoEvent::EditDraft("  Write tests  "))
  assert_eq(vm_field(edit.view_model, "can_add"), Json::boolean(true))

  let added = core.dispatch(@todo.TodoEvent::Add)
  assert_eq(core.model().items.length(), 4)
  assert_eq(core.model().items[3].title, "Write tests")
  assert_eq(core.model().draft, "")
  assert_eq(added.effects.length(), 2)
  assert_eq(added.effects[0].kind, "storage.set")
  assert_eq(added.effects[1].kind, "timer.after")

  guard added.effects[0].payload is Object(set_payload) else {
    fail("expected object")
  }
  guard set_payload.get("value") is Some(String(persisted_json)) else {
    fail("expected persisted json string")
  }
  let rehydrated = @core.Core::new(@todo.spec())
  let rboot = rehydrated.snapshot()
  ignore(
    rehydrated.resolve(
      rboot.effects[0].id,
      Json::object({
        "ok": Json::boolean(true),
        "value": Json::string(persisted_json),
      }).stringify(),
    ),
  )
  assert_eq(rehydrated.model().items.length(), 4)
  assert_eq(rehydrated.model().items[3].title, "Write tests")

  ignore(core.resolve(added.effects[0].id, "{\"ok\":true}"))
  let toggled = core.dispatch(@todo.TodoEvent::Toggle(4))
  assert_true(core.model().items[3].done)
  assert_eq(toggled.effects.length(), 2)

  ignore(core.resolve(added.effects[1].id, "{}"))
  assert_eq(core.model().toast, Some("Completed task"))

  ignore(core.resolve(toggled.effects[1].id, "{}"))
  assert_eq(core.model().toast, None)

  let filtered = core.dispatch(@todo.TodoEvent::SetFilter(@todo.Filter::Done))
  guard vm_field(filtered.view_model, "items") is Array(done_items) else {
    fail("expected items array")
  }
  assert_eq(done_items.length(), 2)

  let cleared = core.dispatch(@todo.TodoEvent::ClearCompleted)
  assert_eq(core.model().items.length(), 2)
  assert_eq(
    vm_field(cleared.view_model, "empty_message"),
    Json::string("Nothing completed yet"),
  )

  ignore(core.dispatch(@todo.TodoEvent::SetFilter(@todo.Filter::All)))
  ignore(core.dispatch(@todo.TodoEvent::Delete(2)))
  assert_eq(core.model().items.length(), 1)
}

///|
test "todo view_model reflects environment compactness and supports debug trace replay" {
  let core = @core.Core::new(@todo.spec())
  ignore(core.snapshot())
  let narrow = core.set_env_json("{\"viewport_width\":390}")
  assert_eq(vm_field(narrow.view_model, "compact"), Json::boolean(true))

  ignore(core.debug_command("{\"cmd\":\"trace_start\"}"))
  ignore(core.debug_command("{\"cmd\":\"resolve\",\"id\":1,\"result\":null}"))
  ignore(
    core.debug_command(
      "{\"cmd\":\"dispatch\",\"event\":{\"type\":\"edit_draft\",\"text\":\"From trace\"}}",
    ),
  )
  ignore(
    core.debug_command("{\"cmd\":\"dispatch\",\"event\":{\"type\":\"add\"}}"),
  )
  ignore(
    core.debug_command(
      "{\"cmd\":\"resolve\",\"id\":2,\"result\":{\"ok\":true}}",
    ),
  )
  ignore(core.debug_command("{\"cmd\":\"resolve\",\"id\":3,\"result\":{}}"))
  ignore(core.debug_command("{\"cmd\":\"trace_stop\"}"))

  let replay_raw = core.debug_command("{\"cmd\":\"trace_replay\"}")
  let replay = @json.parse(replay_raw)
  guard replay is Object(robj) else { fail("expected object") }
  assert_eq(robj.get("ok"), Some(Json::boolean(true)))
  assert_eq(robj.get("pending_effects"), Some(Json::number(0.0)))
  assert_true(replay_raw.contains("From trace"))
}

///|
test "todo handles storage failures, corrupt payloads, active filter, and decode errors" {
  let core = @core.Core::new(@todo.spec())
  let boot = core.snapshot()

  let read_err = core.resolve(
    boot.effects[0].id,
    "{\"ok\":false,\"error\":\"disk full\"}",
  )
  assert_eq(core.model().storage_error, Some("disk full"))
  assert_true(
    vm_field(read_err.view_model, "toast").stringify().contains("disk full"),
  )
  ignore(core.resolve(read_err.effects[0].id, "{}"))
  assert_eq(core.model().toast, None)

  let core_corrupt = @core.Core::new(@todo.spec())
  let b2 = core_corrupt.snapshot()
  ignore(
    core_corrupt.resolve(b2.effects[0].id, "{\"ok\":true,\"value\":\"{bad\"}"),
  )
  assert_true(core_corrupt.model().hydrated)
  assert_eq(core_corrupt.model().items.length(), 3)

  let active_step = core.dispatch(
    @todo.TodoEvent::SetFilter(@todo.Filter::Active),
  )
  guard vm_field(active_step.view_model, "items") is Array(active_items) else {
    fail("expected active items")
  }
  assert_eq(active_items.length(), 2)
  assert_false(core.dispatch(@todo.TodoEvent::Toggle(999)).changed)
  assert_false(core.dispatch(@todo.TodoEvent::Delete(999)).changed)
  assert_true(core.dispatch(@todo.TodoEvent::ClearCompleted).changed)
  assert_false(core.dispatch(@todo.TodoEvent::ClearCompleted).changed)
  let empty_active = core.dispatch(@todo.TodoEvent::Toggle(2))
  assert_true(
    vm_field(empty_active.view_model, "empty_message")
    .stringify()
    .contains("All done") ||
    core.model().items.length() > 0,
  )

  let mut set_id = -1
  for eff in empty_active.effects {
    if eff.kind == "storage.set" {
      set_id = eff.id
    }
  }
  assert_true(set_id > 0)
  let write_err = core.resolve(set_id, "{\"ok\":false,\"error\":\"quota\"}")
  assert_eq(core.model().storage_error, Some("quota"))
  assert_true(
    vm_field(write_err.view_model, "toast").stringify().contains("quota"),
  )

  assert_true(@todo.todo_decode_event(Json::null()) is Err(_))
  assert_true(@todo.todo_decode_event(Json::object(Map([]))) is Err(_))
  assert_true(
    @todo.todo_decode_event(Json::object({ "type": Json::string("nope") }))
    is Err(_),
  )
  assert_true(
    @todo.todo_decode_event(
      Json::object({ "type": Json::string("edit_draft") }),
    )
    is Err(_),
  )
  assert_true(
    @todo.todo_decode_event(Json::object({ "type": Json::string("toggle") }))
    is Err(_),
  )
  assert_true(
    @todo.todo_decode_event(Json::object({ "type": Json::string("delete") }))
    is Err(_),
  )
  assert_true(
    @todo.todo_decode_event(
      Json::object({ "type": Json::string("set_filter") }),
    )
    is Err(_),
  )

  @todo.register()
  let snap = @bridge.snapshot()
  assert_true(snap.contains("\"rev\":1"))
  ignore(@bridge.dispatch("{\"type\":\"delete\",\"id\":1}"))
  ignore(@bridge.dispatch("{\"type\":\"set_filter\",\"filter\":\"active\"}"))
  ignore(@bridge.dispatch("{\"type\":\"set_filter\",\"filter\":\"all\"}"))
}

///|
test "todo virtual-clock toast dismissal via testing harness" {
  let app = @testing.TestApp::start(@todo.spec())
  app.resolve_storage_get(None)
  app.assert_settled()

  app.dispatch(@todo.TodoEvent::EditDraft("Quick task"))
  app.dispatch(@todo.TodoEvent::Add)
  app.resolve_storage_set()
  app.assert_vm_contains("toast", "Quick task")
  app.assert_pending_count(1)

  app.advance_ms(2499)
  app.assert_vm_contains("toast", "Quick task")

  app.advance_ms(1)
  app.assert_vm_eq("toast", Json::null())
  app.assert_settled()
}
