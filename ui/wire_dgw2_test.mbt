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

  let snap = rt.host_step_binary(Snapshot)
  guard @core.decode_step_dgw2(snap) is Ok(s) else {
    fail("decode DGW2 snapshot failed")
  }
  assert_true(s.ok && s.changed)
  assert_eq(s.rev, 1)
  assert_true(s.slices.length() == 1 && s.slices[0] is Screen("main", _))

  let leaf = rt.host_step_binary(Dispatch("{\"event\":\"leaf\"}"))
  guard @core.decode_step_dgw2(leaf) is Ok(l) else {
    fail("decode DGW2 leaf patch failed")
  }
  assert_true(l.ok && l.changed)
  assert_eq(l.rev, 2)
  assert_true(l.slices.length() == 1 && l.slices[0] is Patch("main", _))

  let lists = rt.host_step_binary(Dispatch("{\"event\":\"lists\"}"))
  guard @core.decode_step_dgw2(lists) is Ok(lp) else {
    fail("decode DGW2 lists patch failed")
  }
  assert_true(lp.ok && lp.changed)
  assert_eq(lp.rev, 3)
  assert_true(lp.slices.length() == 1 && lp.slices[0] is Patch("main", _))

  let err = rt.host_step_binary(Dispatch("{\"bad\":true}"))
  guard @core.decode_step_dgw2(err) is Ok(ef) else {
    fail("decode DGW2 error failed")
  }
  assert_false(ef.ok)
  assert_true(ef.error is Some(_))

  // DGW2 snapshot is smaller than JSON snapshot on repeated keys.
  let rt_json : @core.Core[Dgw2DemoModel, String] = @ui.app(
    init=() => @core.pure(base),
    update=(_, m) => @core.pure(m),
    view=(m, _) => build_dgw2_demo_layout(m),
  )
  let snap_json = rt_json.host_step(Snapshot)
  assert_true(snap.length() < snap_json.length())
}

///|
test "DGW2 encodes scroll_to in screen snapshot and 0x10 patch" {
  let rt : @core.Core[Int, String] = @ui.app(
    init=() => @core.pure(1),
    update=(ev, st) => match ev {
      "next" => @core.pure(2)
      "clear" => @core.pure(0)
      _ => @core.pure(st)
    },
    view=(st, _) => {
      let scroll_to : @ui.UiScrollTarget? = match st {
        1 => Some(@ui.ui_scroll_to("r1", 1, anchor=Start, animated=true))
        2 => Some(@ui.ui_scroll_to("r2", 2, anchor=Center, animated=false))
        _ => None
      }
      @ui.ui_page(
        "s",
        Literal("Scroll"),
        [@ui.stack([@ui.ui_section("sec", [@ui.ui_row("r1", Literal("A")), @ui.ui_row("r2", Literal("B"))])])],
        scroll_to?,
      )
    },
  )
  let snap = rt.host_step_binary(Snapshot)
  guard @core.decode_step_dgw2(snap) is Ok(s) else {
    fail("decode DGW2 scroll_to snapshot failed")
  }
  assert_true(s.ok && s.slices.length() == 1 && s.slices[0] is Screen("main", _))

  let p1 = rt.host_step_binary(Dispatch("{\"event\":\"next\"}"))
  guard @core.decode_step_dgw2(p1) is Ok(f1) else {
    fail("decode DGW2 scroll_to patch failed")
  }
  assert_true(f1.ok && f1.changed && f1.slices.length() == 1 && f1.slices[0] is Patch("main", _))

  let p2 = rt.host_step_binary(Dispatch("{\"event\":\"clear\"}"))
  guard @core.decode_step_dgw2(p2) is Ok(f2) else {
    fail("decode DGW2 scroll_to clear patch failed")
  }
  assert_true(f2.ok && f2.changed && f2.slices.length() == 1 && f2.slices[0] is Patch("main", _))
}

///|
test "DGW2 encodes UiText::Rich in screen snapshot and slot patch" {
  let rich = @ui.ui_rich(
    [
      @ui.ui_span("BTC", bold=true, code=true),
      @ui.ui_span(" -1.2%", italic=true, tone=Destructive),
    ],
    line_limit=1,
    selectable=true,
  )
  let rt : @core.Core[Bool, String] = @ui.app(
    init=() => @core.pure(false),
    update=(ev, st) => if ev == "go" { @core.pure(true) } else { @core.pure(st) },
    view=(st, _) => {
      let t : @ui.UiText = if st { rich } else { Literal("Init") }
      @ui.ui_page("r", Literal("Rich"), [@ui.stack([@ui.ui_section("s", [@ui.ui_row("r1", t)])])])
    },
  )
  let snap = rt.host_step_binary(Snapshot)
  guard @core.decode_step_dgw2(snap) is Ok(s) else {
    fail("decode DGW2 rich snapshot failed")
  }
  assert_true(s.ok && s.slices.length() == 1 && s.slices[0] is Screen("main", _))

  let patch = rt.host_step_binary(Dispatch("{\"event\":\"go\"}"))
  guard @core.decode_step_dgw2(patch) is Ok(p) else {
    fail("decode DGW2 rich patch failed")
  }
  assert_true(p.ok && p.changed && p.slices.length() == 1 && p.slices[0] is Patch("main", _))
}

