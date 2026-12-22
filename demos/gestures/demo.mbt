///|
#derive(Eq)
pub struct Model {
  page : Int32
  count : Int32
  last : String
  previous : String
}

///|
fn view(m : Model) -> @ui.UiLayout {
  let card = @ui.column(
      [
        @ui.text(
          "tag",
          Literal("01   /   CARD"),
          weight=700,
          color=@ui.paint(0x94ead7),
        ),
        @ui.text(
          "name",
          Literal("Drag me sideways"),
          size=22,
          weight=700,
          color=@ui.paint(0xffffff),
        ),
        @ui.item(
          Button(
            @ui.ui_button(
              "open",
              Literal("Tap or drag here"),
              @ui.ui_event("Button"),
              role=Primary,
            ),
          ),
        ),
      ],
      gap=12,
    )
    .padding(x=18, y=18)
    .background(@ui.paint(0x123a43))
    .radius(22)
    .gestures(
      "card",
      [Tap, DoubleTap, LongPress, Drag],
      axis=Horizontal,
      preview=true,
    )
  let rows = [
    card,
    @ui.text(
      "guide",
      Literal("Swipe here to turn the page"),
      weight=700,
      color=@ui.paint(0x103d36),
    )
    .padding(x=16, y=24)
    .background(@ui.paint(0xb9f3dc))
    .radius(16),
  ]
  for i in 1..<=9 {
    rows.push(
      @ui.text("row\{i}", Literal("0\{i}      Scroll vertically")).padding(
        x=14,
        y=16,
      ),
    )
  }
  let feed = @ui.refresh_container(
    "feed",
    @ui.column(rows, gap=12),
    height=380,
    on_refresh=@ui.ui_event("Feed refresh"),
  )
  let art = @ui.column(
    [
      @ui.text(
        "art",
        Literal("Pinch + rotate"),
        size=24,
        weight=700,
        color=@ui.paint(0x412843),
      )
      .padding(x=24, y=54)
      .background(@ui.paint(0xf6cdec))
      .radius(24)
      .gestures("art", [Pinch, Rotate], preview=true),
      @ui.text("back", Literal("Swipe right to return")).padding(y=28),
    ],
    gap=20,
  )
  @ui.ui_page(
    "lab",
    Literal("Gesture Lab"),
    [
      @ui.compose(
        "meter",
        @ui.column(
          [
            @ui.text(
              "last",
              Literal("#\{m.count}   \{m.last}"),
              size=21,
              weight=700,
            ),
            @ui.text("prev", Literal("Previous    /    \{m.previous}"), size=14),
            @ui.text(
              "hint",
              Literal("Pull here for page refresh  ·  \{m.page+1} / 2"),
              size=14,
            ),
          ],
          gap=6,
        ).padding(x=8, y=8),
      ),
      @ui.compose(
        "pages",
        @ui.pager("deck", [feed, art], selected=m.page, height=380, on_change=i => {
          @ui.ui_event(if i == 0 { "Feed" } else { "Canvas" })
        }),
      ),
    ],
    on_refresh=@ui.ui_event("Page refresh"),
    title_mode=Inline,
  )
}

///|
pub fn runtime() -> @core.Core[Model, String] {
  @ui.app(
    init=() => {
      @core.pure({ page: 0, count: 0, last: "Ready", previous: "–", })
    },
    update=(e, m) => {
      @core.pure({
        page: match e {
          "Feed" => 0
          "Canvas" => 1
          _ => m.page
        },
        count: m.count + 1,
        last: e,
        previous: m.last,
      })
    },
    view=(m, _) => view(m),
    on_gesture=g => {
      Ok(
        match g.kind {
          Tap => "Tap"
          DoubleTap => "Double tap"
          LongPress => "Hold"
          Drag => "Drag"
          Pinch => "Pinch"
          Rotate => "Rotate"
          Swipe => "Swipe"
        },
      )
    },
  )
}
