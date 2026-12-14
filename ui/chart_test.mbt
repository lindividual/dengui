///|
#derive(ToJson)
priv struct Reading {
  day : Double
  actual : Double
  plan : Double?
}

///|
fn comparison() -> @ui.UiItem {
  let rows : Array[Reading] = [
    { day: 1, actual: 4.5, plan: Some(6), },
    { day: 2, actual: 8.5, plan: Some(8), },
    { day: 4, actual: 7, plan: None, },
    { day: 6, actual: 9, plan: Some(10), },
    { day: 7, actual: 11, plan: Some(10), },
  ]
  @ui.chart(
    "sales",
    Literal("Daily sales"),
    Literal("Sales exceeded plan on day 7"),
    rows,
    x=r => r.day,
    series=[
      @ui.Series(
        r => r.actual,
        name="Sales",
        kind=Area,
        curve=Monotone,
        markers=true,
      ),
      @ui.Series(
        r => r.plan.unwrap(),
        name="Plan",
        defined=r => r.plan is Some(_),
        dashed=true,
      ),
    ],
    height=210,
    zoom=true,
    axes=true,
    legend=Bottom,
    tooltip=true,
    y_range=(0.0, 12.0),
    on_select=r => @ui.ui_event(r.day),
    x_format=x => "D" + x.to_int().to_string(),
  ).unwrap()
}

///|
test "chart fixture for all hosts" (t : @test.Test) {
  t.writeln(comparison().to_json_value().stringify())
  t.snapshot(filename="chart.json")
}

///|
test "project records, preserve gaps and expose data without drawing buffers" {
  let item = comparison()
  let wire = item.to_json_value()
  assert_eq(@ui.UiItem::from_json_value(wire), Ok(item))
  guard wire
    is {
      "graphic": {
        "chart": {
          "series": [
            { "name": "Sales", .. },
            { "values": [6, 8, Null, 10, 10], .. },
          ],
          "dashed": [_, _],
          "labels": Array(labels),
          "tips": [
            { "x": 168, .. },
            { "x": 294, .. },
            { "x": 548, "text": "D4 · Sales 7", .. },
            _,
            { "x": 928, .. },
          ],
          ..
        },
        ..
      },
      ..
    } else {
    fail(wire.stringify())
  }
  assert_true(labels.length() > 5)
  let session = @ui.UiSession::new()
  assert_eq(
    session.present(
      @ui.ui_screen("page", Literal("Page"), [@ui.ui_section("plots", [item])]),
    ),
    Ok(()),
  )
  let content = session.command({ "cmd": "content" })
  assert_true(
    content
    is {
      "items": [
        {
          "item": {
            "x": [1, 2, 4, 6, 7],
            "series": [{ "values": [4.5, 8.5, 7, 9, 11], .. }, _],
            ..
          },
          ..
        },
      ],
      ..
    },
  )
  assert_false(content.stringify().contains("tips"))
  assert_false(content.stringify().contains("points"))
}

///|
test "stack positive and negative bars independently and group other columns" {
  let item = @ui.chart(
    "bars",
    Literal("B"),
    Literal("S"),
    [2.0, -2.0],
    grid=false,
    series=[
      @ui.Series(v => v, kind=Bars, name="A", stack="net"),
      @ui.Series(v => v * 2.0, kind=Bars, name="B", stack="net"),
      @ui.Series(v => -v, kind=Bars, name="C"),
    ],
  ).unwrap()
  guard item.to_json_value()
    is {
      "graphic": {
        "shapes": [
          { "points": [[x, 500], [_, 353], _, _], .. },
          { "points": [[_, 500], [_, 647], _, _], .. },
          { "points": [[x2, 353], [_, 60], _, _], .. },
          { "points": [[_, 647], [_, 940], _, _], .. },
          { "points": [[x3, 500], [_, 647], _, _], .. },
          _,
        ],
        ..
      },
      ..
    } else {
    fail("stack positions")
  }
  assert_eq(x, x2)
  assert_true(x != x3)
}

