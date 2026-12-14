export const samples = {
  trends: ['趋势图', `fn view(_ : Int32) -> Array[@ui.UiItem] {
  let visits = [
    28, 42, 36, 64, 54, 82, 68,
    72, 50, 62, 88, 76, 96, 85,
  ]
  let chart = @ui.chart(
    "visits", Literal("访问趋势"),
    Literal("最近 14 天 · 每日访问量"),
    visits,
    series=[
      @ui.Series(n => n.to_double(),
        name="访问量", kind=Area,
        curve=Monotone,
        color=@ui.paint(0xdd5829, dark=0xff9454)),
      @ui.Series(n => n.to_double() * 0.55,
        name="新访客", curve=Monotone,
        color=@ui.paint(0x25867f, dark=0x60ccbf)),
    ],
    x_format=d => "12/" + (d.to_int()+1).to_string(),
    range=(0, 100), axes=true,
    legend=Bottom, tooltip=true,
    zoom=true, height=206,
  ).unwrap()
  [chart]
}`],
  bars: ['堆叠柱图', `fn view(_ : Int32) -> Array[@ui.UiItem] {
  let rows = [
    (33,17), (42,25), (26,31),
    (49,22), (38,28), (62,18), (50,29),
  ]
  let chart = @ui.chart(
    "devices", Literal("设备分布"),
    Literal("最近 7 天 · 按设备统计"),
    rows,
    series=[
      @ui.Series(r => r.0.to_double(),
        kind=Bars, name="手机", stack="all",
        color=@ui.paint(0xd95128, dark=0xff9355)),
      @ui.Series(r => r.1.to_double(),
        kind=Bars, name="桌面", stack="all",
        color=@ui.paint(0x32877f, dark=0x65c4b8)),
    ],
    axes=true, zoom=true, tooltip=true,
    legend=Bottom, height=206,
  ).unwrap()
  [chart]
}`],
  layers: ['自定义图层', `fn view(_ : Int32) -> Array[@ui.UiItem] {
  let gold = @ui.paint(0xd4531f, dark=0xffb575)
  let chart = @ui.chart(
    "signal", Literal("信号强度"),
    Literal("金色标记为峰值，阴影为目标区间"),
    [24, 35, 58, 42, 78, 51, 65, 37],
    range=(0, 100),
    color=@ui.paint(0x2f6a9b, dark=0x97bcff),
    layers=[
      Grid,
      Band(40, 60, @ui.paint(0x41d8cf, opacity=18)),
      Data(0),
      Rule(70, gold),
      Draw(p => {
        let (x, y) = p.point(4, 78)
        [@ui.dot(x, y, gold, radius=6)]
      }),
      Label(4, 90, "峰值"),
      Axes,
    ],
    zoom=true, zoom_y=true,
    tooltip=true, height=220,
  ).unwrap()
  [chart]
}`],
  counter: ['计数器', `fn view(count : Int32) -> Array[@ui.UiItem] {
  let plus = @ui.ui_button(
    "plus", Literal("加一"),
    @ui.ui_event(count + 1), role=Primary,
  )
  let reset = @ui.ui_button(
    "reset", Literal("重置"),
    @ui.ui_event(0),
  )
  [
    @ui.ui_row("count", Literal("计数"),
      value=Literal(count.to_string())),
    Button(plus),
    Button(reset),
  ]
}`],
  reading: ['阅读进度', `fn view(state : Int32) -> @ui.UiLayout {
  // Playground 用一个整数保存页数和收藏标记。
  let pages = state / 2
  let saved = state % 2
  let done = pages == 100
  let book = @ui.text("book",
    Literal("月亮与六便士"), size=22, weight=700)
  let star = @ui.item(Toggle(
    id="star", title=Literal("收藏"),
    subtitle=None, checked=saved == 1,
    action=@ui.ui_event(pages * 2 + 1 - saved),
  )).style(Plain)
  let status = if done { "已读" } else if pages > 0 {
    "在读"
  } else { "未读" }
  let choices = [("未读", 0), ("在读", 50), ("已读", 100)]
  let picker = @ui.item(Picker(
    id="status", title=Literal("阅读状态"),
    selected=status, style=Segmented,
    options=choices.map(pair => @ui.UiOption::{
      value:pair.0, label:Literal(pair.0),
      action:@ui.ui_event(pair.1 * 2 + saved),
    }),
  ))
  let progress = @ui.progress(
    "progress", Literal("阅读进度"),
    completed=pages, total=100,
    label=Literal(pages.to_string() + " / 100 页"),
  )
  let next = @ui.ui_button("next",
    Literal(if done { "已读完" } else { "再读 10 页" }),
    @ui.ui_event(state + 20), disabled=done,
  )
  let card = @ui.column([
    @ui.row([book.grow(), star], gap=6),
    @ui.item(progress),
    picker,
    @ui.item(Button(next)).style(Filled),
  ], gap=16).padding(x=12, y=12)
    // 整组共享标签和描边样式，收藏与翻页按钮各自覆盖样式。
    .style(Outlined)
    .content(c => {
      if c.kind is Toggle {
        @ui.text(c.id, Literal(
          if c.selected { "★ 已收藏" } else { "☆ 收藏" }
        ), weight=600)
      } else {
        c.label()
      }
    })
  @ui.ui_page("demo", Literal("Preview"), [
    @ui.compose("reading", card),
  ])
}`, 'layout'],
  layout: ['响应式布局', `fn view(n : Int32) -> @ui.UiLayout {
  let ink = @ui.paint(0x234960, dark=0xb5dafa)
  let scene = @ui.image(
    "river", "day.png", Literal("江上行舟"),
    dark="night.png", ratio=2.6, fit=Cover,
  ).radius(12)
  let info = @ui.column([
    @ui.text("name", Literal("江上行舟"),
      size=23, weight=700, color=ink),
    @ui.text("visits",
      Literal("到访 " + n.to_string() + " 次")),
    @ui.item(Button(@ui.ui_button(
      "visit", Literal("登船"),
      @ui.ui_event(n + 1), role=Primary,
    ))),
  ], gap=8, align=Start)
  let card = @ui.row(
    [scene.grow(), info.grow()],
    gap=18, collapse_below=560,
  ).padding(x=16, y=16)
   .background(@ui.paint(0xf7f3ec, dark=0x1c2838))
   .border(@ui.paint(0xe0d7ca, dark=0x374659))
   .radius(18)
  @ui.ui_page("demo", Literal("Preview"), [
    @ui.compose("card", card),
  ])
}`, 'layout'],
};
