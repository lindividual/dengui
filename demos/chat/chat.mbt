///|
/// Mini-chat: a keyed growing list inside a scroll view, a controlled
/// text input, submit paths — the framework's hardest standard cases.
pub(all) struct Message {
  id : Int32
  author : String
  body : String
  outgoing : Bool
}

///|
pub(all) struct ChatModel {
  messages : Array[Message]
  draft : String
  /// Last reported viewport position. This is readback for observability and
  /// virtualization decisions, not the authoritative scroll control value.
  scroll_offset : Double
  mut next_id : Int32
}

///|
pub(all) enum ChatMsg {
  EditDraft(String)
  Send
  Receive(String)
  Scrolled(Double)
}

///|
pub fn ChatModel::new() -> ChatModel {
  {
    messages: [
      { id: 1, author: "Lin", body: "早上好", outgoing: false, },
      {
        id: 2,
        author: "me",
        body: "早，今天看地图新版?",
        outgoing: true,
      },
    ],
    draft: "",
    scroll_offset: 0.0,
    next_id: 3,
  }
}

///|
pub fn chat_update(msg : ChatMsg, model : ChatModel) -> ChatModel {
  match msg {
    EditDraft(s) => { ..model, draft: s, }
    Send => {
      if model.draft == "" {
        return model
      }
      let messages = model.messages
      messages.push({
        id: model.next_id,
        author: "me",
        body: model.draft,
        outgoing: true,
      })
      {
        messages,
        draft: "",
        scroll_offset: model.scroll_offset,
        next_id: model.next_id + 1,
      }
    }
    Receive(body) => {
      let messages = model.messages
      messages.push({ id: model.next_id, author: "Lin", body, outgoing: false, })
      { ..model, next_id: model.next_id + 1, }
    }
    Scrolled(offset) => { ..model, scroll_offset: offset, }
  }
}

///|
fn bubble(m : Message) -> @core.Node[ChatMsg] {
  let bg = if m.outgoing {
    @core.rgb(10, 132, 255)
  } else {
    @core.rgb(233, 233, 235)
  }
  let fg = if m.outgoing {
    @core.rgb(255, 255, 255)
  } else {
    @core.rgb(28, 28, 30)
  }
  let meta = if m.outgoing {
    @core.argb(180, 255, 255, 255)
  } else {
    @core.rgb(142, 142, 147)
  }
  let bubble = @core.column(
    [
      @core.text(m.author, props=[@core.FontSize(11.0), @core.Color(meta)]),
      @core.text(m.body, props=[@core.FontSize(15.0), @core.Color(fg)]),
    ],
    props=[
      @core.Padding(10.0),
      @core.Background(bg),
      @core.CornerRadius(14.0),
      @core.Gap(2.0),
    ],
  ).keyed(m.id.to_string())
  // outgoing hugs the trailing edge, incoming the leading edge:
  // a fill spacer is how the layout language says "push to one side"
  let spacer = @core.Node::new(@core.Kind::Spacer, props=[
    @core.Width(@core.Size::Fill),
  ])
  if m.outgoing {
    @core.row([spacer, bubble], props=[@core.Width(@core.Size::Fill)])
  } else {
    @core.row([bubble, spacer], props=[@core.Width(@core.Size::Fill)])
  }
}

///|
pub fn chat_view(model : ChatModel) -> Array[@core.Node[ChatMsg]] {
  let bubbles = model.messages.map(bubble)
  [
    @core.column(
      [
        @core.scroll(
          @core.column(bubbles, props=[
            @core.Gap(8.0),
            @core.Padding(10.0),
            @core.Width(@core.Size::Fill),
          ]),
          key="messages",
          props=[
            @core.Height(@core.Size::Fill),
            @core.Width(@core.Size::Fill),
            @core.AnchorBottom(true),
          ],
        ).test_id("chat.messages").on_scroll(fn(offset) {
          ChatMsg::Scrolled(offset)
        }),
        @core.row(
          [
            @core.text_input(
              model.draft,
              fn(s) { ChatMsg::EditDraft(s) },
              on_submit=Some(ChatMsg::Send),
              key="composer",
              props=[@core.Placeholder("消息"), @core.Width(@core.Size::Fill)],
            ).test_id("chat.composer.input"),
            @core.button("发送", ChatMsg::Send).test_id("chat.composer.send"),
          ],
          props=[@core.Gap(8.0), @core.Padding(8.0)],
        ),
      ],
      props=[@core.Width(@core.Size::Fill), @core.Height(@core.Size::Fill)],
    ),
  ]
}
