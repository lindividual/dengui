///|
test "studio emits $values patches on continuous slider drags" {
  let rt = @studio.runtime()
  let initial = rt.host_step(Snapshot)
  assert_true(initial.contains("\"sections\""))
  let step1 = rt.host_step(
    Dispatch(
      "{\"$dengui_input\":{\"id\":\"gain\",\"kind\":\"slider\",\"value\":72.0}}",
    ),
  )
  assert_true(step1.contains("\"$values\":"))
  assert_true(!step1.contains("\"sections\":"))
  assert_true(step1.contains("\"gain\":72"))
}

///|
test "studio tabs, sheet, and slider edit work through headless driver" {
  guard @driver.Driver::new(@studio.runtime()) is Ok(driver) else {
    fail("driver init failed")
  }
  let state0 = driver.command({ "cmd": "state" })
  assert_true(state0 is { "rev": _, .. })
  let edit = driver.command({ "cmd": "edit", "id": "gain", "value": 80, "rev": 1 })
  assert_true(edit is { "ok": true, .. })
  let content = driver.command({ "cmd": "content" })
  assert_true(content is { "title": { "text": "Studio · 80%", .. }, .. })

  // Applying a preset triggers a toast without breaking subsequent slider $values patches.
  let rt = @studio.runtime()
  ignore(rt.host_step(Snapshot))
  let preset_step = rt.host_step(
    Dispatch("{\"event\":[\"ApplyProfile\",\"Turbo\",92.0,24,true]}"),
  )
  assert_true(preset_step.contains("\"$toast\":"))
  let drag_after = rt.host_step(
    Dispatch(
      "{\"$dengui_input\":{\"id\":\"gain\",\"kind\":\"slider\",\"value\":64.0}}",
    ),
  )
  assert_true(drag_after.contains("\"$values\":"))
  assert_true(drag_after.contains("\"gain\":64"))
}

///|
test "studio search bar filters channels, shortcuts focus and refresh, and sliders keep $values" {
  let rt = @studio.runtime()
  let snap0 = rt.host_step(Snapshot)
  assert_true(snap0.contains("\"search\":"))
  assert_true(snap0.contains("\"shortcuts\":"))
  assert_true(snap0.contains("\"ch-16\""))

  // Shortcut FocusSearch sets focus.seq == 1 for channel-search.
  let focus1 = rt.host_step(Dispatch("{\"event\":\"FocusSearch\"}"))
  assert_true(focus1.contains("\"$focus\":{\"id\":\"channel-search\",\"seq\":1}"))

  // Editing channel-search filters the telemetry list to channel 12.
  let filtered = rt.host_step(
    Dispatch(
      "{\"$dengui_input\":{\"id\":\"channel-search\",\"kind\":\"text\",\"value\":\"12\"}}",
    ),
  )
  assert_true(filtered.contains("\"ch-12\""))
  assert_true(!filtered.contains("\"ch-8\""))

  // Submitting search emits a match count toast.
  let submit = rt.host_step(Dispatch("{\"event\":\"SubmitSearch\"}"))
  assert_true(submit.contains("Matched 1/16 channels"))

  // Refresh shortcut increments counter & triggers toast without breaking slider $values patching.
  let refreshed = rt.host_step(Dispatch("{\"event\":\"Refresh\"}"))
  assert_true(refreshed.contains("Refreshed telemetry (#1)"))
  let drag = rt.host_step(
    Dispatch(
      "{\"$dengui_input\":{\"id\":\"gain\",\"kind\":\"slider\",\"value\":85.0}}",
    ),
  )
  assert_true(drag.contains("\"$values\":"))
  assert_true(drag.contains("\"gain\":85"))
}
