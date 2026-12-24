///|
test "parse_capability_result handles ok envelope and all 7 standard error codes" {
  let ok_res = @core.parse_capability_result({
    "ok": true,
    "value": { "found": true, "value": "tok_123" },
  })
  assert_true(ok_res is Ok({ "found": true, "value": "tok_123", .. }))

  let codes : Array[(String, @core.CapabilityErrorCode)] = [
    ("unsupported", Unsupported),
    ("permission_denied", PermissionDenied),
    ("cancelled", Cancelled),
    ("unavailable", Unavailable),
    ("timeout", Timeout),
    ("invalid_input", InvalidInput),
    ("io_error", IoError),
  ]
  for pair in codes {
    let (wire, expected) = pair
    assert_eq(expected.as_wire(), wire)
    assert_eq(@core.CapabilityErrorCode::from_wire(wire), expected)
    let err_res = @core.parse_capability_result({
      "ok": false,
      "error": { "code": wire, "message": "boom", "retryable": true },
    })
    assert_eq(err_res, Err(@core.CapabilityError::new(expected, "boom", retryable=true)))
  }
}

///|
test "secure_storage, permission, and http.stream builders emit canonical v1 payloads" {
  let get_eff = @core.effect_secure_storage_get("auth_token", res => Some(res))
  assert_eq(get_eff.kind, "secure_storage.get")
  assert_true(get_eff.payload is { "key": "auth_token", .. })
  match get_eff.on_result {
    Some(cb) => {
      assert_eq(
        cb({ "ok": true, "value": { "found": true, "value": "secret" } }),
        Some(Ok(Some("secret"))),
      )
      assert_eq(
        cb({ "ok": true, "value": { "found": false, "value": null } }),
        Some(Ok(None)),
      )
      assert_eq(
        cb({
          "ok": false,
          "error": { "code": "unsupported", "message": "no keystore", "retryable": false },
        }),
        Some(Err(@core.CapabilityError::new(Unsupported, "no keystore"))),
      )
    }
    None => fail("expected on_result callback")
  }

  let perm_eff = @core.effect_permission_request("camera", res => Some(res))
  assert_eq(perm_eff.kind, "permission.request")
  match perm_eff.on_result {
    Some(cb) =>
      assert_eq(
        cb({ "ok": true, "value": { "status": "granted" } }),
        Some(Ok(@core.PermissionStatus::Granted)),
      )
    None => fail("expected permission on_result callback")
  }

  let stream = @core.sub_http_stream(
    "chat-sse",
    "https://example.com/stream",
    method_="POST",
    body="{}",
    res => Some(res),
  )
  assert_eq(stream.kind, "http.stream")
  assert_eq(stream.key, "chat-sse")
  assert_true(stream.payload is { "url": "https://example.com/stream", "method": "POST", "body": "{}", .. })
  assert_eq(
    (stream.on_event)({ "ok": true, "value": { "event": "message", "data": "hi" } }),
    Some(Ok({ "event": "message", "data": "hi" })),
  )
}

///|
test "extended v1 capability builders encode payloads and parse envelopes" {
  let bio = @core.effect_biometrics_authenticate(
    "Unlock vault",
    allow_fallback=false,
    res => Some(res),
  )
  assert_eq(bio.kind, "biometrics.authenticate")
  assert_true(bio.payload is { "reason": "Unlock vault", "allow_fallback": false, .. })
  match bio.on_result {
    Some(cb) => assert_eq(cb({ "ok": true, "value": { "authenticated": true } }), Some(Ok(true)))
    None => fail("expected biometrics callback")
  }

  let sh = @core.effect_share(text="hello", url="https://example.com", res => Some(res))
  assert_eq(sh.kind, "share.sheet")
  assert_true(sh.payload is { "text": "hello", "url": "https://example.com", .. })
  match sh.on_result {
    Some(cb) => assert_eq(cb({ "ok": true, "value": { "shared": true } }), Some(Ok(true)))
    None => fail("expected share callback")
  }

  let fp = @core.effect_file_picker_pick(mime_types="application/pdf", multiple=true, res => Some(res))
  assert_eq(fp.kind, "file_picker.pick")
  assert_true(fp.payload is { "mime_types": "application/pdf", "multiple": true, .. })

  let sched = @core.effect_notifications_schedule("n1", "Reminder", body="Check in", delay_ms=5000, res => Some(res))
  assert_eq(sched.kind, "notifications.schedule")
  assert_true(sched.payload is { "id": "n1", "title": "Reminder", "body": "Check in", .. })

  let cancel = @core.effect_notifications_cancel("n1", res => Some(res))
  assert_eq(cancel.kind, "notifications.cancel")
  assert_true(cancel.payload is { "id": "n1", .. })
}
