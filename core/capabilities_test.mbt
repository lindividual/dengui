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
    assert_eq(
      err_res,
      Err(@core.CapabilityError::new(expected, "boom", retryable=true)),
    )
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
          "error": {
            "code": "unsupported",
            "message": "no keystore",
            "retryable": false,
          },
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
  assert_true(
    stream.payload
    is {
      "url": "https://example.com/stream",
      "method": "POST",
      "body": "{}",
      ..
    },
  )
  assert_eq(
    (stream.on_event)({
      "ok": true,
      "value": { "event": "message", "data": "hi" },
    }),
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
  assert_true(
    bio.payload is { "reason": "Unlock vault", "allow_fallback": false, .. },
  )
  match bio.on_result {
    Some(cb) =>
      assert_eq(
        cb({ "ok": true, "value": { "authenticated": true } }),
        Some(Ok(true)),
      )
    None => fail("expected biometrics callback")
  }

  let sh = @core.effect_share(text="hello", url="https://example.com", res => {
    Some(res)
  })
  assert_eq(sh.kind, "share.sheet")
  assert_true(
    sh.payload is { "text": "hello", "url": "https://example.com", .. },
  )
  match sh.on_result {
    Some(cb) =>
      assert_eq(cb({ "ok": true, "value": { "shared": true } }), Some(Ok(true)))
    None => fail("expected share callback")
  }

  let fp = @core.effect_file_picker_pick(
    mime_types="application/pdf",
    multiple=true,
    res => Some(res),
  )
  assert_eq(fp.kind, "file_picker.pick")
  assert_true(
    fp.payload is { "mime_types": "application/pdf", "multiple": true, .. },
  )

  let sched = @core.effect_notifications_schedule(
    "n1",
    "Reminder",
    body="Check in",
    delay_ms=5000,
    res => Some(res),
  )
  assert_eq(sched.kind, "notifications.schedule")
  assert_true(
    sched.payload is { "id": "n1", "title": "Reminder", "body": "Check in", .. },
  )

  let cancel = @core.effect_notifications_cancel("n1", res => Some(res))
  assert_eq(cancel.kind, "notifications.cancel")
  assert_true(cancel.payload is { "id": "n1", .. })
}

