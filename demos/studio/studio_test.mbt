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
  assert_true(preset_step.contains("\"toast\":"))
  let drag_after = rt.host_step(
    Dispatch(
      "{\"$dengui_input\":{\"id\":\"gain\",\"kind\":\"slider\",\"value\":64.0}}",
    ),
  )
  assert_true(drag_after.contains("\"$values\":"))
  assert_true(drag_after.contains("\"gain\":64"))
}
