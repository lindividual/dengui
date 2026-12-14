///|
test "graphic roundtrip, snapshot isolation, labels and compact content" {
  let points = [(0, 0), (1000, 1000)]
  let ink = @ui.paint(0x0b5345, dark=0x80bbbb, opacity=90)
  let shapes = [@ui.stroke(points, ink), @ui.dot(0, 0, ink)]
  points[0] = (-1, 0)
  guard @ui.graphic("path", Key("path.title", {}), Key("path.desc", {}), shapes)
    is Ok(item) else {
    fail("graphic")
  }
  shapes.clear()
  assert_eq(@ui.UiItem::from_json_value(item.to_json_value()), Ok(item))
  let screen = @ui.ui_screen("page", Literal("Page"), [
    @ui.ui_section("card", [item]),
  ])
  assert_eq(@ui.collect_i18n_keys(screen), ["path.title", "path.desc"])
  let session = @ui.UiSession::new()
  assert_eq(session.present(screen), Ok(()))
  let content = session.command({ "cmd": "content" })
  assert_true(
    content
    is {
      "items": [
        {
          "item": { "kind": "graphic", "id": "path", "shape_count": 2, .. },
          ..
        },
      ],
      ..
    },
  )
  assert_false(content.stringify().contains("points"))
  assert_false(
    @ui.audit_safety(
      @ui.ui_screen("page", Literal("Page"), [
        @ui.ui_section("card", [item, item]),
      ]),
    ).is_empty(),
  )
}

///|
test "square markers keep the dot wire format and obey the marker bounds" {
  let paint = @ui.paint(0)
  let item = @ui.graphic("chart", Literal("Compare"), Literal("Two series"), [
    @ui.dot(100, 240, paint, radius=0),
    @ui.square_marker(900, 240, paint, radius=33),
    @ui.stroke([(100, 240), (900, 240)], paint),
  ]).unwrap()
  let wire = item.to_json_value()
  assert_eq(@ui.UiItem::from_json_value(wire), Ok(item))
  guard wire
    is {
      "graphic": {
        "shapes": [
          { "kind": "dot", "size": 1, .. },
          Object(marker),
          Object(line),
        ],
        ..
      },
      ..
    } else {
    fail("layers")
  }
  assert_true(Json(marker) is { "kind": "dot", "size": 32, "square": true, .. })
  marker["square"] = "true"
  assert_true(@ui.UiItem::from_json_value(wire) is Err(_))
  marker.remove("square")
  assert_true(@ui.UiItem::from_json_value(wire) is Ok(_))
  line["square"] = true
  assert_true(@ui.UiItem::from_json_value(wire) is Err(_))
}

///|
test "chart coordinates do not overflow or lose signed data" {
  for kind in [@ui.UiChartKind::Line, Area, Bars] {
    for
      values in [
        [0],
        [3, 3],
        [-2147483648, 0, 2147483647],
        [-5, 0, 10, -1],
        Array::makei(256, i => i - 128),
      ] {
      let samples = values.copy()
      guard @ui.chart("data", Literal("Y"), Literal("X"), samples, kind~)
        is Ok(item) else {
        fail("chart")
      }
      samples.clear()
      let wire = item.to_json_value()
      assert_eq(@ui.UiItem::from_json_value(wire), Ok(item))
      guard wire is { "graphic": { "values": nums, .. }, .. } else {
        fail("chart values")
      }
      assert_eq(nums, Json(values))
    }
  }
  for bad in [[], Array::make(257, 0)] {
    assert_true(@ui.chart("bad", Literal("Y"), Literal("X"), bad) is Err(_))
  }
  for range in [(3, 3), (1, 10), (0, 9)] {
    assert_true(
      @ui.chart("bars", Literal("Y"), Literal("X"), [3, 10], range~, kind=Bars)
      is Err(_),
    )
  }
}

///|
test "invalid or oversized graphics fail without replacing the visible screen" {
  let ink = @ui.paint(0)
  for
    bad in [
      [],
      [@ui.stroke([(1, 1)], ink)],
      [@ui.fill([(0, 0), (1, 1)], ink)],
      [@ui.dot(-1, 0, ink)],
      [@ui.dot(0, 1001, ink)],
      [@ui.stroke(Array::make(4097, (0, 0)), ink)],
      Array::make(513, @ui.dot(1, 1, ink)),
    ] {
    assert_true(@ui.graphic("g", Literal("Y"), Literal("X"), bad) is Err(_))
  }
  let item = @ui.graphic("path", Literal("Y"), Literal("X"), [
    @ui.dot(1, 1, ink),
  ]).unwrap()
  let screen = @ui.ui_screen("page", Literal("Page"), [
    @ui.ui_section("card", [item]),
  ])
  let session = @ui.UiSession::new()
  assert_eq(session.present(screen), Ok(()))
  let invalid = screen.to_json_value()
  guard invalid
    is {
      "sections": [
        { "items": [{ "graphic": { "shapes": [Object(shape)], .. }, .. }], .. },
      ],
      ..
    } else {
    fail("shape")
  }
  shape["kind"] = "html"
  assert_true(session.present_json(invalid) is Err(_))
  assert_true(
    session.command({ "cmd": "state" }) is { "rev": 1, "screen": "page", .. },
  )
}

///|
test "graphic decoders require bounded integers and coordinate pairs" {
  let shape = @ui.dot(24, 60, @ui.paint(0))
  let item = @ui.graphic("plot", Literal("Title"), Literal("Description"), [
    shape,
  ]).unwrap()
  let wire = item.to_json_value()
  guard wire is { "graphic": Object(fields), .. } &&
    fields.get("shapes") is Some(Array([Object(layer)])) &&
    layer.get("paint") is Some(Object(paint)) else {
    fail("wire")
  }
  for
    point in [
      [Json(0)],
      [0, 0, 1],
      [0.1, 60],
      [1001, 60],
      [-1, 60],
      [4294967296.0, 0],
      ["1", 1],
    ] {
    layer["points"] = [Json::array(point)]
    assert_true(@ui.UiItem::from_json_value(wire) is Err(_))
  }
  layer["points"] = [[24, 60]]
  for bad in [Json(0), 1.5, 33, -4, "8"] {
    layer["size"] = bad
    assert_true(@ui.UiItem::from_json_value(wire) is Err(_))
  }
  layer["size"] = 4
  for bad in [Json(101), 1.5, -1, "90"] {
    paint["opacity"] = bad
    assert_true(@ui.UiItem::from_json_value(wire) is Err(_))
  }
  paint["opacity"] = 100
  for bad in [Json(47), 50.5, 481, -1, "48"] {
    fields["height"] = bad
    assert_true(@ui.UiItem::from_json_value(wire) is Err(_))
  }
  fields["height"] = 144
  for bad in [Json(0.5), 2147483648.0, -2147483649.0, "7"] {
    fields["values"] = [bad]
    assert_true(@ui.UiItem::from_json_value(wire) is Err(_))
  }
  fields["values"] = Json::null()
  assert_eq(@ui.UiItem::from_json_value(wire), Ok(item))
  fields.remove("values")
  assert_eq(@ui.UiItem::from_json_value(wire), Ok(item))
  for radius in [23, 24, 32] {
    let result = @ui.graphic(
      "short",
      Literal("A"),
      Literal("B"),
      [@ui.dot(10, 10, @ui.paint(0), radius~)],
      height=48,
    )
    assert_eq(result is Ok(_), radius < 24)
  }
}
