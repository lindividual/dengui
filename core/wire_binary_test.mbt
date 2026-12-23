///|
priv struct BinModel {
  count : Int32
  show_banner : Bool
  note : String
}

///|
priv enum BinEvent {
  Inc
  ToggleBanner
  Ask
  Got(Int32)
}

///|
fn bin_spec() -> @core.AppSpec[BinModel, BinEvent] {
  @core.AppSpec::new(
    init=fn() { @core.pure({ count: 0, show_banner: true, note: "hi" }) },
    update=fn(ev, m) {
      match ev {
        Inc => @core.pure({ ..m, count: m.count + 1 })
        ToggleBanner => @core.pure({ ..m, show_banner: !m.show_banner })
        Ask =>
          @core.with_effect(
            m,
            @core.effect_storage_get("k", fn(v) {
              match v {
                Number(n, ..) => Some(Got(n.to_int()))
                _ => None
              }
            }),
          )
        Got(n) => @core.pure({ ..m, count: n })
      }
    },
    view_model=fn(m, _) {
      Json::object({
        "count": Json::number(m.count.to_double()),
        "note": Json::string(m.note),
      })
    },
    decode_event=fn(j) {
      match j {
        { "event": "inc", .. } => Ok(Inc)
        { "event": "toggle_banner", .. } => Ok(ToggleBanner)
        { "event": "ask", .. } => Ok(Ask)
        _ => Err("unknown event")
      }
    },
    subscriptions=fn(m, _) {
      if m.show_banner {
        [@core.sub_interval("tick", 1000, fn(_) { None })]
      } else {
        []
      }
    },
  )
}

///|
test "host_step_binary round-trips snapshot, dispatch, removed slice, effects, subs, and error" {
  let core = @core.Core::with_slices(bin_spec(), {
    "count": @core.Slice::select(fn(m, _) { m.count }, fn(v) { Json(v) }),
    "banner": @core.Slice::select(
      fn(m, _) {
        if m.show_banner {
          Some("live")
        } else {
          None
        }
      },
      fn(s) {
        match s {
          Some(v) => Json(v)
          None => Json::null()
        }
      },
    ),
  })
  let snap_bytes = core.host_step_binary(Snapshot)
  guard @core.decode_step_binary(snap_bytes) is Ok(snap) else {
    fail("expected valid snapshot DGW1")
  }
  assert_true(snap.ok)
  assert_eq(snap.error, None)
  assert_eq(snap.rev, 1)
  assert_true(snap.changed)
  assert_eq(snap.active_subscriptions, 1)
  assert_eq(snap.sub_ops.length(), 1)
  assert_true(snap.view_model is Some(_))
  assert_eq(snap.slices.length(), 2)

  let inc_bytes = core.host_step_binary(Dispatch("{\"event\":\"inc\"}"))
  guard @core.decode_step_binary(inc_bytes) is Ok(inc) else {
    fail("expected valid inc DGW1")
  }
  assert_true(inc.ok)
  assert_eq(inc.rev, 2)
  assert_true(inc.changed)
  assert_eq(inc.changed_slices, ["count"])
  assert_eq(inc.slices.length(), 1)
  assert_eq(inc.slices[0].key, "count")
  assert_eq(@utf8.decode(inc.slices[0].payload), "1")

  let toggle_bytes = core.host_step_binary(
    Dispatch("{\"event\":\"toggle_banner\"}"),
  )
  guard @core.decode_step_binary(toggle_bytes) is Ok(tog) else {
    fail("expected valid toggle DGW1")
  }
  assert_true(tog.ok)
  assert_eq(tog.active_subscriptions, 0)
  assert_eq(tog.sub_ops.length(), 1)
  let mut saw_null = false
  for s in tog.slices {
    if s.key == "banner" && @utf8.decode(s.payload) == "null" {
      saw_null = true
    }
  }
  assert_true(saw_null)

  let ask_bytes = core.host_step_binary(Dispatch("{\"event\":\"ask\"}"))
  guard @core.decode_step_binary(ask_bytes) is Ok(ask) else {
    fail("expected valid ask DGW1")
  }
  assert_eq(ask.pending_effects, 1)
  assert_eq(ask.effects.length(), 1)

  let eff_json = @json.parse(@utf8.decode(ask.effects[0]))
  guard eff_json is { "id": Number(eid, ..), .. } else {
    fail("expected effect id")
  }
  let res_bytes = core.host_step_binary(Resolve(eid.to_int(), "99"))
  guard @core.decode_step_binary(res_bytes) is Ok(res) else {
    fail("expected valid resolve DGW1")
  }
  assert_eq(res.pending_effects, 0)
  assert_eq(res.slices[0].key, "count")
  assert_eq(@utf8.decode(res.slices[0].payload), "99")

  let env_bytes = core.host_step_binary(
    SetEnvironment("{\"viewport_width\":390}"),
  )
  guard @core.decode_step_binary(env_bytes) is Ok(env_step) else {
    fail("expected valid set_env DGW1")
  }
  assert_true(env_step.ok)

  let err_bytes = core.host_step_binary(Dispatch("{\"event\":\"nope\"}"))
  guard @core.decode_step_binary(err_bytes) is Ok(err_frame) else {
    fail("expected valid error DGW1")
  }
  assert_true(!err_frame.ok)
  assert_eq(err_frame.error, Some("unknown event"))
}

