///|
test "typed keys isolate siblings, support nested reset and preserve unrelated platform facts" {
  let key = @core.EnvironmentKey::new("fallback")
  let other = @core.EnvironmentKey::new("fallback")
  let count = @core.EnvironmentKey::new(0)
  let root = @core.parse_environment("{\"locale\":\"fr\"}")
  let parent = root.setting(key, "first").setting(count, 1)
  let child = parent.scoped(key, "nearest", e => {
    assert_eq(e.locale, "fr")
    assert_eq(e.get(count), 1)
    assert_eq(e.get(other), "fallback")
    assert_eq(e.get(key), "nearest")
    e.setting(count, 2)
  })
  assert_eq(child.get(count), 2)
  assert_eq(parent.get(key), "first")
  assert_eq(parent.get(count), 1)
  assert_eq(root.get(key), "fallback")
  assert_eq(child.removing(key).get(key), "fallback")
  assert_eq(parent, root.setting(count, 1).setting(key, "first"))
  assert_eq(root, parent.setting(key, "fallback").removing(count))
  assert_true(parent != parent.setting(key, "second"))
  assert_eq(parent.to_json_value(), root.to_json_value())
}

///|
test "local services can be functions, read recursively, and have independent lifetimes" {
  let fn_key = @core.EnvironmentKey::service((n : Int32) => n)
  let opt = @core.EnvironmentKey::new(Some("default"))
  let root = @core.Environment::default()
  let one = root.setting(fn_key, n => n + 1)
  let two = one.setting(fn_key, n => one.get(fn_key)(n) + 1)
  assert_eq(root.get(fn_key)(2), 2)
  assert_eq(one.get(fn_key)(2), 3)
  assert_eq(two.get(fn_key)(2), 4)
  assert_true(one != two)
  let scoped = one.setting(opt, None)
  assert_eq(scoped.get(opt), None)
  assert_eq(scoped.removing(opt), one)
  assert_eq(scoped.get(fn_key)(1), 2)
  assert_eq(one.removing(fn_key), root)
}

///|
test "platform JSON preserves app bindings, local replay retains them, export never serializes them" {
  let key = @core.EnvironmentKey::new("plain")
  let spec : @core.AppSpec[String, String] = @core.AppSpec::new(
    init=() => @core.pure(""),
    update=(ev, _) => @core.pure(ev),
    view_model=(_, env) => Json(env.get(key) + env.locale),
    decode_event=_ => Err("unused"),
  )
  let app = @core.Core::new(spec)
  ignore(app.snapshot())
  ignore(app.debug_command("{\"cmd\":\"trace_start\"}"))
  let a = app.environment().setting(key, "hello")
  assert_true(app.set_env(a).changed)
  assert_false(app.set_env(a.setting(key, "hello")).changed)
  assert_true(
    app.set_env_json("{\"locale\":\"de\",\"values\":{},\"hello\":false}").changed,
  )
  assert_eq(app.view_model(), Json("hellode"))
  assert_eq(app.environment().get(key), "hello")
  assert_eq(@core.Core::new(spec).environment().get(key), "plain")
  ignore(app.debug_command("{\"cmd\":\"trace_stop\"}"))
  assert_true(
    app.debug_command("{\"cmd\":\"trace_export\"}").contains("local replay"),
  )
  let result = parse_obj(app.debug_command("{\"cmd\":\"trace_replay\"}"))
  assert_eq(result["verified"], Json(true))
  ignore(app.debug_command("{\"cmd\":\"trace_start\"}"))
  ignore(app.set_env(app.environment().removing(key)))
  assert_eq(app.view_model(), Json("plainde"))
  assert_true(
    app.debug_command("{\"cmd\":\"trace_export\"}").contains("local replay"),
  )
  assert_eq(
    parse_obj(app.debug_command("{\"cmd\":\"trace_replay\"}"))["verified"],
    Json(true),
  )
}