///|
test "decimal samples, mixed scatter and stepped lines, labels and fixed bounds" {
  let simple = @ui.chart(
    "s",
    Literal("A"),
    Literal("B"),
    [0.125, 1.25],
    kind=Scatter,
    grid=false,
  ).unwrap()
  assert_true(
    simple.to_json_value()
    is {
      "graphic": {
        "chart": { "series": [{ "values": [0.125, 1.25], .. }], .. },
        "shapes": [{ "kind": "dot", .. }, { "kind": "dot", .. }],
        ..
      },
      ..
    },
  )
  let item = @ui.chart(
    "m",
    Literal("A"),
    Literal("B"),
    [0.5, 1.5],
    grid=false,
    labels=true,
    x_range=(-0.5, 1.5),
    y_range=(0.0, 2.0),
    legend=Top,
    series=[
      @ui.Series(v => v, name="S", kind=Scatter),
      @ui.Series(v => v, name="L", curve=Stepped),
    ],
    y_format=_ => "ok",
  ).unwrap()
  assert_true(
    item.to_json_value()
    is {
      "graphic": {
        "chart": {
          "legend": "top",
          "labels": [{ "text": "ok", .. }, _, _, _],
          ..
        },
        "shapes": [
          _,
          _,
          { "points": [[262, 738], [738, 738], [738, 334]], .. },
          ..,
        ],
        ..
      },
      ..
    },
  )
}

///|
test "invalid projections, chart ranges and wire metadata fail closed" {
  for
    bad in [
      @ui.chart("s", Literal("A"), Literal("B"), [1, 2], x=_ => 1.0),
      @ui.chart("s", Literal("A"), Literal("B"), [1, 2], series=[]),
      @ui.chart(
        "s",
        Literal("A"),
        Literal("B"),
        [1, 2],
        range=(0, 3),
        y_range=(0.0, 3.0),
      ),
      @ui.chart("s", Literal("A"), Literal("B"), [1, 2], x_range=(0.0, 0.5)),
      @ui.chart("s", Literal("A"), Literal("B"), [1, 2], series=[
        @ui.Series(_ => 1.0, name="bad", stack="a"),
      ]),
      @ui.chart("s", Literal("A"), Literal("B"), [1, 2], series=[
        @ui.Series(_ => 1.0, name="gap", defined=_ => false),
      ]),
    ] {
    assert_true(bad is Err(_))
  }
  for
    (key, value) in [
      ("dashed", Json([9999])),
      ("x", Json([3.0])),
      ("legend", Json("bad")),
      ("tips", Json([0])),
    ] {
    let raw = comparison().to_json_value()
    guard raw is { "graphic": { "chart": Object(fields), .. }, .. } else {
      fail("chart")
    }
    fields[key] = value
    assert_true(@ui.UiItem::from_json_value(raw) is Err(_))
  }
}

///|
test "chart selection participates in session revision checks" {
  let item = comparison()
  let session = @ui.UiSession::new()
  let screen = @ui.ui_screen("page", Literal("Page"), [
    @ui.ui_section("plots", [item]),
  ])
  assert_eq(session.present_json(screen.to_json_value()), Ok(()))
  assert_false(
    session.command({ "cmd": "content" }).stringify().contains("event_json"),
  )
  let select : Json = {
    "cmd": "activate",
    "id": "sales",
    "option": "2",
    "rev": 1,
  }
  assert_true(
    session.command(select)
    is { "ok": true, "event_json": { "event": 4, .. }, .. },
  )
  assert_true(session.command(select) is { "ok": false, .. })
  let raw = item.to_json_value()
  guard raw is { "graphic": { "actions": Array(actions), .. }, .. } else {
    fail("missing actions")
  }
  ignore(actions.pop())
  assert_true(@ui.UiItem::from_json_value(raw) is Err(_))
}

///|
test "secondary axis scales independently and formats tips in its own unit" {
  let chart = @ui.chart(
    "dual",
    Literal("Dual"),
    Literal("Summary"),
    [1.0, 2.0],
    series=[
      @ui.Series(v => v, name="USD"),
      @ui.Series(v => v * 50.0, name="Rate", right_axis=true),
    ],
    axes=true,
    intervals=2,
    tooltip=true,
    y_range=(0.0, 4.0),
    right_range=(0.0, 100.0),
    right_format=v => v.to_int().to_string() + "%",
  ).unwrap()
  assert_true(
    chart.to_json_value()
    is {
      "graphic": {
        "chart": {
          "tips": [_, { "text": "1 · USD 2 · Rate 100%", .. }],
          "labels": [
            _,
            _,
            _,
            { "text": "100%", "y": 60, .. },
            { "text": "50%", "y": 440, .. },
            { "text": "0%", "y": 820, .. },
            ..,
          ],
          ..
        },
        ..
      },
      ..
    },
  )
}

