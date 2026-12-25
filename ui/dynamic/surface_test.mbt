///|
let catalog : @dynamic.Catalog = {
  id: "urn:test",
  paths: ["/amount"],
  actions: ["open"],
  allow_label: s => s != "reserved",
}

///|
fn create(nodes : String) -> String {
  "{\"version\":\"1.0\",\"createSurface\":{\"catalogId\":\"urn:test\",\"surfaceId\":\"demo\",\"components\":[" +
  nodes +
  "]}}"
}

///|
let original =
  #|{"id":"root","component":"Column","children":["label","amount","button"]},
  #|{"id":"label","component":"Text","text":"Heading"},
  #|{"id":"amount","component":"Text","text":{"@path":"/amount"}},
  #|{"id":"button","component":"Button","action":{"event":{"name":"open"}}}

///|
fn rejected(base : @dynamic.Surface?, message : String) -> Bool {
  ignore(@dynamic.apply(catalog, base, message)) catch {
    _ => return true
  }
  false
}

///|
test "detached snapshot and local binding" {
  let base = @dynamic.apply(catalog, None, create(original)).unwrap()
  let card = base.render(read=_ => Some("1234"), action=_ => {
    Some(("Details", @ui.ui_event(1)))
  })
  let page = @ui.ui_page("page", Literal("Example"), [
    @ui.compose("section", card),
  ])
  assert_true(page.to_json_string().contains("1234"))
  assert_false(base.snapshot().contains("1234"))
  assert_eq(
    @dynamic.apply(catalog, None, base.snapshot()).unwrap().snapshot(),
    base.snapshot(),
  )
}

///|
test "component replacement is atomic, prunes detached children and supports deletion" {
  let base = @dynamic.apply(catalog, None, create(original))
  let edit =
    #|{"version":"1.0","updateComponents":{"surfaceId":"demo","components":[{"id":"root","component":"Card","child":"amount"}]}}
  let next = @dynamic.apply(catalog, base, edit)
  assert_true(base.unwrap().snapshot().contains("Heading"))
  assert_false(next.unwrap().snapshot().contains("Heading"))
  assert_true(next.unwrap().snapshot().contains("/amount"))
  let bad =
    #|{"version":"1.0","updateComponents":{"surfaceId":"demo","components":[{"id":"amount","component":"Card","child":"root"}]}}
  assert_true(rejected(next, bad))
  assert_true(next.unwrap().snapshot().contains("/amount"))
  let remove =
    #|{"version":"1.0","deleteSurface":{"surfaceId":"demo"}}
  assert_true(@dynamic.apply(catalog, next, remove) is None)
  assert_true(rejected(None, edit))
  assert_true(rejected(base, create(original)))
  assert_true(rejected(base, remove.replace(old="demo", new="foreign")))
}

///|
test "reject unknown fields, code, untrusted bindings, duplicate IDs, cycles and duplicate keys" {
  for
    nodes in [
      "{\"id\":\"root\",\"component\":\"Image\",\"url\":\"https://example.org\"}",
      "{\"id\":\"root\",\"component\":\"Column\",\"children\":[\"missing\"]}",
      "{\"id\":\"root\",\"component\":\"Card\",\"child\":\"root\"}",
      "{\"id\":\"root\",\"component\":\"Text\",\"text\":\"ok\",\"text\":\"oops\"}",
      original.replace(old="Heading", new="reserved"),
      original.replace(old="/amount", new="/secret"),
      original.replace(old="open", new="approve"),
      original.replace(old="\"name\"", new="\"event_json\":1,\"name\""),
      original.replace(old="\"amount\",\"button\"", new="\"amount\",\"amount\""),
      original + ",{\"id\":\"label\",\"component\":\"Text\",\"text\":\"x\"}",
      original + ",{\"id\":\"unused\",\"component\":\"Text\",\"text\":\"x\"}",
    ] {
    assert_true(rejected(None, create(nodes)))
  }
  assert_true(
    rejected(None, create(original).replace(old="urn:test", new="urn:other")),
  )
  assert_true(rejected(None, create(original).replace(old="1.0", new="v0.9")))
  assert_true(rejected(None, "x".repeat(32769)))
}

///|
test "limit chain depth and component count" {
  let nodes = []
  for i in 0..<9 {
    let id = if i == 0 { "root" } else { "c\{i}" }
    nodes.push(
      "{\"id\":\"\{id}\",\"component\":\"Card\",\"child\":\"c\{i+1}\"}",
    )
  }
  nodes.push("{\"id\":\"c9\",\"component\":\"Text\",\"text\":\"text\"}")
  assert_true(rejected(None, create(nodes.join(","))))
  let labels = Array::makei(65, i => {
    "{\"id\":\"id\{i}\",\"component\":\"Text\",\"text\":\"ok\"}"
  })
  assert_true(rejected(None, create(labels.join(","))))
}

