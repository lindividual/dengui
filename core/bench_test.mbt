///|
priv struct BenchModel {
  items : Array[String]
  toast : String
}

///|
priv enum BenchEvent {
  Append(String)
  SetToast(String)
  Debounce(String)
  NoOp
}

///|
fn bench_spec(size : Int32) -> @core.AppSpec[BenchModel, BenchEvent] {
  let seed : Array[String] = []
  for i in 0..<size {
    seed.push("item-" + i.to_string())
  }
  @core.AppSpec::new(
    init=fn() { @core.pure({ items: seed, toast: "", }) },
    update=fn(ev, m) {
      match ev {
        Append(s) => {
          let next = m.items.copy()
          next.push(s)
          @core.pure({ ..m, items: next, })
        }
        SetToast(t) => @core.pure({ ..m, toast: t, })
        Debounce(k) =>
          @core.pure({ ..m, toast: k, }).and_effect(
            @core.effect_debounce("search", 250, fn() { None }),
          )
        NoOp => @core.pure(m)
      }
    },
    view_model=fn(m, _env) {
      Json::object({
        "items": Json::array(m.items.map(Json::string)),
        "toast": Json::string(m.toast),
      })
    },
    decode_event=fn(_) { Err("unused") },
    view_slices=fn(m, _env) {
      {
        "items": Json::array(m.items.map(Json::string)),
        "toast": Json::string(m.toast),
      }
    },
  )
}

///|
test "bench dispatch_batch vs sequential 100 events on 200 items" (b : @bench.T) {
  let events : Array[BenchEvent] = []
  for i in 0..<100 {
    events.push(Append("n-" + i.to_string()))
  }
  b.bench(name="sequential_100", fn() {
    let core = @core.Core::new(bench_spec(200))
    ignore(core.snapshot())
    for ev in events {
      ignore(core.dispatch(ev))
    }
    b.keep(core.rev())
  })
  b.bench(name="batch_100", fn() {
    let core = @core.Core::new(bench_spec(200))
    ignore(core.snapshot())
    let step = core.dispatch_batch(events)
    b.keep(step.rev)
  })
}

///|
test "bench single-slice delta vs noop on 200 items" (b : @bench.T) {
  let core = @core.Core::new(bench_spec(200))
  ignore(core.snapshot())
  let mut idx = 0
  b.bench(name="slice_toast_delta", fn() {
    idx = idx + 1
    let step = core.dispatch(SetToast("t-" + idx.to_string()))
    b.keep(step.to_json_string())
  })
  b.bench(name="noop_wire_omits_vm", fn() {
    let step = core.dispatch(NoOp)
    b.keep(step.to_json_string())
  })
}

///|
test "bench rapid keyed debounce replacement 100 steps" (b : @bench.T) {
  b.bench(name="debounce_100", fn() {
    let core = @core.Core::new(bench_spec(50))
    ignore(core.snapshot())
    for i in 0..<100 {
      ignore(core.dispatch(Debounce("q-" + i.to_string())))
    }
    b.keep(core.pending_effects().length())
  })
}