///|
test "read_rows_binary round-trips pages and errors" {
  let core = @core.Core::with_slices(bin_spec(), {
    "items": @core.Slice::rows(fn(m, _) { m.count }, count=fn(_) { 5 }, item=fn(
      base,
      i,
    ) {
      Json::object({ "id": Json(base + i), "label": Json("row-\{i}") })
    }),
  })
  ignore(core.host_step_binary(Snapshot))
  guard @core.decode_row_page_binary(
    core.read_rows_binary("items", offset=0, limit=2, generation=1),
  )
    is Ok(p1) else {
    fail("expected valid page 1")
  }
  assert_true(p1.ok)
  assert_eq(p1.rev, 1)
  assert_eq(p1.generation, 1)
  assert_eq(p1.offset, 0)
  assert_eq(p1.total, 5)
  assert_eq(p1.next_offset, Some(2))
  assert_eq(p1.items.length(), 2)
  assert_eq(@utf8.decode(p1.items[0]), "{\"id\":0,\"label\":\"row-0\"}")

  guard @core.decode_row_page_binary(
    core.read_rows_binary("items", offset=4, limit=2, generation=1),
  )
    is Ok(p_last) else {
    fail("expected valid last page")
  }
  assert_eq(p_last.next_offset, None)
  assert_eq(p_last.items.length(), 1)

  guard @core.decode_row_page_binary(
    core.read_rows_binary("items", offset=0, limit=2, generation=99),
  )
    is Ok(p_err) else {
    fail("expected valid error row frame")
  }
  assert_true(!p_err.ok)
  assert_true(p_err.error is Some(_))
}

///|
test "decode_step_binary rejects bad magic, wrong version, and truncated frames" {
  assert_true(@core.decode_step_binary(b"") is Err(_))
  assert_true(@core.decode_step_binary(b"NOPE\x01\x01\x02\x00") is Err(_))
  assert_true(@core.decode_step_binary(b"DGW1\x02\x01\x02\x00") is Err(_))
  assert_true(@core.decode_step_binary(b"DGW1\x01\x01\x02\x00\x01\x04\x00") is Err(_))
  assert_true(@core.decode_row_page_binary(b"DGW1\x01\x01\x02\x00") is Err(_))
}