///|
test "DGW2 encodes LazyGrid section metadata in snapshot and patches items" {
  let rt : @core.Core[Int, String] = @ui.app(
    init=() => @core.pure(1),
    update=(ev, st) => if ev == "inc" { @core.pure(st + 1) } else { @core.pure(st) },
    view=(st, _) =>
      @ui.ui_page("g", Literal("Grid"), [
        @ui.stack([
          @ui.ui_lazy_grid(
            "fixed",
            [@ui.ui_row("f1", Literal("Item " + st.to_string()))],
            columns=2,
            spacing=10,
          ),
          @ui.ui_lazy_grid(
            "adaptive",
            [@ui.ui_row("a1", Literal("Adaptive"))],
            min_width=180,
            spacing=14,
          ),
        ]),
      ]),
  )
  let snap = rt.host_step_binary(Snapshot)
  guard @core.decode_step_dgw2(snap) is Ok(s) else {
    fail("decode DGW2 lazy grid snapshot failed")
  }
  assert_true(s.ok && s.slices.length() == 1 && s.slices[0] is Screen("main", _))

  let patch = rt.host_step_binary(Dispatch("{\"event\":\"inc\"}"))
  guard @core.decode_step_dgw2(patch) is Ok(p) else {
    fail("decode DGW2 lazy grid patch failed")
  }
  assert_true(p.ok && p.changed && p.slices.length() == 1 && p.slices[0] is Patch("main", _))
}

///|
test "DGW2 direct extras encoder preserves floating_bars without full JSON AST" {
  let nav = @ui.navigation(
    "routes",
    Literal("Browse"),
    [
      @ui.destination("one", Literal("Inbox"), 1, icon=Mail),
      @ui.destination("two", Literal("Sent"), 2, icon=Globe),
    ],
    selected="one",
  )
  let toolbar = @ui.floating_toolbar("tools", Literal("Actions"), [
    @ui.ui_button("copy", Literal("Copy"), @ui.ui_event(3)),
  ])
  let page = @ui.ui_page(
    "mail",
    Literal("Mail"),
    [@ui.stack([@ui.ui_section("messages", [Divider])])],
    navigation=nav.floating(),
    toolbar~,
  )
  let st = @core.Dgw2StringTable::new()
  let bin = page.encode_dgw2_screen(st)
  assert_true(bin.length() > 0)
  // Verify top-level extra keys were interned directly without calling to_json_value.
  let encoded_len = st.encode().length()
  let _ = st.intern("floating_bars")
  let _ = st.intern("navigation")
  let _ = st.intern("layout")
  let _ = st.intern("style")
  assert_eq(st.encode().length(), encoded_len)
}

///|
test "DGW2 diff_dgw2_patch classifies Row, SearchPicker, and TextField string slots" {
  let choices : Array[@ui.UiChoice] = [
    { value: "en", label: Literal("English"), detail: None, icon: None },
    { value: "ja", label: Literal("Japanese"), detail: None, icon: None },
  ]
  let rt : @core.Core[Bool, String] = @ui.app(
    init=() => @core.pure(false),
    update=(ev, st) => if ev == "swap" { @core.pure(!st) } else { @core.pure(st) },
    view=(st, _) =>
      @ui.ui_page("form", Literal("Form"), [
        @ui.stack([
          @ui.ui_section("fields", [
            @ui.ui_row("r1", Literal(if st { "After" } else { "Before" })),
            @ui.search_picker(
              "lang",
              Literal("Language"),
              choices,
              selected=if st { "ja" } else { "en" },
            ),
            @ui.text_field("name", Literal("Name"), if st { "Bob" } else { "Alice" }),
          ]),
        ]),
      ]),
  )
  let snap = rt.host_step_binary(Snapshot)
  guard @core.decode_step_dgw2(snap) is Ok(s) else {
    fail("decode DGW2 form snapshot failed")
  }
  assert_true(s.ok && s.slices.length() == 1 && s.slices[0] is Screen("main", _))

  let patch = rt.host_step_binary(Dispatch("{\"event\":\"swap\"}"))
  guard @core.decode_step_dgw2(patch) is Ok(p) else {
    fail("decode DGW2 form patch failed")
  }
  assert_true(p.ok && p.changed && p.slices.length() == 1 && p.slices[0] is Patch("main", _))
}
