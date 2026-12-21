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
