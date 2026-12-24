///|
#derive(FromJson, ToJson)
pub(all) enum Event {
  SwitchPeriod
}

///|
fn view(recent : Bool, _env : @core.Environment) -> @ui.UiLayout {
  let visits = if recent {
    [22, 32, 26, 37, 31, 47, 43, 51, 45, 50, 63, 59, 70, 78]
  } else {
    [34, 27, 45, 39, 42, 36, 28, 33, 27, 18, 20, 29, 24, 36]
  }
  let total = visits.fold(init=0, (n, v) => n + v)
  let trend = @ui.chart(
    "visits",
    Literal("Studio visits"),
    Literal("\{total} visits over 14 days"),
    visits,
    kind=Area,
    range=(0, 80),
  ).unwrap()
  let change = @ui.chart(
    "change",
    Literal("Change per day"),
    Literal("Compared with the day before"),
    Array::makei(13, i => visits[i + 1] - visits[i]),
    kind=Bars,
    range=(-20, 20),
    color=@ui.paint(0x5353ad, dark=0xbbbaff),
  ).unwrap()
  let switch_period = @ui.ui_button(
    "period",
    Literal(if recent { "Previous 14 days" } else { "Latest 14 days" }),
    @ui.ui_event(SwitchPeriod),
    role=Primary,
  )
  @ui.ui_page("studio", Literal("Activity"), [
    @ui.grid(
      [
        @ui.ui_section("summary", [trend, Button(switch_period)]),
        @ui.ui_section("changes", [change]),
      ],
      motion=@ui.motion(420, [Fade], curve=EaseInOut),
    ),
  ])
}

///|
pub fn runtime() -> @core.Core[Bool, Event] {
  @ui.app(
    init=() => @core.pure(true),
    update=(_, recent) => @core.pure(!recent),
    view~,
  )
}
