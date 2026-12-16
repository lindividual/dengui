///|
fn request_app() -> @core.Core[String, String] {
  @ui.app(
    init=() => {
      @core.with_effect(
        "waiting",
        @core.effect_storage_get("private_storage_key", data => {
          if data is { "ok": true, .. } {
            Some("restored")
          } else {
            None
          }
        }).with_timeout(3000, () => Some("timed out")),
      )
    },
    view=(m, _) => @ui.ui_page("status", Literal(m), []),
    update=(event, _) => @core.pure(event),
    subscriptions=(m, _) => {
      if m == "done" {
        []
      } else {
        [
          @core.sub_network("private_network_key", data => {
            match data {
              { "online": true, .. } => Some("done")
              { "online": false, .. } => Some("offline")
              _ => None
            }
          }),
        ]
      }
    },
  )
}

///|
test "an agent can resolve a timeout and stream offline without calling a platform" {
  let app = request_app()
  let report = @driver.run(app, [
    {
      "cmd": "requests",
      "expect": {
        "total": 3,
        "items": [
          { "id": 1, "type": "effect", "kind": "storage.get" },
          { "id": 2, "type": "effect", "kind": "timer.after" },
          { "id": 3, "type": "subscription", "kind": "network" },
        ],
      },
    },
    {
      "cmd": "requests",
      "offset": 1,
      "limit": 1,
      "expect": { "items": [{ "id": 2 }] },
    },
    { "cmd": "requests", "offset": 2147483647, "expect": { "items": [] } },
    {
      "cmd": "resolve",
      "rev": "current",
      "id": 2,
      "kind": "timer.after",
      "result": Json::null(),
    },
    { "cmd": "content", "expect": { "title": { "text": "timed out" } } },
    { "cmd": "requests", "expect": { "total": 1, "items": [{ "id": 3 }] } },
    {
      "cmd": "resolve",
      "rev": "current",
      "id": 3,
      "kind": "network",
      "result": { "online": false },
    },
    { "cmd": "content", "expect": { "title": { "text": "offline" } } },
    {
      "cmd": "resolve",
      "rev": "current",
      "id": 3,
      "kind": "network",
      "result": { "online": true },
    },
    { "cmd": "requests", "expect": { "total": 0 } },
  ])
  assert_true(
    report
    is { "ok": true, "pending_effects": 0, "active_subscriptions": 0, .. },
    msg=report.stringify(),
  )
  assert_false(report.stringify().contains("private_"))
  assert_eq(app.model(), "done")
}

///|
test "rejected replies never consume an operation or disclose the supplied result" {
  let app = request_app()
  let driver = @driver.Driver::new(app).unwrap()
  let bad : Array[Json] = [
    { "cmd": "requests", "limit": 101 },
    { "cmd": "requests", "offset": -1 },
    {
      "cmd": "resolve",
      "rev": 0,
      "id": 1,
      "kind": "storage.get",
      "result": "private_data",
    },
    {
      "cmd": "resolve",
      "rev": 1,
      "id": 1.5,
      "kind": "storage.get",
      "result": "private_data",
    },
    { "cmd": "resolve", "rev": 1, "id": 1, "kind": "storage.get" },
    {
      "cmd": "resolve",
      "rev": 1,
      "id": 1,
      "kind": "network",
      "result": "private_data",
    },
    {
      "cmd": "resolve",
      "rev": 1,
      "id": 3,
      "kind": "storage.get",
      "result": "private_data",
    },
    {
      "cmd": "resolve",
      "rev": 1,
      "id": 4,
      "kind": "storage.get",
      "result": "private_data",
    },
  ]
  for command in bad {
    let reply = driver.command(command)
    assert_true(reply is { "ok": false, "rev": 1, .. })
    assert_false(reply.stringify().contains("private"))
  }
  assert_eq(app.pending_effects().length(), 2)
  assert_true(
    driver.command({
      "cmd": "resolve",
      "rev": 1,
      "id": 1,
      "kind": "storage.get",
      "result": { "ok": true },
    })
    is { "ok": true, "rev": 2, .. },
  )
  assert_eq(app.model(), "restored")
  for id in [1, 2] {
    assert_true(
      driver.command({
        "cmd": "resolve",
        "rev": 2,
        "id": Json(id),
        "kind": Json(if id == 1 { "storage.get" } else { "timer.after" }),
        "result": Json::null(),
      })
      is { "ok": false, "rev": 2, .. },
    )
  }
  assert_eq(app.model(), "restored")
}

///|
fn req_disambig_app() -> @core.Core[String, String] {
  @ui.app(
    init=() => {
      @core.with_effects("ready", [
        @core.effect_http(
          "get",
          "https://private.example/api/secret_items",
          headers={ "Authorization": "Bearer secret_token" },
          _ => Some("get_ok"),
        ).with_timeout(1500, () => Some("get_timeout")),
        @core.effect_http(
          "post",
          "https://private.example/api/secret_submit",
          headers={ "X-Secret": "private_header" },
          body=Some("{\"secret\":\"private_body\"}"),
          _ => Some("post_ok"),
        ),
      ])
    },
    view=(m, _) => @ui.ui_page("home", Literal(m), []),
    update=(ev, _) => @core.pure(ev),
    subscriptions=(_, _) => {
      [
        @core.sub_interval("private_tick_key", 250, _ => None),
        @core.sub_network("private_net_key", _ => None),
      ]
    },
  )
}

///|
test "requests exposes safe disambiguation metadata and filters without leaking secrets" {
  let app = req_disambig_app()
  let report = @driver.run(app, [
    {
      "cmd": "requests",
      "expect": {
        "total": 5,
        "next_offset": Json::null(),
        "items": [
          {
            "id": 1,
            "kind": "http.request",
            "type": "effect",
            "method": "GET",
            "timeout_id": 2,
          },
          {
            "id": 2,
            "kind": "timer.after",
            "type": "effect",
            "parent_id": 1,
            "ms": 1500,
          },
          {
            "id": 3,
            "kind": "http.request",
            "type": "effect",
            "method": "POST",
          },
          { "id": 4, "kind": "interval", "type": "subscription", "ms": 250 },
          { "id": 5, "kind": "network", "type": "subscription" },
        ],
      },
    },
    {
      "cmd": "requests",
      "type": "effect",
      "kind": "http.request",
      "limit": 1,
      "expect": {
        "total": 2,
        "offset": 0,
        "next_offset": 1,
        "items": [{ "id": 1, "method": "GET", "timeout_id": 2 }],
      },
    },
    {
      "cmd": "requests",
      "type": "effect",
      "kind": "http.request",
      "offset": 1,
      "limit": 1,
      "expect": {
        "total": 2,
        "offset": 1,
        "next_offset": Json::null(),
        "items": [{ "id": 3, "method": "POST" }],
      },
    },
    {
      "cmd": "requests",
      "type": "subscription",
      "expect": {
        "total": 2,
        "items": [
          { "id": 4, "kind": "interval", "ms": 250 },
          { "id": 5, "kind": "network" },
        ],
      },
    },
  ])
  assert_true(report is { "ok": true, .. }, msg=report.stringify())
  let serialized = report.stringify()
  assert_false(serialized.contains("private"))
  assert_false(serialized.contains("secret"))
  assert_false(serialized.contains("Bearer"))
  assert_false(serialized.contains("https://"))
  let driver = @driver.Driver::new(req_disambig_app()).unwrap()
  assert_true(
    driver.command({ "cmd": "requests", "type": "bad" }) is { "ok": false, .. },
  )
  assert_true(
    driver.command({ "cmd": "requests", "kind": "   " }) is { "ok": false, .. },
  )
}
