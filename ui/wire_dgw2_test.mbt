///|
#derive(Eq)
priv struct Dgw2DemoModel {
  title : String
  volume : Double
  rows : Array[(String, String)]
  selected : String?
  toast : String?
}

///|
fn build_dgw2_demo_layout(m : Dgw2DemoModel) -> @ui.UiLayout {
  let items : Array[@ui.UiItem] = [
    @ui.slider(
      "volume",
      Literal("Volume"),
      m.volume,
      min=0.0,
      max=100.0,
      step=1.0,
      label=Literal("\{m.volume.to_int()}%"),
    ),
  ]
  for pair in m.rows {
    items.push(@ui.ui_row(pair.0, Literal(pair.1)))
  }
  @ui.ui_page(
    "dgw2-demo",
    Literal(m.title),
    [@ui.stack([@ui.ui_section("main_sec", items)])],
    rows="feed",
    selected_row?=m.selected,
    toast?=m.toast.map(msg => @ui.ui_toast("t1", Literal(msg), tone=Positive)),
  )
}

///|
test "DGW2 emits Screen, Leaf Patch, and $lists Patch frames and prints golden fixture when needed" {
  let base : Dgw2DemoModel = {
    title: "Settings",
    volume: 25.0,
    rows: [("r-1", "Alpha"), ("r-2", "Beta"), ("r-3", "Gamma")],
    selected: None,
    toast: None,
  }
  let rt : @core.Core[Dgw2DemoModel, String] = @ui.app(
    init=() => @core.pure(base),
    update=(op, m) => {
      match op {
        "leaf" =>
          @core.pure({
            ..m,
            title: "Updated",
            volume: 80.0,
            selected: Some("r-1"),
            toast: Some("Saved"),
          })
        "lists" =>
          @core.pure({
            ..m,
            rows: [("r-3", "Gamma"), ("r-4", "Delta"), ("r-1", "Alpha *")],
          })
        _ => @core.pure(m)
      }
    },
    view=(m, _) => build_dgw2_demo_layout(m),
  )

  let snap = rt.host_step_binary_v2(Snapshot)
  guard @core.decode_step_dgw2(snap) is Ok(s) else {
    fail("decode DGW2 snapshot failed")
  }
  assert_true(s.ok && s.changed)
  assert_eq(s.rev, 1)
  assert_true(s.slices.length() == 1 && s.slices[0] is Screen("main", _))

  let leaf = rt.host_step_binary_v2(Dispatch("{\"event\":\"leaf\"}"))
  guard @core.decode_step_dgw2(leaf) is Ok(l) else {
    fail("decode DGW2 leaf patch failed")
  }
  assert_true(l.ok && l.changed)
  assert_eq(l.rev, 2)
  assert_true(l.slices.length() == 1 && l.slices[0] is Patch("main", _))

  let lists = rt.host_step_binary_v2(Dispatch("{\"event\":\"lists\"}"))
  guard @core.decode_step_dgw2(lists) is Ok(lp) else {
    fail("decode DGW2 lists patch failed")
  }
  assert_true(lp.ok && lp.changed)
  assert_eq(lp.rev, 3)
  assert_true(lp.slices.length() == 1 && lp.slices[0] is Patch("main", _))

  let err = rt.host_step_binary_v2(Dispatch("{\"bad\":true}"))
  guard @core.decode_step_dgw2(err) is Ok(ef) else {
    fail("decode DGW2 error failed")
  }
  assert_false(ef.ok)
  assert_true(ef.error is Some(_))

  // DGW2 snapshot is smaller than DGW1 JSON snapshot on repeated keys.
  let rt_v1 : @core.Core[Dgw2DemoModel, String] = @ui.app(
    init=() => @core.pure(base),
    update=(_, m) => @core.pure(m),
    view=(m, _) => build_dgw2_demo_layout(m),
  )
  let snap_v1 = rt_v1.host_step_binary(Snapshot)
  assert_true(snap.length() < snap_v1.length())
}
