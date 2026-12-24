///|
#derive(FromJson, ToJson)
pub(all) enum Event {
  Reachable(Bool)
  Stop
}

///|
pub fn runtime() -> @core.Core[String, Event] {
  @ui.app(
    init=() => @core.pure("Waiting"),
    update=(event, _) => {
      @core.pure(
        match event {
          Reachable(true) => "Online"
          Reachable(false) => "Offline"
          Stop => "Stopped"
        },
      )
    },
    subscriptions=(state, _) => {
      if state == "Stopped" {
        []
      } else {
        [
          @core.sub_network("connection", data => {
            match data {
              { "online": True, .. } => Some(Reachable(true))
              { "online": False, .. } => Some(Reachable(false))
              _ => None
            }
          }),
        ]
      }
    },
    view=(state, _) => {
      @ui.ui_page("connection", Literal(state), [
        @ui.stack([
          @ui.ui_section("actions", [
            Button(
              @ui.ui_button(
                "stop",
                Literal("Stop watching"),
                @ui.ui_event(Stop),
                disabled=state == "Stopped",
              ),
            ),
          ]),
        ]),
      ])
    },
  )
}
