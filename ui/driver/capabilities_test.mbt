///|
#derive(Eq)
priv struct CapTestModel {
  status : String
  secret : String
  caps : Array[String]
}

///|
fn cap_test_app() -> @core.Core[CapTestModel, Json] {
  @ui.app(
    init=() => @core.pure({ status: "idle", secret: "", caps: [], }),
    update=(event, model) => {
      match event {
        { "kind": "save_secret", .. } =>
          @core.with_effect(
            model,
            @core.effect_secure_storage_set("tok", "s3cr3t", res => {
              match res {
                Ok(_) => Some({ "kind": "set_status", "v": "saved" })
                Err(e) =>
                  Some({ "kind": "set_status", "v": Json(e.code.as_wire()) })
              }
            }),
          )
        { "kind": "load_secret", .. } =>
          @core.with_effect(
            model,
            @core.effect_secure_storage_get("tok", res => {
              match res {
                Ok(Some(v)) => Some({ "kind": "loaded", "v": Json(v) })
                Ok(None) => Some({ "kind": "set_status", "v": "missing" })
                Err(e) =>
                  Some({ "kind": "set_status", "v": Json(e.code.as_wire()) })
              }
            }),
          )
        { "kind": "remove_secret", .. } =>
          @core.with_effect(
            model,
            @core.effect_secure_storage_remove("tok", res => {
              match res {
                Ok(_) => Some({ "kind": "set_status", "v": "removed" })
                Err(e) =>
                  Some({ "kind": "set_status", "v": Json(e.code.as_wire()) })
              }
            }),
          )
        { "kind": "perm", .. } =>
          @core.with_effect(
            model,
            @core.effect_permission_request("camera", res => {
              match res {
                Ok(Granted) => Some({ "kind": "set_status", "v": "granted" })
                Ok(Denied) => Some({ "kind": "set_status", "v": "denied" })
                Ok(Restricted) =>
                  Some({ "kind": "set_status", "v": "restricted" })
                Ok(Undetermined) =>
                  Some({ "kind": "set_status", "v": "undetermined" })
                Err(e) =>
                  Some({ "kind": "set_status", "v": Json(e.code.as_wire()) })
              }
            }),
          )
        { "kind": "bio", .. } =>
          @core.with_effect(
            model,
            @core.effect_biometrics_authenticate("Unlock", res => {
              match res {
                Ok(true) => Some({ "kind": "set_status", "v": "bio_ok" })
                Ok(false) => Some({ "kind": "set_status", "v": "bio_no" })
                Err(e) =>
                  Some({ "kind": "set_status", "v": Json(e.code.as_wire()) })
              }
            }),
          )
        { "kind": "clip", .. } =>
          @core.with_effect(
            model,
            @core.effect_clipboard_read(res => {
              match res {
                Ok(Some(t)) =>
                  Some({ "kind": "set_status", "v": Json("clip:" + t) })
                Ok(None) => Some({ "kind": "set_status", "v": "clip_empty" })
                Err(e) =>
                  Some({ "kind": "set_status", "v": Json(e.code.as_wire()) })
              }
            }),
          )
        { "kind": "open", "url": String(url), .. } =>
          @core.with_effect(
            model,
            @core.effect_open_url(url, res => {
              match res {
                Ok(true) => Some({ "kind": "set_status", "v": "opened" })
                Ok(false) => Some({ "kind": "set_status", "v": "not_opened" })
                Err(e) =>
                  Some({ "kind": "set_status", "v": Json(e.code.as_wire()) })
              }
            }),
          )
        { "kind": "share_and_notify", .. } =>
          @core.with_effects(model, [
            @core.effect_share(text="hi", res => {
              match res {
                Ok(_) => Some({ "kind": "set_status", "v": "shared" })
                Err(e) =>
                  Some({ "kind": "set_status", "v": Json(e.code.as_wire()) })
              }
            }),
            @core.effect_notifications_schedule("n1", "Alert", delay_ms=500, res => {
              match res {
                Ok(_) => Some({ "kind": "set_status", "v": "notified" })
                Err(e) =>
                  Some({ "kind": "set_status", "v": Json(e.code.as_wire()) })
              }
            }),
            @core.effect_notifications_cancel("n1", res => {
              match res {
                Ok(_) => Some({ "kind": "set_status", "v": "notif_cancelled" })
                Err(e) =>
                  Some({ "kind": "set_status", "v": Json(e.code.as_wire()) })
              }
            }),
            @core.effect_file_picker_pick(multiple=true, _ => None),
          ])
        { "kind": "set_status", "v": String(v), .. } =>
          @core.pure({ ..model, status: v, })
        { "kind": "loaded", "v": String(v), .. } =>
          @core.pure({ ..model, status: "loaded", secret: v, })
        _ => @core.pure(model)
      }
    },
    subscriptions=(model, _) => {
      if model.status == "stream" {
        [
          @core.sub_http_stream(
            "s1",
            "https://example.com/sse",
            method_="POST",
            _ => None,
          ),
        ]
      } else {
        []
      }
    },
    view=(model, env) => {
      @ui.ui_page("caps", Literal(model.status), [
        @ui.stack([
          @ui.ui_section("actions", [
            @ui.ui_row(
              "cap_count",
              Literal(env.capabilities.length().to_string()),
            ),
            Button(
              @ui.ui_button(
                "save",
                Literal("Save"),
                @ui.ui_event(({ "kind": "save_secret" } : Json)),
              ),
            ),
            Button(
              @ui.ui_button(
                "load",
                Literal("Load"),
                @ui.ui_event(({ "kind": "load_secret" } : Json)),
              ),
            ),
            Button(
              @ui.ui_button(
                "remove",
                Literal("Remove"),
                @ui.ui_event(({ "kind": "remove_secret" } : Json)),
              ),
            ),
            Button(
              @ui.ui_button(
                "perm",
                Literal("Perm"),
                @ui.ui_event(({ "kind": "perm" } : Json)),
              ),
            ),
            Button(
              @ui.ui_button(
                "bio",
                Literal("Bio"),
                @ui.ui_event(({ "kind": "bio" } : Json)),
              ),
            ),
            Button(
              @ui.ui_button(
                "clip",
                Literal("Clip"),
                @ui.ui_event(({ "kind": "clip" } : Json)),
              ),
            ),
            Button(
              @ui.ui_button(
                "open_ok",
                Literal("Open"),
                @ui.ui_event(
                  ({ "kind": "open", "url": "https://example.com" } : Json),
                ),
              ),
            ),
            Button(
              @ui.ui_button(
                "open_bad",
                Literal("Bad"),
                @ui.ui_event(
                  ({ "kind": "open", "url": "javascript:alert(1)" } : Json),
                ),
              ),
            ),
            Button(
              @ui.ui_button(
                "combo",
                Literal("Combo"),
                @ui.ui_event(({ "kind": "share_and_notify" } : Json)),
              ),
            ),
            Button(
              @ui.ui_button(
                "stream",
                Literal("Stream"),
                @ui.ui_event(({ "kind": "set_status", "v": "stream" } : Json)),
              ),
            ),
          ]),
        ]),
      ])
    },
  )
}

