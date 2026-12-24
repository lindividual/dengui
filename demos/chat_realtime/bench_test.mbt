///|
fn hydrated_chat(
  selected~ : Bool,
) -> @core.Core[
  @chat_realtime.ChatRealtimeModel,
  @chat_realtime.ChatRealtimeEvent,
] {
  let core = if selected {
    @chat_realtime.runtime()
  } else {
    @core.Core::new(@chat_realtime.spec())
  }
  let first = core.snapshot()
  ignore(core.resolve(first.effects[0].id, "null"))
  let peer = core.model().peer
  let rows : Array[@chat_realtime.ChatMessage] = Array::makei(5000, fn(i) {
    {
      id: i.to_string(),
      peer: if i % 100 == 0 {
        peer
      } else {
        "peer-" + (i % 100).to_string()
      },
      body: "Message #" + i.to_string() + " 你好 🌙",
      outgoing: i % 3 == 0,
      status: Sent,
    }
  })
  ignore(core.dispatch(DbHydrated(rows)))
  core
}

///|
test "chat host runtime produces the eager ViewModel and deltas" {
  let eager = hydrated_chat(selected=false)
  let fast = hydrated_chat(selected=true)
  assert_eq(eager.view_model(), fast.view_model())
  let events : Array[@chat_realtime.ChatRealtimeEvent] = [
    EditDraft("hello"),
    EditDraft("hello"),
    SelectPeer("peer-3"),
    EditDraft("再见"),
    SelectPeer("empty"),
    DbHydrated([]),
  ]
  for event in events {
    assert_eq(
      eager.dispatch(event).to_json_value(),
      fast.dispatch(event).to_json_value(),
    )
  }
}

///|
test "bench chat demo draft edit with full v2 ViewModel on wire" (b : @bench.T) {
  for selected in [false, true] {
    let core = hydrated_chat(selected~)
    let name = if selected { "chat_wire_selected" } else { "chat_wire_eager" }
    let mut n = 0
    b.bench(name~, fn() {
      n += 1
      b.keep(
        core.dispatch(EditDraft("typing-" + n.to_string())).to_json_string(),
      )
    })
  }
}

///|
test "roadmap matched chat workload: 5k messages / 100 convs switch + 100-msg burst parity" {
  let seq_core = hydrated_chat(selected=true)
  let batch_core = hydrated_chat(selected=true)

  // 1. Draft edit + switch across conversations
  let edit_step = seq_core.dispatch(EditDraft("roadmap-draft"))
  assert_eq(edit_step.changed_slices, ["composer"])
  ignore(batch_core.dispatch(EditDraft("roadmap-draft")))

  let switch_step = seq_core.dispatch(SelectPeer("peer-42"))
  assert_true(switch_step.changed)
  ignore(batch_core.dispatch(SelectPeer("peer-42")))

  // 2. Append a 100-message burst sequentially vs batched
  let burst : Array[@chat_realtime.ChatRealtimeEvent] = Array::makei(100, fn(i) {
    @chat_realtime.ChatRealtimeEvent::IncomingDm(
      id="burst-" + i.to_string(),
      peer=if i % 2 == 0 { "peer-42" } else { "peer-" + (i % 100).to_string() },
      body="Burst #" + i.to_string(),
    )
  })
  for ev in burst {
    ignore(seq_core.dispatch(ev))
  }
  let batch_step = batch_core.dispatch_batch(burst)
  assert_true(batch_step.changed)
  assert_eq(seq_core.model().messages.length(), 5100)
  assert_eq(batch_core.model().messages.length(), 5100)
  assert_eq(seq_core.view_model(), batch_core.view_model())
}

///|
test "bench roadmap matched chat: switch conversation across 100 peers" (b : @bench.T) {
  let core = hydrated_chat(selected=true)
  let mut idx = 0
  b.bench(name="chat_5k_switch_conv", fn() {
    idx = (idx + 1) % 100
    let peer = "peer-" + idx.to_string()
    b.keep(core.dispatch(SelectPeer(peer)).to_json_string())
  })
}

///|
test "bench roadmap matched chat: 100-message burst seq vs batch" (b : @bench.T) {
  let mut round = 0
  b.bench(name="chat_5k_burst_100_seq", fn() {
    let core = hydrated_chat(selected=true)
    round += 1
    let mut last = ""
    for i in 0..<100 {
      let ev = @chat_realtime.ChatRealtimeEvent::IncomingDm(
        id="s-" + round.to_string() + "-" + i.to_string(),
        peer="peer-" + (i % 100).to_string(),
        body="Burst #" + i.to_string(),
      )
      last = core.dispatch(ev).to_json_string()
    }
    b.keep(last)
  })
  b.bench(name="chat_5k_burst_100_batch", fn() {
    let core = hydrated_chat(selected=true)
    round += 1
    let burst = Array::makei(100, fn(i) {
      @chat_realtime.ChatRealtimeEvent::IncomingDm(
        id="b-" + round.to_string() + "-" + i.to_string(),
        peer="peer-" + (i % 100).to_string(),
        body="Burst #" + i.to_string(),
      )
    })
    b.keep(core.dispatch_batch(burst).to_json_string())
  })
}
