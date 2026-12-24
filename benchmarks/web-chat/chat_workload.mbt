///|
/// Matched Chat Workload (Roadmap Check #1):
/// 5,000 messages seeded across 100 conversations (50 messages each).
/// Single-file DengUI application buildable via:
///   dengui build web --source benchmarks/web-chat/chat_workload.mbt
pub struct Model {
  conversations : Array[Array[String]]
  active_conv : Int32
  draft : String
  total_messages : Int32
  rev : Int32
}

///|
#derive(Eq)
priv struct ViewKey {
  active_conv : Int32
  active_count : Int32
  total_messages : Int32
  draft : String
}

///|
priv struct RowSlice {
  active_conv : Int32
  rev : Int32
  messages : Array[String]
}

///|
impl Eq for RowSlice with equal(self, other) {
  self.active_conv == other.active_conv && self.rev == other.rev
}

///|
#derive(ToJson, FromJson)
pub(all) enum Event {
  EditDraft(String)
  Send
  NextConv
  Burst100
}

///|
fn seed_conversations() -> Array[Array[String]] {
  let convs : Array[Array[String]] = []
  for c in 0..<100 {
    let msgs : Array[String] = []
    for m in 0..<50 {
      msgs.push("C\{c + 1} · Message #\{m + 1}")
    }
    convs.push(msgs)
  }
  convs
}

///|
fn format_int(n : Int32) -> String {
  if n < 1000 {
    n.to_string()
  } else {
    let hi = n / 1000
    let lo = n % 1000
    let pad = if lo < 10 {
      "00"
    } else if lo < 100 {
      "0"
    } else {
      ""
    }
    "\{hi},\{pad}\{lo}"
  }
}

///|
fn update(event : Event, model : Model) -> @core.UpdateResult[Model, Event] {
  match event {
    EditDraft(text) =>
      @core.pure({ ..model, draft: text })
    Send => {
      let body = model.draft.trim().to_string()
      if body == "" {
        @core.pure(model)
      } else {
        let idx = model.active_conv
        let next_convs = model.conversations.copy()
        let next_msgs = next_convs[idx].copy()
        next_msgs.push(body)
        next_convs[idx] = next_msgs
        @core.pure({
          ..model,
          conversations: next_convs,
          draft: "",
          total_messages: model.total_messages + 1,
          rev: model.rev + 1,
        })
      }
    }
    NextConv => {
      let next_conv = (model.active_conv + 1) % 100
      @core.pure({ ..model, active_conv: next_conv, rev: model.rev + 1 })
    }
    Burst100 => {
      let idx = model.active_conv
      let next_convs = model.conversations.copy()
      let next_msgs = next_convs[idx].copy()
      let base = next_msgs.length()
      for k in 0..<100 {
        next_msgs.push("C\{idx + 1} · Burst #\{base + k + 1}")
      }
      next_convs[idx] = next_msgs
      @core.pure({
        ..model,
        conversations: next_convs,
        total_messages: model.total_messages + 100,
        rev: model.rev + 1,
      })
    }
  }
}

///|
fn page(key : ViewKey) -> @ui.UiLayout {
  let summary = @ui.composed_section(
    "summary",
    @ui.column(
      [
        @ui.metric_strip("counts", [
          { label: Literal("Active"), value: Literal("Conv #\{key.active_conv + 1}") },
          { label: Literal("Messages"), value: Literal(format_int(key.active_count)) },
          { label: Literal("Total"), value: Literal(format_int(key.total_messages)) },
        ]),
        @ui.row(
          [
            @ui.item(
              Button(
                @ui.ui_button(
                  "next_conv",
                  Literal("Next conversation"),
                  @ui.ui_event(NextConv),
                ),
              ),
            ),
            @ui.item(
              Button(
                @ui.ui_button(
                  "burst_100",
                  Literal("Burst +100"),
                  @ui.ui_event(Burst100),
                  role=Primary,
                ),
              ),
            ),
          ],
          gap=8,
        ),
      ],
      gap=10,
    ),
  )
  let composer = @ui.ui_section("composer_bar", [
    @ui.text_field(
      "composer",
      Literal("Draft"),
      key.draft,
      placeholder=Literal("Write a message"),
    ),
    Button(
      @ui.ui_button(
        "send",
        Literal("Send"),
        @ui.ui_event(Send),
        disabled=key.draft.trim().to_string() == "",
        role=Primary,
      ),
    ),
  ])
  @ui.ui_page(
    "chat_bench",
    Literal("Matched Chat (5k / 100)"),
    [@ui.stack([summary, composer])],
    rows="messages",
  )
}

///|
fn message_row(slice : RowSlice, index : Int32) -> @ui.UiItem {
  let msgs = slice.messages
  // Show newest messages first so edits and bursts are immediately visible at top.
  let pos = msgs.length() - 1 - index
  let body = if pos >= 0 && pos < msgs.length() { msgs[pos] } else { "" }
  @ui.ui_row(
    "msg-\{index}",
    Literal(body),
    value=Literal("#\{pos + 1}"),
  )
}

///|
pub fn runtime() -> @core.Core[Model, Event] {
  @ui.app_with_selector(
    init=() => {
      let conversations = seed_conversations()
      @core.pure({
        conversations,
        active_conv: 0,
        draft: "",
        total_messages: 5000,
        rev: 0,
      })
    },
    update~,
    select=(m, _) => {
      {
        active_conv: m.active_conv,
        active_count: m.conversations[m.active_conv].length(),
        total_messages: m.total_messages,
        draft: m.draft,
      }
    },
    view=page,
    on_input=(id, input) => {
      match (id, input) {
        ("composer", Text(value)) => Ok(EditDraft(value))
        _ => Err("unsupported input")
      }
    },
    slices={
      "messages": @rows.source(
        (m, _) => {
          {
            active_conv: m.active_conv,
            rev: m.rev,
            messages: m.conversations[m.active_conv],
          }
        },
        count=s => s.messages.length(),
        item=message_row,
      ),
    },
  )
}
