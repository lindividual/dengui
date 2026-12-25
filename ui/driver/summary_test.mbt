///|
test "driver summary, help, and privacy-preserving expect matchers" {
  let app = runtime()
  guard @driver.Driver::new(app) is Ok(d) else { fail("no screen") }

  let help = d.command({ "cmd": "help" })
  assert_true(
    help
    is {
      "ok": true,
      "commands": Array(_),
      "revision_required": Array(_),
      "matchers": Array(_),
      ..
    },
  )
  assert_true(help.stringify().contains("flush_capabilities"))
  assert_true(help.stringify().contains("$non_empty"))

  let summary = d.command({
    "cmd": "summary",
    "expect": {
      "screen": "edit",
      "title": { "text": { "$one_of": ["Phone", "Window"] } },
      "sections": { "$min_len": 1, "$max_len": 4 },
      "actions": { "$non_empty": true },
      "actions_total": { "$gte": 1, "$gt": 0, "$lte": 10, "$lt": 10 },
      "confirm": { "$exists": true },
      "missing_optional": { "$exists": false },
    },
  })
  assert_true(summary is { "ok": true, .. }, msg=summary.stringify())
  assert_false(summary.stringify().contains("initial field value"))

  let matched_str = d.command({
    "cmd": "control",
    "id": "label",
    "expect": {
      "value": {
        "$prefix": "initial",
        "$suffix": "value",
        "$contains": "field",
        "$len": 19,
      },
    },
  })
  assert_true(matched_str is { "ok": true, .. }, msg=matched_str.stringify())

  let failed_pred = d.command({
    "cmd": "control",
    "id": "label",
    "expect": { "value": { "$prefix": "secret_prefix_probe" } },
  })
  assert_true(
    failed_pred
    is {
      "ok": false,
      "mismatch": "/value",
      "mismatch_reason": "predicate_failed",
      ..
    },
  )
  assert_false(failed_pred.stringify().contains("initial field value"))
  assert_false(failed_pred.stringify().contains("secret_prefix_probe"))

  let missing_key = d.command({ "cmd": "state", "expect": { "nope": 1 } })
  assert_true(
    missing_key
    is {
      "ok": false,
      "mismatch": "/nope",
      "mismatch_reason": "missing_key",
      ..
    },
  )

  let bad_len = d.command({ "cmd": "content", "expect": { "items": [] } })
  assert_true(
    bad_len
    is {
      "ok": false,
      "mismatch": "/items",
      "mismatch_reason": "length_mismatch",
      ..
    },
  )

  let bad_val = d.command({ "cmd": "state", "expect": { "screen": "other" } })
  assert_true(
    bad_val
    is {
      "ok": false,
      "mismatch": "/screen",
      "mismatch_reason": "value_mismatch",
      ..
    },
  )
}