///|
test "stacked area shares its lower boundary" {
  let rows = [1.0, 2.0, 3.0]
  let chart = @ui.chart("a", Literal("A"), Literal("S"), rows, grid=false, series=[
    @ui.Series(v => v, name="A", kind=Area, stack="s"),
    @ui.Series(v => v, name="B", kind=Area, stack="s"),
  ]).unwrap()
  guard chart.to_json_value()
    is {
      "graphic": {
        "shapes": [
          _,
          { "points": [first, second, third], .. },
          _,
          _,
          { "points": [start, _, _, _, last, mid], .. },
          ..,
        ],
        ..
      },
      ..
    } else {
    fail("stacked geometry")
  }
  assert_eq(start, first)
  assert_eq(mid, second)
  assert_eq(last, third)
}

///|
test "zero bars without grid and bounded chart options" {
  assert_true(
    @ui.chart("zero", Literal("Z"), Literal("S"), [0, 0], kind=Bars, grid=false)
    is Ok(_),
  )
  assert_true(
    @ui.chart("x", Literal("X"), Literal("S"), [1], intervals=0) is Err(_),
  )
  assert_true(
    @ui.chart("x", Literal("X"), Literal("S"), [1], right_range=(1.0, 2.0))
    is Err(_),
  )
  assert_true(
    @ui.chart(
      "x",
      Literal("X"),
      Literal("S"),
      [1],
      series=Array::make(9, @ui.Series(_ => 1.0, name="a")),
    )
    is Err(_),
  )
  assert_true(
    @ui.chart("x", Literal("X"), Literal("S"), [1], series=[
      @ui.Series(_ => 0.0 / 0.0, name="bad"),
    ])
    is Err(_),
  )
}

///|
test "mixed columns and lines share a center and a finite fractional scale" {
  let chart = @ui.chart(
    "mixed",
    Literal("Mix"),
    Literal("Summary"),
    [0.1, 0.2],
    grid=false,
    tooltip=true,
    series=[
      @ui.Series(v => v, name="Base", kind=Bars),
      @ui.Series(v => v + 0.1, name="Total"),
    ],
  ).unwrap()
  assert_true(
    chart.to_json_value()
    is {
      "graphic": {
        "chart": {
          "tips": [
            { "x": 262, .. },
            { "x": 738, "text": "1 · Base 0.2 · Total 0.3", .. },
          ],
          ..
        },
        "shapes": [
          { "kind": "fill", .. },
          { "kind": "fill", .. },
          { "points": [[262, _], [738, _]], .. },
          ..,
        ],
        ..
      },
      ..
    },
  )
}

///|
test "compose custom shapes and labels in series coordinates" {
  let ink = @ui.paint(0x55aaaa)
  let item = @ui.chart(
    "layers",
    Literal("Signal"),
    Literal("Peak"),
    [1, 4, 2],
    layers=[
      Band(1, 2, ink),
      Data(0),
      Rule(3, ink),
      Draw(p => {
        let (x, y) = p.point(1, 4)
        [@ui.dot(x, y, ink)]
      }),
      Label(1, 4, "Peak"),
      Axes,
    ],
    zoom=true,
    max_zoom=4,
    zoom_y=true,
    pan=false,
    range=(0, 4),
  ).unwrap()
  let wire = item.to_json_value()
  assert_eq(@ui.UiItem::from_json_value(wire), Ok(item))
  guard wire
    is {
      "graphic": {
        "viewport": {
          "limit": 4,
          "vertical": true,
          "pan": false,
          "shapes": Array(modes),
          "labels": [3, 2, ..],
          ..
        },
        "chart": { "labels": [{ "x": x, "y": y, "text": "Peak", .. }, ..], .. },
        "shapes": [
          { "kind": "fill", .. },
          { "kind": "stroke", .. },
          _,
          _,
          _,
          { "kind": "dot", "points": [[a, b]], .. },
          ..,
        ],
        ..
      },
      ..
    } else {
    fail("missing custom layers")
  }
  assert_eq(x, a)
  assert_eq(y, b)
  assert_true(modes is [3, 3, 3, 3, 2, 3, 0, 1, ..])
  modes[0] = 4
  assert_true(@ui.UiItem::from_json_value(wire) is Err(_))
}

///|
test "reject incomplete or duplicate chart layers and invalid zoom limits" {
  let orders : Array[Array[@ui.UiChartLayer]] = [
    [Grid],
    [Data(1)],
    [Data(0), Data(0)],
    [AllSeries, Axes, Axes],
  ]
  for order in orders {
    assert_true(
      @ui.chart("x", Literal("X"), Literal("S"), [1, 2], layers=order) is Err(_),
    )
  }
  for limit in [1.0, 65.0] {
    assert_true(
      @ui.chart(
        "x",
        Literal("X"),
        Literal("S"),
        [1, 2],
        zoom=true,
        max_zoom=limit,
      )
      is Err(_),
    )
  }
}