///|
test "driver capability simulation, viewport capabilities, and restart persistence" {
  let app = cap_test_app()
  let report = @driver.run(
    app,
    [
      { "cmd": "activate", "rev": "current", "id": "save" },
      { "cmd": "flush_capabilities", "rev": "current" },
      { "cmd": "content", "expect": { "title": { "text": "saved" } } },
      { "cmd": "activate", "rev": "current", "id": "load" },
      { "cmd": "flush_capabilities", "rev": "current" },
      { "cmd": "content", "expect": { "title": { "text": "loaded" } } },
      { "cmd": "restart", "rev": "current" },
      { "cmd": "activate", "rev": "current", "id": "load" },
      { "cmd": "flush_capabilities", "rev": "current" },
      { "cmd": "content", "expect": { "title": { "text": "loaded" } } },
      { "cmd": "activate", "rev": "current", "id": "remove" },
      { "cmd": "flush_capabilities", "rev": "current" },
      { "cmd": "content", "expect": { "title": { "text": "removed" } } },
      {
        "cmd": "capabilities",
        "rev": "current",
        "permissions": { "camera": "granted" },
        "biometrics": "cancelled",
        "clipboard": "hello",
      },
      { "cmd": "activate", "rev": "current", "id": "perm" },
      { "cmd": "flush_capabilities", "rev": "current" },
      { "cmd": "content", "expect": { "title": { "text": "granted" } } },
      { "cmd": "activate", "rev": "current", "id": "bio" },
      { "cmd": "flush_capabilities", "rev": "current" },
      { "cmd": "content", "expect": { "title": { "text": "cancelled" } } },
      { "cmd": "activate", "rev": "current", "id": "clip" },
      { "cmd": "flush_capabilities", "rev": "current" },
      { "cmd": "content", "expect": { "title": { "text": "clip:hello" } } },
      { "cmd": "activate", "rev": "current", "id": "open_ok" },
      { "cmd": "flush_capabilities", "rev": "current" },
      { "cmd": "content", "expect": { "title": { "text": "opened" } } },
      { "cmd": "activate", "rev": "current", "id": "open_bad" },
      { "cmd": "flush_capabilities", "rev": "current" },
      { "cmd": "content", "expect": { "title": { "text": "invalid_input" } } },
      {
        "cmd": "viewport",
        "rev": "current",
        "width": 390,
        "capabilities": ["permission.request"],
      },
      { "cmd": "activate", "rev": "current", "id": "bio" },
      { "cmd": "flush_capabilities", "rev": "current" },
      { "cmd": "content", "expect": { "title": { "text": "unsupported" } } },
    ],
    restart=cap_test_app,
  )
  assert_true(report is { "ok": true, .. }, msg=report.stringify())
}

