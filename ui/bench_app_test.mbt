///|
// Same update, same output, different dependency boundary. A background
// tick changes the model and a foreground event updates the visible count.
#derive(Eq)
priv struct ViewState {
  foreground : Int32
  background : Int32
}

///|
fn status_page(count : Int32, size : Int32) -> @ui.UiLayout {
  let status = @ui.ui_section(
    "status",
    Array::makei(size, i => {
      @ui.ui_row("line-\{i}", Literal("Item \{i}"), value=Literal("\{count}"))
    }),
  )
  @ui.ui_page("summary", Literal("Summary"), [@ui.stack([status])])
}

///|
fn status_runtime(size : Int32, selected : Bool) -> @core.Core[ViewState, Bool] {
  let init = () => @core.pure({ foreground: 0, background: 0, })
  let update = (show, m : ViewState) => {
    @core.pure(
      if show {
        { ..m, foreground: m.foreground + 1, }
      } else {
        { ..m, background: m.background + 1, }
      },
    )
  }
  if selected {
    @ui.app_with_selector(init~, update~, select=(m, _) => m.foreground, view=count => {
      status_page(count, size)
    })
  } else {
    @ui.app(init~, update~, view=(m, _) => status_page(m.foreground, size))
  }
}

///|
test "selecting dependencies produces identical wire updates" {
  let whole = status_runtime(32, false)
  let selected = status_runtime(32, true)
  assert_eq(
    whole.snapshot().to_json_string(),
    selected.snapshot().to_json_string(),
  )
  for i in 0..<32 {
    let show = i % 5 == 0
    let a = whole.dispatch(show)
    let b = selected.dispatch(show)
    assert_eq(a.changed, show)
    assert_eq(a.to_json_string(), b.to_json_string())
    assert_eq(whole.model().foreground, selected.model().foreground)
    assert_eq(whole.model().background, selected.model().background)
  }
}

///|
test "bench independent background and visible updates" (b : @bench.T) {
  for size in [1, 32] {
    for show in [false, true] {
      let kind = if show { "visible" } else { "background" }
      for selected in [false, true] {
        let mode = if selected { "select" } else { "whole" }
        let runtime = status_runtime(size, selected)
        ignore(runtime.snapshot())
        b.bench(name="\{kind}_\{size}_\{mode}", () => {
          let step = runtime.dispatch(show)
          guard step.changed == show else { abort("unexpected change") }
          b.keep(step)
        })
      }
    }
  }
}

///|
test "bench JSON dispatch through independent and cached encoders" (
  b : @bench.T,
) {
  for size in [1, 32] {
    for show in [false, true] {
      let kind = if show { "visible" } else { "background" }
      let event = "{\"event\":\{show}}"
      let detached = status_runtime(size, true)
      let host = status_runtime(size, true)
      guard detached.snapshot().to_json_string() == host.host_step(Snapshot) &&
        detached.dispatch_json(event).unwrap().to_json_string() ==
        host.host_step(Dispatch(event)) else {
        abort("JSON responses differ")
      }
      b.bench(name="\{kind}_\{size}_detached", () => {
        b.keep(detached.dispatch_json(event).unwrap().to_json_string())
      })
      b.bench(name="\{kind}_\{size}_host", () => {
        b.keep(host.host_step(Dispatch(event)))
      })
    }
  }
}

///|
fn composed_slider_runtime(use_patch : Bool) -> @core.Core[Double, Double] {
  let init = () => @core.pure(0.5)
  let update = (next : Double, _) => @core.pure(next)
  let render_page = (value : Double) => {
    let cards = @ui.column([
      @ui.hero("hero", Literal("Session"), subtitle=Literal("Live rate")),
      @ui.metric_strip("metrics", [
        { label: Literal("Rate"), value: Literal(value.to_string()) },
        { label: Literal("Goal"), value: Literal("1.0") },
      ]),
    ], gap=12)
    let hero_section = @ui.composed_section("summary", cards)
    let controls = @ui.ui_section("controls", [
      @ui.slider(
        "gain",
        Literal("Gain"),
        value,
        min=0.0,
        max=1.0,
        step=0.01,
      ),
      @ui.text_field("note", Literal("Note"), "steady"),
    ])
    @ui.ui_page("desk", Literal("Desk"), [@ui.stack([hero_section, controls])])
  }
  if use_patch {
    @ui.app_with_selector(
      init~,
      update~,
      select=(m, _) => m,
      view=render_page,
    )
  } else {
    let spec = @core.AppSpec::new(
      init~,
      update~,
      view_model=(_, _) => Json::object({}),
      decode_event=raw => match raw {
        { "event": Number(n, ..), .. } => Ok(n)
        Number(n, ..) => Ok(n)
        _ => Err("expected number")
      },
    )
    @core.Core::with_slices(spec, {
      "main": @core.Slice::select_with_wire(
        (m, _) => m,
        v => render_page(v).to_json_value(),
        v => render_page(v).to_json_string(),
      ),
    })
  }
}

///|
test "bench composed screen $values patch vs full wire dispatch" (b : @bench.T) {
  let full_rt = composed_slider_runtime(false)
  let patch_rt = composed_slider_runtime(true)
  ignore(full_rt.host_step(Snapshot))
  ignore(patch_rt.host_step(Snapshot))
  let full_check = full_rt.host_step(Dispatch("{\"event\":0.42}"))
  let patch_check = patch_rt.host_step(Dispatch("{\"event\":0.42}"))
  assert_true(full_check.contains("\"sections\""))
  assert_true(patch_check.contains("\"$values\""))
  let mut i = 1
  b.bench(name="slider_composed_full_host", () => {
    let v = (i % 90 + 5).to_double() / 100.0
    i += 1
    b.keep(full_rt.host_step(Dispatch("{\"event\":\{v}}")))
  })
  let mut j = 1
  b.bench(name="slider_composed_patch_host", () => {
    let v = (j % 90 + 5).to_double() / 100.0
    j += 1
    b.keep(patch_rt.host_step(Dispatch("{\"event\":\{v}}")))
  })
}
