///|
priv struct ScaleMessage {
  id : Int32
  conv : Int32
  body : String
  outgoing : Bool
}

///|
priv struct ScaleModel {
  conversations : Array[String]
  active_conv : Int32
  messages : Array[ScaleMessage]
  draft : String
  next_id : Int32
}

///|
priv enum ScaleEvent {
  EditDraft(String)
  AppendMsg(conv~ : Int32, body~ : String)
  SwitchConv(Int32)
}

///|
fn make_scale_seed(convs : Int32, total_msgs : Int32) -> ScaleModel {
  let conversations : Array[String] = []
  for i in 0..<convs {
    conversations.push("conv-" + i.to_string())
  }
  let messages : Array[ScaleMessage] = []
  for i in 0..<total_msgs {
    messages.push({
      id: i + 1,
      conv: i % convs,
      body: "Message #" + i.to_string() + " payload for scale testing",
      outgoing: i % 2 == 0,
    })
  }
  {
    conversations,
    active_conv: 0,
    messages,
    draft: "",
    next_id: total_msgs + 1,
  }
}

///|
fn scale_spec(
  convs : Int32,
  total_msgs : Int32,
) -> @core.AppSpec[ScaleModel, ScaleEvent] {
  let seed = make_scale_seed(convs, total_msgs)
  @core.AppSpec::new(
    init=fn() { @core.pure(seed) },
    update=fn(ev, m) {
      match ev {
        EditDraft(t) => @core.pure({ ..m, draft: t, })
        AppendMsg(conv~, body~) => {
          let next = m.messages.copy()
          next.push({ id: m.next_id, conv, body, outgoing: false, })
          @core.pure({ ..m, messages: next, next_id: m.next_id + 1, })
        }
        SwitchConv(c) => @core.pure({ ..m, active_conv: c, })
      }
    },
    view_model=fn(m, _env) {
      Json::object({
        "active_conv": Json::number(m.active_conv.to_double()),
        "conv_count": Json::number(m.conversations.length().to_double()),
        "msg_count": Json::number(m.messages.length().to_double()),
        "draft": Json::string(m.draft),
      })
    },
    decode_event=fn(_) { Err("unused") },
    view_slices=fn(m, _env) {
      {
        "inbox": Json::array(m.conversations.map(Json::string)),
        "messages": scale_thread(m.messages, m.active_conv),
        "composer": Json::string(m.draft),
      }
    },
  )
}

///|
fn scale_thread(messages : Array[ScaleMessage], conv : Int32) -> Json {
  let thread : Array[Json] = []
  for msg in messages {
    if msg.conv == conv {
      thread.push(
        Json::object({
          "id": Json::number(msg.id.to_double()),
          "body": Json::string(msg.body),
          "outgoing": Json::boolean(msg.outgoing),
        }),
      )
    }
  }
  Json::array(thread)
}

///|
priv struct ThreadInput {
  active_conv : Int32
  messages : Array[ScaleMessage]
}

///|
impl Eq for ThreadInput with fn equal(a, b) {
  a.active_conv == b.active_conv && physical_equal(a.messages, b.messages)
}

///|
fn incremental_scale_core() -> @core.Core[ScaleModel, ScaleEvent] {
  let spec = scale_spec(100, 5000)
  @core.Core::with_slices(
    { ..spec, view_slices: fn(m, _) { { "composer": Json::string(m.draft) } }, },
    {
      "inbox": @core.Slice::select(fn(m, _) { m.conversations }, fn(names) {
        Json::array(names.map(Json::string))
      }),
      "messages": @core.Slice::select(
        fn(m, _) {
          ThreadInput::{ active_conv: m.active_conv, messages: m.messages, }
        },
        fn(input) { scale_thread(input.messages, input.active_conv) },
      ),
    },
  )
}

///|
test "bench 5k chat + 100 inbox slices and switching" (b : @bench.T) {
  let core = @core.Core::new(scale_spec(100, 5000))
  ignore(core.snapshot())
  let mut k = 0
  b.bench(name="scale_5k_composer_slice", fn() {
    k = k + 1
    let step = core.dispatch(EditDraft("typing-" + k.to_string()))
    b.keep(step.to_json_string())
  })
  let incremental = incremental_scale_core()
  ignore(incremental.snapshot())
  let mut edit = 0
  b.bench(name="scale_5k_composer_selected", fn() {
    edit += 1
    let step = incremental.dispatch(EditDraft("typing-" + edit.to_string()))
    b.keep(step.to_json_string())
  })
  let seed = scale_spec(100, 5000)
  b.bench(name="scale_5k_start_append_1_msg", fn() {
    let fresh = @core.Core::new(seed)
    ignore(fresh.snapshot())
    let step = fresh.dispatch(AppendMsg(conv=0, body="live"))
    b.keep(step.changed_slices.length())
  })
  let switching = @core.Core::new(seed)
  ignore(switching.snapshot())
  k = 0
  b.bench(name="scale_100_switch_conv", fn() {
    k = k + 1
    let step = switching.dispatch(SwitchConv(k % 100))
    b.keep(step.to_json_string())
  })
}

///|
test "bench 5k chat ingest 100 incoming messages: sequential vs batch" (
  b : @bench.T,
) {
  let batch : Array[ScaleEvent] = []
  for i in 0..<100 {
    batch.push(AppendMsg(conv=i % 100, body="sync-" + i.to_string()))
  }
  b.bench(name="scale_5k_seq_100_sync", fn() {
    let core = @core.Core::new(scale_spec(100, 5000))
    ignore(core.snapshot())
    for ev in batch {
      ignore(core.dispatch(ev))
    }
    b.keep(core.rev())
  })
  b.bench(name="scale_5k_batch_100_sync", fn() {
    let core = @core.Core::new(scale_spec(100, 5000))
    ignore(core.snapshot())
    let step = core.dispatch_batch(batch)
    b.keep(step.rev)
  })
}
