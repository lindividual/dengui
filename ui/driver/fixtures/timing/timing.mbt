///|
#derive(Eq)
pub struct Countdown {
  seconds : Int32
  round : Int32
}

///|
#derive(FromJson, ToJson)
pub(all) enum Event {
  Start
  Tick
  Finish
  Cancel
}

///|
pub fn runtime() -> @core.Core[Countdown, Event] {
  @ui.app(
    init=() => @core.pure({ seconds: 0, round: 0, }),
    update=(event, state) => {
      match event {
        Start =>
          @core.with_effect(
            { seconds: 3, round: state.round + 1, },
            @core.effect_debounce("end", 3000, () => Some(Finish)),
          )
        Tick => @core.pure({ ..state, seconds: (state.seconds - 1).max(0), })
        Finish => @core.pure({ ..state, seconds: 0, })
        Cancel =>
          @core.with_effect(
            { ..state, seconds: 0, },
            @core.effect_cancel_key("end"),
          )
      }
    },
    subscriptions=(state, _) => {
      if state.seconds == 0 {
        []
      } else {
        [@core.sub_interval("pulse-\{state.round}", 1000, _ => Some(Tick))]
      }
    },
    view=(state, _) => {
      let idle = state.seconds == 0
      let title = if idle { "Ready" } else { "\{state.seconds} s" }
      let start = @ui.ui_button(
        "start",
        Literal(if idle { "Start" } else { "Restart" }),
        @ui.ui_event(Start),
        role=Primary,
      )
      let cancel = @ui.ui_button(
        "stop",
        Literal("Stop"),
        @ui.ui_event(Cancel),
        disabled=idle,
      )
      @ui.ui_page("timer", Literal(title), [
        @ui.stack([@ui.ui_section("actions", [Button(start), Button(cancel)])]),
      ])
    },
  )
}
