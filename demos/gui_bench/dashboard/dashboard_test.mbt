///|
test "agent reads the last catalog page and replays a portable sort" {
  let core = @dashboard.runtime(3000)
  ignore(core.snapshot())
  let request =
    #|{"cmd":"slice_page","key":"catalog","offset":2999,"limit":2}
  let response = core.debug_command(request)
  assert_true(response.length() < 200)
  guard @json.parse(response)
    is {
      "total": 3000,
      "items": [[_, _, _, cents]],
      "next_offset": Null,
      "rev": rev,
      ..
    } else {
    fail(response)
  }
  assert_eq(cents, Json(2999 * 7919 % 500000 + 1000))
  let read = Json::object({
    "cmd": "slice_page",
    "key": "rows",
    "limit": 2,
    "if_rev": rev,
  }).stringify()
  assert_true(@json.parse(core.debug_command(read)) is { "items": [0, 1], .. })
  ignore(core.debug_command("{\"cmd\":\"trace_start\"}"))
  guard core.dispatch_json("{\"event\":\"Sort\"}") is Ok(step) else {
    fail("sort")
  }
  assert_eq(step.changed_slices, ["rows"])
  assert_true(@json.parse(core.debug_command(read)) is { "ok": false, .. })
  ignore(core.debug_command("{\"cmd\":\"trace_stop\"}"))
  assert_true(
    @json.parse(core.debug_command("{\"cmd\":\"trace_replay\"}"))
    is { "replayed": 1, "verified": true, "compared_final_state": true, .. },
  )
}

///|
test "paged messages match all eager cards and retire when leaving the page" {
  let full = @dashboard.runtime(3000, open_feed=true)
  let paged = @dashboard.runtime(3000, paged=true, open_feed=true)
  let first = paged.snapshot()
  assert_true(first.slices["feed"] is { "count": 3000, "generation": 1, .. })
  let cards = []
  for i in 0..<30 {
    guard paged.read_rows("feed", offset=i * 100, limit=100, generation=1)
      is Ok(page) else {
      fail("reading page")
    }
    assert_eq(page.rev, first.rev)
    cards.append(page.items)
  }
  assert_eq(Json::array(cards), full.snapshot().slices["feed"])
  assert_true(paged.dispatch_json("{\"event\":[\"Navigate\",0]}") is Ok(_))
  assert_true(paged.read_rows("feed", generation=1) is Err(_))
  guard paged.read_rows("feed") is Ok(empty) else { fail("empty source") }
  assert_eq(empty.total, 0)
  assert_eq(empty.items.length(), 0)
  assert_true(paged.dispatch_json("{\"event\":[\"Navigate\",6]}") is Ok(_))
  assert_true(paged.read_rows("feed", generation=1) is Err(_))
  guard paged.read_rows("feed", offset=2999, generation=3) is Ok(last) else {
    fail("new generation")
  }
  assert_eq(last.items, [cards[2999]])
}

///|
test "million messages remain lazy and do not expand the eager order catalog" {
  let core = @dashboard.runtime(1000001, paged=true, open_feed=true)
  let snapshot = core.snapshot()
  assert_true(snapshot.slices["feed"] is { "count": 1000000, .. })
  guard snapshot.slices["catalog"] is Array(orders) else { fail("catalog") }
  assert_eq(orders.length(), 3000)
  guard core.read_rows("feed", offset=999999, limit=3) is Ok(page) else {
    fail("last message")
  }
  assert_eq(page.total, 1000000)
  assert_true(page.items is [[String(_), "14:33", String(_)]])
  let eager = @dashboard.runtime(1000000, open_feed=true)
  guard eager.snapshot().slices["feed"] is Array(cards) else { fail("cards") }
  assert_eq(cards.length(), 3000)
}

///|
test "bench message navigation and initial wire data" (b : @bench.T) {
  for paged in [false, true] {
    let c = @dashboard.runtime(3000, paged~)
    ignore(c.snapshot())
    let mode = if paged { "paged" } else { "full" }
    b.bench(name="dashboard_messages_\{mode}_wire_3000", fn() {
      guard c.dispatch_json("{\"event\":[\"Navigate\",6]}") is Ok(opened) else {
        abort("open messages")
      }
      b.keep(opened.to_json_string())
      if paged {
        guard c.read_rows("feed", limit=12) is Ok(page) else { abort("read") }
        b.keep(page.to_json_value().stringify())
      }
      guard c.dispatch_json("{\"event\":[\"Navigate\",0]}") is Ok(closed) else {
        abort("close messages")
      }
      b.keep(closed.to_json_string())
    })
  }
}

///|
test "bench dashboard subscription, sort and agent query" (b : @bench.T) {
  for n in [30, 3000] {
    let c = @dashboard.runtime(n)
    ignore(c.snapshot())
    guard c.dispatch_json("{\"event\":\"Live\"}") is Ok(_) else {
      abort("live")
    }
    let id = c.active_subscriptions()[0].id
    b.bench(name="dashboard_live_wire_\{n}", fn() {
      b.keep(c.resolve(id, "{}").to_json_string())
    })
    b.bench(name="dashboard_sort_restore_wire_\{n}", fn() {
      for _ in 0..<2 {
        guard c.dispatch_json("{\"event\":\"Sort\"}") is Ok(step) else {
          abort("sort")
        }
        b.keep(step.to_json_string())
      }
    })
    let tail = Json::object({
      "cmd": "slice_page",
      "key": "catalog",
      "offset": Json(n - 5),
      "limit": 5,
    }).stringify()
    b.bench(name="dashboard_agent_last_five_cold_\{n}", fn() {
      b.keep(c.debug_command(tail))
    })
    let request =
      #|{"cmd":"slice_page","key":"catalog","limit":5}
    ignore(c.debug_command(request))
    b.bench(name="dashboard_agent_first_five_warm_\{n}", fn() {
      b.keep(c.debug_command(request))
    })
  }
}