///|
test "DGW1 golden conformance fixture matches encoder output" {
  let screen_json =
    #|{"id":"form-demo","title":{"kind":"literal","text":"Settings"},"title_mode":"large","sections":[{"id":"profile","items":[{"kind":"slider","id":"volume","title":{"kind":"literal","text":"Volume"},"value":25,"min":0,"max":100,"step":1,"label":{"kind":"literal","text":"25%"},"disabled":false}]}],"sheets":[]}
  let patch_json = "{\"$values\":{\"$title\":\"Updated\",\"volume\":80,\"volume.$label\":\"80%\"}}"
  let core = @core.Core::with_slices(
    @core.AppSpec::new(
      init=fn() { @core.pure(0) },
      update=fn(ev, m) {
        if ev == 1 {
          @core.with_effect(m + 1, @core.effect_storage_get("k", fn(_) { None }))
        } else {
          @core.pure(ev)
        }
      },
      view_model=fn(m, _) { Json::object({ "step": Json(m) }) },
      decode_event=fn(j) {
        match j {
          { "n": Number(n, ..), .. } => Ok(n.to_int())
          _ => Err("bad event")
        }
      },
    ),
    {
      "main": @core.Slice::select_with_wire(
        fn(m, _) { m },
        fn(m) {
          @json.parse(if m == 0 { screen_json } else { patch_json }) catch {
            _ => Json::null()
          }
        },
        fn(m) {
          if m == 0 {
            screen_json
          } else {
            patch_json
          }
        },
      ),
      "rows": @core.Slice::rows(fn(m, _) { m }, count=fn(_) { 3 }, item=fn(
        m,
        i,
      ) {
        Json::object({ "id": Json("r-\{i}"), "n": Json(m + i) })
      }),
    },
  )
  let snap_b64 = @base64.encode(core.host_step_binary(Snapshot))
  let patch_b64 = @base64.encode(core.host_step_binary(Dispatch("{\"n\":1}")))
  let err_b64 = @base64.encode(core.host_step_binary(Dispatch("{\"bad\":true}")))
  let page_b64 = @base64.encode(
    core.read_rows_binary("rows", offset=0, limit=2, generation=2),
  )
  let page_err_b64 = @base64.encode(
    core.read_rows_binary("rows", offset=0, limit=2, generation=99),
  )
  assert_true(snap_b64.length() > 0)
  assert_true(patch_b64.length() > 0)
  assert_true(err_b64.length() > 0)
  assert_true(page_b64.length() > 0)
  assert_true(page_err_b64.length() > 0)
  assert_eq(
    snap_b64,
    "REdXMQEBAwABBAAAAAEAAAACBAAAAAAAAAADBAAAAAAAAAAEBAAAAG1haW4EBAAAAHJvd3MFOAEAAAQAbWFpbnsiaWQiOiJmb3JtLWRlbW8iLCJ0aXRsZSI6eyJraW5kIjoibGl0ZXJhbCIsInRleHQiOiJTZXR0aW5ncyJ9LCJ0aXRsZV9tb2RlIjoibGFyZ2UiLCJzZWN0aW9ucyI6W3siaWQiOiJwcm9maWxlIiwiaXRlbXMiOlt7ImtpbmQiOiJzbGlkZXIiLCJpZCI6InZvbHVtZSIsInRpdGxlIjp7ImtpbmQiOiJsaXRlcmFsIiwidGV4dCI6IlZvbHVtZSJ9LCJ2YWx1ZSI6MjUsIm1pbiI6MCwibWF4IjoxMDAsInN0ZXAiOjEsImxhYmVsIjp7ImtpbmQiOiJsaXRlcmFsIiwidGV4dCI6IjI1JSJ9LCJkaXNhYmxlZCI6ZmFsc2V9XX1dLCJzaGVldHMiOltdfQUgAAAABAByb3dzeyJjb3VudCI6MywiZ2VuZXJhdGlvbiI6MX0JCgAAAHsic3RlcCI6MH0=",
  )
  assert_eq(
    patch_b64,
    "REdXMQEBAwABBAAAAAIAAAACBAAAAAEAAAADBAAAAAAAAAAEBAAAAG1haW4EBAAAAHJvd3MFSAAAAAQAbWFpbnsiJHZhbHVlcyI6eyIkdGl0bGUiOiJVcGRhdGVkIiwidm9sdW1lIjo4MCwidm9sdW1lLiRsYWJlbCI6IjgwJSJ9fQUgAAAABAByb3dzeyJjb3VudCI6MywiZ2VuZXJhdGlvbiI6Mn0GSQAAAHsiaWQiOjEsImtpbmQiOiJzdG9yYWdlLmdldCIsInBheWxvYWQiOnsia2V5IjoiayJ9LCJleHBlY3RzX3Jlc3VsdCI6dHJ1ZX0JCgAAAHsic3RlcCI6MX0=",
  )
  assert_eq(err_b64, "REdXMQEDAAAfCQAAAGJhZCBldmVudA==")
  assert_eq(
    page_b64,
    "REdXMQECAwAQFAAAAAIAAAACAAAAAAAAAAMAAAACAAAAERIAAAB7ImlkIjoici0wIiwibiI6MX0REgAAAHsiaWQiOiJyLTEiLCJuIjoyfQ==",
  )
  assert_eq(page_err_b64, "REdXMQEDAAAfFAAAAHN0YWxlIHJvdyBnZW5lcmF0aW9u")
}
