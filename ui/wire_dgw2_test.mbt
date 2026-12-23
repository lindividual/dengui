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
  let expected_snapshot_golden = "REdXMgIBAwAKVgAAAA4EbWFpbglkZ3cyLWRlbW8IU2V0dGluZ3MIbWFpbl9zZWMGdm9sdW1lBlZvbHVtZQMyNSUDci0xBUFscGhhA3ItMgRCZXRhA3ItMwVHYW1tYQRmZWVkAQQAAAABAAAAAgQAAAAAAAAAAwQAAAAAAAAABAQAAABtYWluDKIAAAAAAQACAAIGAQMABAEBBAAFAAAAAAAAOUAAAAAAAAAAAAAAAAAAAFlAAAAAAAAA8D8ABgAABwAIAAAACQAKAAAACwAMAAAN7fLzAP///wAqLRUAZ2lZAFNiFAAXGBAAJygbAO718QDBxLMAzeWRABAAAAAUAAAAFAAAAGgBAAAQBAAAyAAAAAABAQAAAAEAAABoAQAAyAAAAAEBAAAAAGQAAAAZAgAAAAgA"
  assert_eq(encode_base64_for_test(snap), expected_snapshot_golden)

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
test "DGW2 encodes style, layout, navigation, and floating_bars natively without extras" {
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
  guard @core.decode_dgw2_string_table(st.encode()) is Ok(strings) else {
    fail("DGW2 string table decode failed")
  }
  // None of the promoted top-level keys should be interned into the string table.
  assert_false(strings.contains("floating_bars"))
  assert_false(strings.contains("navigation"))
  assert_false(strings.contains("layout"))
  assert_false(strings.contains("style"))
  let rd = @core.Dgw2Reader::new(bin)
  assert_eq(rd.read_str_ref(strings), Ok("mail"))
  assert_eq(rd.read_u8(), Ok(b'\x00'))
  assert_eq(rd.read_str_ref(strings), Ok("Mail"))
  assert_eq(rd.read_u8(), Ok(b'\x00'))
  // flags = style (512) | layout (1024) | navigation (2048) | floating_bars (4096) = 7680
  assert_eq(rd.read_u16_le(), Ok(7680))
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

///|
test "DGW2 encodes Picker, Menu, and Table natively without JSON AST fallback" {
  let picker : @ui.UiItem = Picker(
    id="p1",
    title=Literal("View"),
    style=Menu,
    selected="grid",
    options=[
      { value: "grid", label: Literal("Grid"), action: @ui.ui_event(1), },
      { value: "list", label: Literal("List"), action: @ui.ui_event(2), },
    ],
  )
  let menu : @ui.UiItem = Menu(
    id="m1",
    title=Literal("More"),
    icon=Some(Settings),
    disabled=false,
    actions=[
      @ui.ui_button("b1", Literal("Export"), @ui.ui_event(3), role=Primary),
    ],
    content=None,
  )
  let table : @ui.UiItem = Table(
    id="t1",
    title=Literal("Orders"),
    columns=[
      @ui.table_column("c_sym", Literal("Symbol"), sortable=true),
      @ui.table_column(
        "c_px",
        Literal("Price"),
        align=End,
        sortable=true,
        width=120,
      ),
    ],
    rows=[
      @ui.table_row("row1", [Literal("AAPL"), Literal("192.50")]),
      @ui.table_row("row2", [Literal("MSFT"), Literal("420.10")]),
    ],
    sort=Some(@ui.table_sort("c_px", Descending)),
    striped=true,
  )
  let page = @ui.ui_page("native-items", Literal("Catalog"), [
    @ui.stack([@ui.ui_section("sec1", [picker, menu, table])]),
  ])
  let st = @core.Dgw2StringTable::new()
  let bin = page.encode_dgw2_screen(st)
  let json_len = page.to_json_string().length()
  assert_true(bin.length() > 0 && bin.length() < json_len)
  // Read the actual screen payload. The layout metadata may legitimately
  // intern "columns", so a string-table key cannot identify item fallback.
  guard @core.decode_dgw2_string_table(st.encode()) is Ok(strings) else {
    fail("DGW2 string table decode failed")
  }
  let rd = @core.Dgw2Reader::new(bin)
  fn literal(expected : String) -> Unit raise {
    assert_eq(rd.read_u8(), Ok(b'\x00'))
    assert_eq(rd.read_str_ref(strings), Ok(expected))
  }
  fn event(expected : Int32) -> Unit raise {
    assert_eq(rd.read_u8(), Ok(b'\x01'))
    assert_eq(
      rd.read_bval(strings),
      Ok(Json::object({ "event": Json(expected) })),
    )
  }
  assert_eq(rd.read_str_ref(strings), Ok("native-items"))
  literal("Catalog")
  assert_eq(rd.read_u8(), Ok(b'\x00')) // large title
  assert_eq(rd.read_u16_le(), Ok(1536)) // native style (512) | layout (1024), no extras
  assert_eq(rd.read_uvarint(), Ok(1))
  assert_eq(rd.read_str_ref(strings), Ok("sec1"))
  assert_eq(rd.read_u8(), Ok(b'\x00')) // no section extras
  assert_eq(rd.read_uvarint(), Ok(3))

  // Picker: native tag, selection, options, and event envelopes.
  assert_eq(rd.read_u8(), Ok(b'\x0C'))
  assert_eq(rd.read_str_ref(strings), Ok("p1"))
  literal("View")
  assert_eq(rd.read_u8(), Ok(b'\x01')) // menu style
  assert_eq(rd.read_str_ref(strings), Ok("grid"))
  assert_eq(rd.read_uvarint(), Ok(2))
  assert_eq(rd.read_str_ref(strings), Ok("grid"))
  literal("Grid")
  event(1)
  assert_eq(rd.read_str_ref(strings), Ok("list"))
  literal("List")
  event(2)

  // Menu: native tag, icon, and primary button action.
  assert_eq(rd.read_u8(), Ok(b'\x0D'))
  assert_eq(rd.read_u8(), Ok(b'\x01')) // icon present
  assert_eq(rd.read_str_ref(strings), Ok("m1"))
  literal("More")
  assert_eq(rd.read_u8(), Ok(b'\x01')) // builtin icon
  assert_eq(rd.read_u8(), Ok(b'\x10')) // settings
  assert_eq(rd.read_uvarint(), Ok(1))
  assert_eq(rd.read_u8(), Ok(b'\x00')) // button flags
  assert_eq(rd.read_str_ref(strings), Ok("b1"))
  literal("Export")
  assert_eq(rd.read_u8(), Ok(b'\x00')) // primary role
  event(3)

  // Table: native tag, sortable columns, rows, and sort direction.
  assert_eq(rd.read_u8(), Ok(b'\x0E'))
  assert_eq(rd.read_u8(), Ok(b'\x03')) // sort and striped
  assert_eq(rd.read_str_ref(strings), Ok("t1"))
  literal("Orders")
  assert_eq(rd.read_uvarint(), Ok(2))
  assert_eq(rd.read_u8(), Ok(b'\x01')) // sortable
  assert_eq(rd.read_str_ref(strings), Ok("c_sym"))
  literal("Symbol")
  assert_eq(rd.read_u8(), Ok(b'\x07')) // sortable, width, alignment
  assert_eq(rd.read_str_ref(strings), Ok("c_px"))
  literal("Price")
  assert_eq(rd.read_u8(), Ok(b'\x02')) // end alignment
  assert_eq(rd.read_i32_le(), Ok(120))
  assert_eq(rd.read_uvarint(), Ok(2))
  for row in [("row1", "AAPL", "192.50"), ("row2", "MSFT", "420.10")] {
    assert_eq(rd.read_u8(), Ok(b'\x00')) // no row action or cell slots
    assert_eq(rd.read_str_ref(strings), Ok(row.0))
    assert_eq(rd.read_uvarint(), Ok(2))
    literal(row.1)
    literal(row.2)
  }
  assert_eq(rd.read_str_ref(strings), Ok("c_px"))
  assert_eq(rd.read_u8(), Ok(b'\x01')) // descending
  assert_eq(rd.read_uvarint(), Ok(0)) // no sheets
  // Native style: light(5*i32) + dark(5*i32) + 6*i32 + serif(u8)
  assert_eq(rd.read_i32_le(), Ok(0xf3f2ed))
  for _ in 0..<9 {
    let _ = rd.read_i32_le()
  }
  assert_eq(rd.read_i32_le(), Ok(16)) // inset
  assert_eq(rd.read_i32_le(), Ok(20)) // gap
  assert_eq(rd.read_i32_le(), Ok(20)) // radius
  assert_eq(rd.read_i32_le(), Ok(360)) // min_column
  assert_eq(rd.read_i32_le(), Ok(1040)) // max_width
  assert_eq(rd.read_i32_le(), Ok(200)) // motion_ms
  assert_eq(rd.read_u8(), Ok(b'\x00')) // serif = false
  // Native layout: 1 group (stack)
  assert_eq(rd.read_uvarint(), Ok(1))
  assert_eq(rd.read_i32_le(), Ok(1)) // count
  assert_eq(rd.read_i32_le(), Ok(1)) // columns
  assert_eq(rd.read_i32_le(), Ok(360)) // min_column
  assert_eq(rd.read_i32_le(), Ok(200)) // motion.ms
  assert_eq(rd.read_u8(), Ok(b'\x01')) // EaseOut
  assert_eq(rd.read_u8(), Ok(b'\x01')) // fade = true
  assert_eq(rd.read_i32_le(), Ok(0)) // rise
  assert_eq(rd.read_i32_le(), Ok(100)) // scale
  assert_eq(rd.remaining(), 0)
}

///|
fn encode_base64_for_test(data : Bytes) -> String {
  let alphabet : Array[Char] = [
    'A', 'B', 'C', 'D', 'E', 'F', 'G', 'H', 'I', 'J', 'K', 'L', 'M', 'N', 'O',
    'P', 'Q', 'R', 'S', 'T', 'U', 'V', 'W', 'X', 'Y', 'Z', 'a', 'b', 'c', 'd',
    'e', 'f', 'g', 'h', 'i', 'j', 'k', 'l', 'm', 'n', 'o', 'p', 'q', 'r', 's',
    't', 'u', 'v', 'w', 'x', 'y', 'z', '0', '1', '2', '3', '4', '5', '6', '7',
    '8', '9', '+', '/',
  ]
  let out = StringBuilder()
  let len = data.length()
  let mut i = 0
  while i < len {
    let b0 = data[i].to_int()
    let has1 = i + 1 < len
    let has2 = i + 2 < len
    let b1 = if has1 { data[i + 1].to_int() } else { 0 }
    let b2 = if has2 { data[i + 2].to_int() } else { 0 }
    out.write_char(alphabet[(b0 >> 2) & 0x3F])
    out.write_char(alphabet[((b0 & 0x03) << 4) | ((b1 >> 4) & 0x0F)])
    if has1 {
      out.write_char(alphabet[((b1 & 0x0F) << 2) | ((b2 >> 6) & 0x03)])
    } else {
      out.write_char('=')
    }
    if has2 {
      out.write_char(alphabet[b2 & 0x3F])
    } else {
      out.write_char('=')
    }
    i += 3
  }
  out.to_string()
}

///|
test "DGW2 snapshot_native_items matches cross-host golden fixture byte-for-byte" {
  let picker : @ui.UiItem = Picker(
    id="p1",
    title=Literal("View"),
    style=Menu,
    selected="grid",
    options=[
      { value: "grid", label: Literal("Grid"), action: @ui.ui_event(1), },
      { value: "list", label: Literal("List"), action: @ui.ui_event(2), },
    ],
  )
  let menu : @ui.UiItem = Menu(
    id="m1",
    title=Literal("More"),
    icon=Some(Settings),
    disabled=false,
    actions=[
      @ui.ui_button("b1", Literal("Export"), @ui.ui_event(3), role=Primary),
    ],
    content=None,
  )
  let table : @ui.UiItem = Table(
    id="t1",
    title=Literal("Orders"),
    columns=[
      @ui.table_column("c_sym", Literal("Symbol"), sortable=true),
      @ui.table_column(
        "c_px",
        Literal("Price"),
        align=End,
        sortable=true,
        width=120,
      ),
    ],
    rows=[
      @ui.table_row("row1", [Literal("AAPL"), Literal("192.50")]),
      @ui.table_row("row2", [Literal("MSFT"), Literal("420.10")]),
    ],
    sort=Some(@ui.table_sort("c_px", Descending)),
    striped=true,
  )
  let rt : @core.Core[Int, Int] = @ui.app(
    init=() => @core.pure(0),
    update=(_, st) => @core.pure(st),
    view=(_, _) =>
      @ui.ui_page("native-items", Literal("Catalog"), [
        @ui.stack([@ui.ui_section("sec1", [picker, menu, table])]),
      ]),
  )
  let frame = rt.host_step_binary(Snapshot)
  let expected_golden = "REdXMgIBAwAKmAAAABsEbWFpbgxuYXRpdmUtaXRlbXMHQ2F0YWxvZwRzZWMxAnAxBFZpZXcEZ3JpZARHcmlkBWV2ZW50BGxpc3QETGlzdAJtMQRNb3JlAmIxBkV4cG9ydAJ0MQZPcmRlcnMFY19zeW0GU3ltYm9sBGNfcHgFUHJpY2UEcm93MQRBQVBMBjE5Mi41MARyb3cyBE1TRlQGNDIwLjEwAQQAAAABAAAAAgQAAAAAAAAAAwQAAAAAAAAABAQAAABtYWluDMEAAAAAAQACAAAGAQMAAwwEAAUBBgIGAAcBCAEIAwEAAAAJAAoBCAEIAwIAAAANAQsADAEQAQANAA4AAQgBCAMDAAAADgMPABACAREAEgcTABQCeAAAAAIAFQIAFgAXABgCABkAGhMBAO3y8wD///8AKi0VAGdpWQBTYhQAFxgQACcoGwDu9fEAwcSzAM3lkQAQAAAAFAAAABQAAABoAQAAEAQAAMgAAAAAAQEAAAABAAAAaAEAAMgAAAABAQAAAABkAAAAGQIAAAAIAA=="
  assert_eq(encode_base64_for_test(frame), expected_golden)
}

///|
test "DGW2 encodes Row.accessory and screen fields natively and matches golden fixture" {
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
  let detail : @ui.UiSheet = {
    id: "detail",
    title: Literal("Details"),
    sections: [@ui.ui_section("detail_sec", [Divider])],
  }
  let make_page = fn() -> @ui.UiLayout {
    @ui.ui_page(
      "native-screen",
      Literal("Workspace"),
      [
        @ui.stack([
          @ui.ui_section("items", [
            @ui.ui_row("r_chev", Literal("Open"), accessory=Chevron),
            @ui.ui_row("r_chk", Literal("Done"), accessory=Checkmark),
            @ui.ui_row("r_badge", Literal("Alerts"), accessory=Badge(Literal("3"))),
          ]),
        ]),
      ],
      navigation=nav.floating(),
      toolbar~,
    ).present_sheet(detail, on_dismiss=9, placement=Bottom)
  }

  // 1. Strict binary-boundary check on Row.accessory + promoted screen fields.
  let st = @core.Dgw2StringTable::new()
  let bin = make_page().encode_dgw2_screen(st)
  guard @core.decode_dgw2_string_table(st.encode()) is Ok(strings) else {
    fail("DGW2 string table decode failed")
  }
  assert_false(strings.contains("chevron"))
  assert_false(strings.contains("checkmark"))
  assert_false(strings.contains("badge"))
  assert_false(strings.contains("presentation"))
  assert_false(strings.contains("floating_bars"))
  let rd = @core.Dgw2Reader::new(bin)
  assert_eq(rd.read_str_ref(strings), Ok("native-screen"))
  assert_eq(rd.read_u8(), Ok(b'\x00'))
  assert_eq(rd.read_str_ref(strings), Ok("Workspace"))
  assert_eq(rd.read_u8(), Ok(b'\x00'))
  // flags = style(512) | layout(1024) | navigation(2048) | floating_bars(4096) | presentation(8192) = 15872
  assert_eq(rd.read_u16_le(), Ok(15872))

  // 2. Byte-for-byte cross-host golden fixture match.
  let rt : @core.Core[Int, Int] = @ui.app(
    init=() => @core.pure(0),
    update=(_, st) => @core.pure(st),
    view=(_, _) => make_page(),
  )
  let frame = rt.host_step_binary(Snapshot)
  let expected_golden = "REdXMgIBAwAKrAAAABoEbWFpbg1uYXRpdmUtc2NyZWVuCVdvcmtzcGFjZQZyb3V0ZXMGQnJvd3NlA29uZQVJbmJveAVldmVudAN0d28EU2VudAV0b29scwdBY3Rpb25zBGNvcHkEQ29weQVpdGVtcwZyX2NoZXYET3BlbgVyX2NoawREb25lB3JfYmFkZ2UGQWxlcnRzATMGZGV0YWlsB0RldGFpbHMKZGV0YWlsX3NlYwZib3R0b20BBAAAAAEAAAACBAAAAAAAAAADBAAAAAAAAAAEBAAAAG1haW4MDAEAAAABAAIAAD4DAwEABAIIAQUABgEBCAEHAwEAAAABFQgBCAAJAQEIAQcDAgAAAAECCgEACwEIAAwADQEBCAEHAwMAAAAOAAMAQA8AEAABAEARABIAAgBAEwAUAAMAFQEWABcBGAABCu3y8wD///8AKi0VAGdpWQBTYhQAFxgQACcoGwDu9fEAwcSzAM3lkQAQAAAAFAAAABQAAABoAQAAEAQAAMgAAAAAAwEAAAABAAAAaAEAAAAAAAABAAAAAABkAAAAAQAAAAEAAABoAQAAAAAAAAEAAAAAAGQAAAABAAAAAQAAAGgBAADIAAAAAQEAAAAAZAAAAAEDBQAAAAAZAwMKAhYIAQcDCQAAAAEZAgAAAAgA"
  assert_eq(encode_base64_for_test(frame), expected_golden)
}

///|
test "DGW2 encodes route, motion_theme, sheet_rows, shortcuts, nav_stack, and popover natively without extras" {
  let nav : @navigation.Navigation[String, String, String] = @navigation.Navigation::new(
    "main",
    "root",
  ).push("detail")
  let route = nav.projection()
  let theme = @motion.MotionTheme::new(route_ms=300, card_ms=400, corner=18)
  let sheet : @ui.UiSheet = {
    id: "history",
    title: Literal("History"),
    sections: [@ui.ui_section("hsec", [Divider])],
  }
  let shortcut = @ui.ui_shortcut(
    "sc1",
    "k",
    @ui.ui_event(11),
    modifiers=[Primary, Shift],
    label=Literal("Search"),
    allow_in_input=true,
  )
  let nav_stack = @ui.ui_nav_stack(
    [@ui.ui_nav_entry("d1", Literal("Detail"), [@ui.ui_section("dsec", [Divider])])],
    on_pop=@ui.ui_event(12),
  )
  let popover = @ui.ui_popover(
    "pop1",
    "anchor_btn",
    [@ui.ui_section("psec", [Divider])],
    on_dismiss=@ui.ui_event(13),
    edge=Trailing,
  )
  let page = @ui.ui_page(
    "ext-screen",
    Literal("Extended"),
    [@ui.stack([@ui.ui_section("s1", [Divider])])],
    sheets=[sheet],
    route~,
    allows_exit=true,
    motion_theme=theme,
    sheet_rows={ "history": "entries" },
    shortcuts=[shortcut],
  ).nav_stack(nav_stack).present_popover(popover)

  let st = @core.Dgw2StringTable::new()
  let bin = page.encode_dgw2_screen(st)
  guard @core.decode_dgw2_string_table(st.encode()) is Ok(strings) else {
    fail("DGW2 string table decode failed")
  }
  assert_false(strings.contains("route"))
  assert_false(strings.contains("allows_exit"))
  assert_false(strings.contains("motion_theme"))
  assert_false(strings.contains("sheet_rows"))
  assert_false(strings.contains("shortcuts"))
  assert_false(strings.contains("nav_stack"))
  assert_false(strings.contains("popover"))

  let rd = @core.Dgw2Reader::new(bin)
  assert_eq(rd.read_str_ref(strings), Ok("ext-screen"))
  assert_eq(rd.read_u8(), Ok(b'\x00'))
  assert_eq(rd.read_str_ref(strings), Ok("Extended"))
  assert_eq(rd.read_u8(), Ok(b'\x00'))
  // flags = style(512) | layout(1024) | has_ext(16384) = 17920 (no extras bit 128)
  assert_eq(rd.read_u16_le(), Ok(17920))
  // 1 section
  assert_eq(rd.read_uvarint(), Ok(1))
  assert_eq(rd.read_str_ref(strings), Ok("s1"))
  assert_eq(rd.read_u8(), Ok(b'\x00'))
  assert_eq(rd.read_uvarint(), Ok(1))
  assert_eq(rd.read_u8(), Ok(b'\x0A'))
  // 1 sheet
  assert_eq(rd.read_uvarint(), Ok(1))
  assert_eq(rd.read_str_ref(strings), Ok("history"))
  assert_eq(rd.read_u8(), Ok(b'\x00'))
  assert_eq(rd.read_str_ref(strings), Ok("History"))
  assert_eq(rd.read_uvarint(), Ok(1))
  assert_eq(rd.read_str_ref(strings), Ok("hsec"))
  assert_eq(rd.read_u8(), Ok(b'\x00'))
  assert_eq(rd.read_uvarint(), Ok(1))
  assert_eq(rd.read_u8(), Ok(b'\x0A'))
  // style
  for _ in 0..<16 {
    let _ = rd.read_i32_le()
  }
  let _ = rd.read_u8()
  // layout (1 group)
  assert_eq(rd.read_uvarint(), Ok(1))
  for _ in 0..<4 {
    let _ = rd.read_i32_le()
  }
  let _ = rd.read_u8()
  let _ = rd.read_u8()
  let _ = rd.read_i32_le()
  let _ = rd.read_i32_le()
  // ext_flags = 63 (all 6 fields)
  assert_eq(rd.read_u8(), Ok(b'\x3F'))
  // bit 0: route + allows_exit
  assert_eq(rd.read_u8(), Ok(b'\x02'))
  assert_eq(rd.read_i32_le(), Ok(route.version))
  assert_eq(rd.read_i32_le(), Ok(route.tab))
  assert_eq(rd.read_uvarint(), Ok(2))
  assert_eq(rd.read_i32_le(), Ok(route.path[0]))
  assert_eq(rd.read_i32_le(), Ok(route.path[1]))
  assert_eq(rd.read_uvarint(), Ok(2))
  assert_eq(rd.read_i32_le(), Ok(route.retained[0]))
  assert_eq(rd.read_i32_le(), Ok(route.retained[1]))
  // bit 1: motion_theme
  assert_eq(rd.read_i32_le(), Ok(300))
  assert_eq(rd.read_i32_le(), Ok(theme.tab_ms))
  assert_eq(rd.read_i32_le(), Ok(400))
  assert_eq(rd.read_i32_le(), Ok(theme.fade_ms))
  assert_eq(rd.read_i32_le(), Ok(theme.press_ms))
  assert_eq(rd.read_i32_le(), Ok(theme.release_ms))
  assert_eq(rd.read_i32_le(), Ok(theme.press_percent))
  assert_eq(rd.read_i32_le(), Ok(theme.parallax_percent))
  assert_eq(rd.read_i32_le(), Ok(18))
  // bit 2: sheet_rows
  assert_eq(rd.read_uvarint(), Ok(1))
  assert_eq(rd.read_str_ref(strings), Ok("history"))
  assert_eq(rd.read_str_ref(strings), Ok("entries"))
  // bit 3: shortcuts
  assert_eq(rd.read_uvarint(), Ok(1))
  assert_eq(rd.read_u8(), Ok(b'\x03'))
  assert_eq(rd.read_str_ref(strings), Ok("sc1"))
  assert_eq(rd.read_str_ref(strings), Ok("k"))
  assert_eq(rd.read_uvarint(), Ok(2))
  assert_eq(rd.read_u8(), Ok(b'\x00'))
  assert_eq(rd.read_u8(), Ok(b'\x01'))
  assert_eq(rd.read_u8(), Ok(b'\x01'))
  assert_eq(rd.read_bval(strings), Ok(Json::object({ "event": Json(11) })))
  assert_eq(rd.read_u8(), Ok(b'\x00'))
  assert_eq(rd.read_str_ref(strings), Ok("Search"))
  // bit 4: nav_stack
  assert_eq(rd.read_uvarint(), Ok(1))
  assert_eq(rd.read_str_ref(strings), Ok("d1"))
  assert_eq(rd.read_u8(), Ok(b'\x00'))
  assert_eq(rd.read_str_ref(strings), Ok("Detail"))
  assert_eq(rd.read_uvarint(), Ok(1))
  assert_eq(rd.read_str_ref(strings), Ok("dsec"))
  assert_eq(rd.read_u8(), Ok(b'\x00'))
  assert_eq(rd.read_uvarint(), Ok(1))
  assert_eq(rd.read_u8(), Ok(b'\x0A'))
  assert_eq(rd.read_u8(), Ok(b'\x01'))
  assert_eq(rd.read_bval(strings), Ok(Json::object({ "event": Json(12) })))
  // bit 5: popover
  assert_eq(rd.read_str_ref(strings), Ok("pop1"))
  assert_eq(rd.read_str_ref(strings), Ok("anchor_btn"))
  assert_eq(rd.read_u8(), Ok(b'\x03'))
  assert_eq(rd.read_uvarint(), Ok(1))
  assert_eq(rd.read_str_ref(strings), Ok("psec"))
  assert_eq(rd.read_u8(), Ok(b'\x00'))
  assert_eq(rd.read_uvarint(), Ok(1))
  assert_eq(rd.read_u8(), Ok(b'\x0A'))
  assert_eq(rd.read_u8(), Ok(b'\x01'))
  assert_eq(rd.read_bval(strings), Ok(Json::object({ "event": Json(13) })))
  assert_eq(rd.remaining(), 0)
}
