///|
test "hybrid_wave isolates high-frequency wave slice updates and preserves $values patching" {
  let rt = @hybrid_wave.runtime()
  let snap = rt.host_step(Snapshot)
  assert_true(snap.contains("\"kind\":\"custom\""))
  assert_true(snap.contains("\"id\":\"oscilloscope\""))
  assert_true(snap.contains("\"slice\":\"wave\""))

  // Scrubbing phase from native canvas ONLY updates the "wave" slice, leaving "main" untouched!
  let phase_step = rt.host_step(Dispatch("{\"event\":[\"SetPhase\",1.57]}"))
  assert_true(phase_step.contains("\"wave\""))
  assert_true(!phase_step.contains("\"main\""))

  // Moving semantic freq slider emits a compact $values delta on "main" AND updates "wave".
  let freq_step = rt.host_step(
    Dispatch(
      "{\"$dengui_input\":{\"id\":\"freq\",\"kind\":\"slider\",\"value\":6.0}}",
    ),
  )
  assert_true(freq_step.contains("\"$values\":"))
  assert_true(freq_step.contains("\"freq\":6"))
  assert_true(freq_step.contains("\"wave\""))
}

///|
test "hybrid_wave headless driver controls semantic items without native canvas" {
  guard @driver.Driver::new(@hybrid_wave.runtime()) is Ok(driver) else {
    fail("driver init failed")
  }
  let r1 = driver.command({ "cmd": "activate", "id": "kind", "option": "square", "rev": 1 })
  assert_true(r1 is { "ok": true, .. }, msg=r1.stringify())
  guard r1 is { "rev": rev_num, .. } else { fail("missing rev") }
  let r2 = driver.command({ "cmd": "activate", "id": "sc-reset", "rev": rev_num })
  assert_true(r2 is { "ok": true, .. }, msg=r2.stringify())
  let inspect = driver.command({ "cmd": "inspect" })
  assert_true(
    inspect is { "screen": "hybrid-wave", .. },
    msg=inspect.stringify(),
  )
}