///|
test "generic capability wrappers, typed http stream, typed file picker, clipboard read, url open, and auth/iap builders" {
  let cap_eff = @core.effect_capability("custom.cap", { "x": 1 }, res => {
    Some(res)
  })
  assert_eq(cap_eff.kind, "custom.cap")
  match cap_eff.on_result {
    Some(cb) => {
      assert_eq(cb({ "ok": true, "value": { "y": 2 } }), Some(Ok({ "y": 2 })))
      assert_eq(
        cb({
          "ok": false,
          "error": { "code": "timeout", "message": "late", "retryable": true },
        }),
        Some(Err(@core.CapabilityError::new(Timeout, "late", retryable=true))),
      )
    }
    None => fail("expected capability callback")
  }

  let cap_sub = @core.sub_capability(
    "k",
    "custom.stream",
    Json::empty_object(),
    res => Some(res),
  )
  assert_eq(cap_sub.kind, "custom.stream")
  assert_eq(
    (cap_sub.on_event)({ "ok": true, "value": "tick" }),
    Some(Ok("tick")),
  )

  let typed_stream = @core.sub_http_stream_typed(
    "sse",
    "https://example.com/events",
    method_="POST",
    headers={ "X-Token": "abc" },
    body="{}",
    res => Some(res),
  )
  assert_eq(typed_stream.kind, "http.stream")
  assert_eq(
    (typed_stream.on_event)({
      "ok": true,
      "value": { "event": "delta", "data": "hello", "id": "42" },
    }),
    Some(
      Ok(
        @core.HttpStreamEvent::Message(
          event="delta",
          data="hello",
          id=Some("42"),
        ),
      ),
    ),
  )
  assert_eq(
    (typed_stream.on_event)({ "ok": true, "value": { "data": "plain" } }),
    Some(
      Ok(@core.HttpStreamEvent::Message(event="message", data="plain", id=None)),
    ),
  )
  assert_eq(
    (typed_stream.on_event)({ "ok": true, "value": { "done": true } }),
    Some(Ok(@core.HttpStreamEvent::Done)),
  )
  assert_true(
    (typed_stream.on_event)({ "ok": true, "value": { "bad": true } })
    is Some(Err({ code: InvalidInput, .. })),
  )
  assert_true(
    (typed_stream.on_event)({
      "ok": false,
      "error": { "code": "cancelled", "message": "stop", "retryable": false },
    })
    is Some(Err({ code: Cancelled, .. })),
  )

  let fp_typed = @core.effect_file_picker_pick_typed(
    mime_types="image/*",
    multiple=true,
    res => Some(res),
  )
  assert_eq(fp_typed.kind, "file_picker.pick")
  match fp_typed.on_result {
    Some(cb) => {
      assert_eq(
        cb({
          "ok": true,
          "value": {
            "files": [
              {
                "name": "photo.png",
                "uri": "file:///photo.png",
                "mime_type": "image/png",
                "size_bytes": 1024,
              },
            ],
          },
        }),
        Some(
          Ok([
            {
              name: "photo.png",
              uri: "file:///photo.png",
              mime_type: Some("image/png"),
              size_bytes: Some(1024L),
            },
          ]),
        ),
      )
      assert_true(
        cb({ "ok": true, "value": { "files": ["bad"] } })
        is Some(Err({ code: InvalidInput, .. })),
      )
      assert_true(
        cb({ "ok": true, "value": {} }) is Some(Err({ code: InvalidInput, .. })),
      )
    }
    None => fail("expected file picker callback")
  }

  let clip_read = @core.effect_clipboard_read(res => Some(res))
  assert_eq(clip_read.kind, "clipboard.read")
  match clip_read.on_result {
    Some(cb) => {
      assert_eq(
        cb({ "ok": true, "value": { "found": true, "text": "hi" } }),
        Some(Ok(Some("hi"))),
      )
      assert_eq(cb({ "ok": true, "value": { "found": false } }), Some(Ok(None)))
      assert_eq(
        cb({ "ok": true, "value": { "text": "alt" } }),
        Some(Ok(Some("alt"))),
      )
      assert_eq(cb({ "ok": true, "value": null }), Some(Ok(None)))
      assert_true(
        cb({ "ok": true, "value": { "weird": 1 } })
        is Some(Err({ code: InvalidInput, .. })),
      )
    }
    None => fail("expected clipboard read callback")
  }

  let open_url = @core.effect_open_url("https://example.com", res => Some(res))
  assert_eq(open_url.kind, "url.open")
  assert_true(open_url.payload is { "url": "https://example.com", .. })
  match open_url.on_result {
    Some(cb) => {
      assert_eq(cb({ "ok": true, "value": { "opened": true } }), Some(Ok(true)))
      assert_eq(
        cb({ "ok": true, "value": { "opened": false } }),
        Some(Ok(false)),
      )
      assert_eq(cb({ "ok": true, "value": {} }), Some(Ok(true)))
    }
    None => fail("expected open url callback")
  }

  let apple = @core.effect_apple_sign_in(res => Some(res))
  assert_eq(apple.kind, "auth.apple_signin")
  let google = @core.effect_google_sign_in(res => Some(res))
  assert_eq(google.kind, "auth.google_signin")
  let photo = @core.effect_photo_pick(res => Some(res))
  assert_eq(photo.kind, "photos.pick")
  let iap = @core.effect_iap_purchase("pro_yearly", res => Some(res))
  assert_eq(iap.kind, "iap.purchase")
  assert_true(iap.payload is { "product_id": "pro_yearly", .. })
}