///|
test "driver enriched requests metadata and audit missing i18n keys" {
  let app = cap_test_app()
  let report = @driver.run(app, [
    { "cmd": "activate", "rev": "current", "id": "stream" },
    { "cmd": "activate", "rev": "current", "id": "perm" },
    { "cmd": "activate", "rev": "current", "id": "combo" },
    {
      "cmd": "requests",
      "expect": {
        "total": 6,
        "items": [
          { "kind": "http.stream", "method": "POST" },
          { "kind": "permission.request", "permission": "camera" },
          { "kind": "share.sheet" },
          { "kind": "notifications.schedule", "delay_ms": 500 },
          { "kind": "notifications.cancel" },
          { "kind": "file_picker.pick", "multiple": true },
        ],
      },
    },
    { "cmd": "flush_capabilities", "rev": "current" },
  ])
  assert_true(report is { "ok": true, .. }, msg=report.stringify())

  let i18n_app : @core.Core[Int32, Int32] = @ui.app(
    init=() => @core.pure(0),
    update=(n, _) => @core.pure(n),
    view=(_, _) => {
      @ui.ui_page("home", @ui.UiText::key("missing.title"), [
        @ui.stack([
          @ui.ui_section("s", [@ui.ui_row("r", @ui.UiText::key("present.row"))]),
        ]),
      ])
    },
  )
  let strings = match
    @i18n.parse_strings(
      "{\"name\":\"T\",\"default_locale\":\"en\",\"locales\":[\"en\"],\"entries\":[{\"key\":\"present.row\",\"values\":{\"en\":\"Hello\"}}]}",
    ) {
    Ok(s) => s
    Err(e) => fail(e)
  }
  let audit_report = @driver.run(
    i18n_app,
    [
      {
        "cmd": "audit",
        "expect": { "passed": false, "missing_i18n_keys": ["missing.title"] },
      },
    ],
    strings~,
  )
  assert_true(audit_report is { "ok": true, .. }, msg=audit_report.stringify())
}