///|
test "describe catalog and render rich A2UI components safely" {
  let desc = catalog.describe()
  assert_true(
    desc
    is { "version": "1.0", "catalogId": "urn:test", "components": Array(_), .. },
  )
  let rich_catalog : @dynamic.Catalog = {
    id: "urn:rich",
    paths: ["/amount", "/done", "/pct"],
    actions: ["open", "retry", "toggle"],
    allow_label: s => s != "reserved",
  }
  let rich_nodes =
    #|{"id":"root","component":"Column","gap":12,"align":"stretch","children":["wrap","metric","prog","banner","toggle","rowitem","div","btn"]},
    #|{"id":"wrap","component":"Wrap","gap":6,"children":["b1","mono","sp"]},
    #|{"id":"b1","component":"Badge","text":"Beta","tone":"positive"},
    #|{"id":"mono","component":"Text","text":"v1.0","variant":"mono","tone":"secondary"},
    #|{"id":"sp","component":"Spacer"},
    #|{"id":"metric","component":"Metric","label":"Revenue","value":{"@path":"/amount"},"tone":"accent"},
    #|{"id":"prog","component":"Progress","label":"Sync","completed":{"@path":"/pct"},"total":100},
    #|{"id":"banner","component":"Banner","text":"Heads up","tone":"warning","retryAction":{"event":{"name":"retry"}}},
    #|{"id":"toggle","component":"Toggle","label":"Auto","checked":{"@path":"/done"},"action":{"event":{"name":"toggle"}}},
    #|{"id":"rowitem","component":"RowItem","title":"Item","subtitle":"Sub","value":"42","icon":"settings","tone":"default","action":{"event":{"name":"open"}}},
    #|{"id":"div","component":"Divider"},
    #|{"id":"btn","component":"Button","variant":"destructive","icon":"trash","disabled":false,"action":{"event":{"name":"open"}}}
  let msg = "{\"version\":\"1.0\",\"createSurface\":{\"catalogId\":\"urn:rich\",\"surfaceId\":\"rich\",\"components\":[" +
    rich_nodes +
    "]}}"
  let surface = @dynamic.apply(rich_catalog, None, msg).unwrap()
  let node = surface.render(
    read=fn(p) {
      match p {
        "/amount" => Some("$42")
        "/done" => Some("true")
        "/pct" => Some("75")
        _ => None
      }
    },
    action=fn(name) { Some((name, @ui.ui_event(name))) },
  )
  let page = @ui.ui_page("dyn", Literal("Dynamic"), [@ui.compose("s", node)])
  let session = @ui.UiSession::new()
  assert_eq(session.present_layout(page), Ok(()))
  let wire = page.to_json_string()
  assert_true(wire.contains("$42"))
  assert_true(wire.contains("Beta"))
  assert_true(wire.contains("Heads up"))
  assert_true(wire.contains("settings"))
  assert_true(wire.contains("trash"))

  // Reject unsafe svg:/asset: icons and out-of-range props in dynamic surfaces.
  for
    bad in [
      "{\"id\":\"root\",\"component\":\"Button\",\"icon\":\"svg:M0 0 L10 10\",\"action\":{\"event\":{\"name\":\"open\"}}}",
      "{\"id\":\"root\",\"component\":\"Button\",\"icon\":\"asset:evil.png\",\"action\":{\"event\":{\"name\":\"open\"}}}",
      "{\"id\":\"root\",\"component\":\"Row\",\"gap\":999,\"children\":[\"root\"]}",
      "{\"id\":\"root\",\"component\":\"Progress\",\"label\":\"X\",\"completed\":200,\"total\":10000,\"bad\":1}",
      "{\"id\":\"root\",\"component\":\"Card\",\"tone\":\"paper\",\"elevation\":9,\"child\":\"root\"}",
    ] {
    let bad_msg = "{\"version\":\"1.0\",\"createSurface\":{\"catalogId\":\"urn:rich\",\"surfaceId\":\"bad\",\"components\":[" +
      bad +
      "]}}"
    let failed = try {
      ignore(@dynamic.apply(rich_catalog, None, bad_msg))
      false
    } catch {
      _ => true
    }
    assert_true(failed)
  }
}
