///|
/// Madolumo iOS vertical slice, ported onto dengui's platform-neutral
/// widget tree. This is deliberately a UI architecture spike rather than a
/// production client: the model carries representative local data, while the
/// real app's networking, persistence and account effects remain outside the
/// framework boundary.
#derive(Eq, Debug)
pub(all) enum Stage {
  SignedOut
  SignedIn
}

///|
#derive(Eq, Debug)
pub(all) enum HomeTab {
  Chats
  Me
}

///|
pub(all) struct ChatMessage {
  id : Int32
  author : String
  body : String
  outgoing : Bool
  time : String
}

///|
pub(all) struct Thread {
  peer : String
  name : String
  subtitle : String
  initial : String
  tint : UInt32
  last : String
  time : String
  unread : Int32
  bot : Bool
  messages : Array[ChatMessage]
}

///|
pub(all) struct MadolumoModel {
  stage : Stage
  tab : HomeTab
  open_peer : String?
  draft : String
  threads : Array[Thread]
  mut next_message_id : Int32
}

///|
pub(all) enum MadolumoMsg {
  SignInDemo
  SignOut
  SelectTab(HomeTab)
  OpenThread(String)
  CloseThread
  EditDraft(String)
  Send
}

///|
fn message(
  id : Int32,
  author : String,
  body : String,
  outgoing : Bool,
  time : String,
) -> ChatMessage {
  { id, author, body, outgoing, time, }
}

///|
pub fn MadolumoModel::new() -> MadolumoModel {
  {
    stage: SignedOut,
    tab: Chats,
    open_peer: None,
    draft: "",
    threads: [
      {
        peer: "bot_lumo",
        name: "Lumo",
        subtitle: "内置 Agent",
        initial: "L",
        tint: @core.rgb(48, 113, 74),
        last: "我在。今天想先去哪里？",
        time: "09:41",
        unread: 1,
        bot: true,
        messages: [
          message(
            1, "Lumo", "早上好。我整理了开放空间里关于窗台的讨论。",
            false, "09:38",
          ),
          message(2, "me", "挑最重要的一条给我。", true, "09:40"),
          message(
            3, "Lumo", "大家更喜欢能坐下来的角落。要不要一起去看看？",
            false, "09:41",
          ),
        ],
      },
      {
        peer: "user_alan",
        name: "阿岚",
        subtitle: "朋友",
        initial: "岚",
        tint: @core.rgb(122, 43, 184),
        last: "晚上的风应该很适合散步。",
        time: "昨天",
        unread: 0,
        bot: false,
        messages: [
          message(
            4, "阿岚", "你上次说的那盏窗灯，我今天路过了。", false,
            "昨天 20:12",
          ),
          message(5, "me", "灯还亮着吗？", true, "昨天 20:14"),
          message(
            6, "阿岚", "亮着。晚上的风应该很适合散步。", false,
            "昨天 20:16",
          ),
        ],
      },
      {
        peer: "group_courtyard",
        name: "庭院小组",
        subtitle: "5 位成员",
        initial: "庭",
        tint: @core.rgb(180, 83, 10),
        last: "小满：雨停以后把椅子搬出来。",
        time: "周一",
        unread: 2,
        bot: false,
        messages: [
          message(
            7, "小满", "雨停以后把椅子搬出来。", false, "周一 18:30",
          ),
          message(8, "me", "我带一壶茶。", true, "周一 18:33"),
        ],
      },
    ],
    next_message_id: 9,
  }
}

///|
fn update_thread(
  threads : Array[Thread],
  peer : String,
  f : (Thread) -> Thread,
) -> Array[Thread] {
  threads.map(fn(thread) {
    if thread.peer == peer {
      f(thread)
    } else {
      thread
    }
  })
}

///|
pub fn madolumo_update(
  msg : MadolumoMsg,
  model : MadolumoModel,
) -> MadolumoModel {
  match msg {
    SignInDemo => { ..model, stage: SignedIn, tab: Chats, open_peer: None, }
    SignOut => { ..model, stage: SignedOut, open_peer: None, draft: "", }
    SelectTab(tab) => { ..model, tab, open_peer: None, }
    OpenThread(peer) => {
      let threads = update_thread(model.threads, peer, fn(thread) {
        { ..thread, unread: 0, }
      })
      { ..model, threads, open_peer: Some(peer), draft: "", }
    }
    CloseThread => { ..model, open_peer: None, draft: "", }
    EditDraft(text) => { ..model, draft: text, }
    Send => {
      let body = model.draft.trim().to_owned()
      if body == "" {
        return model
      }
      match model.open_peer {
        None => model
        Some(peer) => {
          let next_id = model.next_message_id
          let threads = update_thread(model.threads, peer, fn(thread) {
            let messages = thread.messages
            messages.push({
              id: next_id,
              author: "me",
              body,
              outgoing: true,
              time: "现在",
            })
            { ..thread, messages, last: body, time: "现在", }
          })
          { ..model, threads, draft: "", next_message_id: next_id + 1, }
        }
      }
    }
  }
}

// ---------------------------------------------------------------------------
// Colors: values that are brand identity in the iOS app. Neutral ink and
// surfaces stay close to system light colors here because dengui does not yet
// expose adaptive semantic colors.

///|
let brand_green : UInt32 = @core.rgb(48, 113, 74)

///|
let brand_mint : UInt32 = @core.rgb(120, 229, 164)

///|
let ink_primary : UInt32 = @core.rgb(28, 28, 30)

///|
let ink_secondary : UInt32 = @core.rgb(99, 99, 102)

///|
let ink_tertiary : UInt32 = @core.rgb(142, 142, 147)

///|
let page_bg : UInt32 = @core.rgb(242, 242, 247)

///|
let card_bg : UInt32 = @core.rgb(255, 255, 255)

///|
let field_bg : UInt32 = @core.rgb(229, 229, 234)

///|
let bubble_incoming : UInt32 = @core.rgb(233, 233, 235)

///|
let open_space_blue : UInt32 = @core.rgb(11, 98, 196)

///|
let blocks_orange : UInt32 = @core.rgb(180, 83, 10)

///|
let companion_purple : UInt32 = @core.rgb(122, 43, 184)

///|
fn fill_width() -> @core.Prop {
  @core.Width(@core.Size::Fill)
}

///|
fn fill_height() -> @core.Prop {
  @core.Height(@core.Size::Fill)
}

///|
fn spacerw() -> @core.Node[MadolumoMsg] {
  @core.Node::new(@core.Kind::Spacer, props=[@core.Width(@core.Size::Fill)])
}

///|
fn small_text(content : String, color : UInt32) -> @core.Node[MadolumoMsg] {
  @core.text(content, props=[@core.FontSize(12.0), @core.Color(color)])
}

///|
fn circle_label(
  label : String,
  tint : UInt32,
  diameter : Double,
  font_size : Double,
) -> @core.Node[MadolumoMsg] {
  @core.Node::new(
    @core.Kind::Column,
    props=[
      @core.Width(@core.Size::Px(diameter)),
      @core.Height(@core.Size::Px(diameter)),
      @core.Background(tint),
      @core.CornerRadius(diameter / 2.0),
      @core.FrameAlignment(@core.Alignment::Center),
    ],
    children=[
      @core.text(label, props=[
        @core.FontSize(font_size),
        @core.Bold(true),
        @core.Color(@core.rgb(255, 255, 255)),
      ]),
    ],
  )
}

///|
fn logo_mark(size : Double) -> @core.Node[MadolumoMsg] {
  @core.Node::new(
    @core.Kind::Column,
    props=[
      @core.Width(@core.Size::Px(size)),
      @core.Height(@core.Size::Px(size)),
      @core.Background(brand_green),
      @core.CornerRadius(size * 0.28),
      @core.FrameAlignment(@core.Alignment::Center),
    ],
    children=[
      @core.text("m", props=[
        @core.FontSize(size * 0.55),
        @core.Bold(true),
        @core.Color(brand_mint),
      ]),
    ],
  )
}

///|
fn primary_button(label : String, msg : MadolumoMsg) -> @core.Node[MadolumoMsg] {
  @core.button(label, msg, props=[
    @core.Width(@core.Size::Fill),
    @core.Height(@core.Size::Px(50.0)),
    @core.FontSize(17.0),
    @core.Background(brand_green),
    @core.CornerRadius(25.0),
  ])
}

///|
fn sign_in_view() -> @core.Node[MadolumoMsg] {
  @core.vstack(
    [
      @core.spacer(),
      logo_mark(88.0),
      @core.text("Madolumo", props=[
        @core.FontSize(34.0),
        @core.Bold(true),
        @core.Color(brand_green),
      ]),
      @core.text("和伙伴一起，住在同一片光亮里。", props=[
        @core.FontSize(16.0),
        @core.Color(ink_secondary),
      ]),
      @core.spacer(),
      primary_button("使用演示账号继续", MadolumoMsg::SignInDemo)
      .test_id("madolumo.signin.demo")
      .accessibility(
        label="使用演示账号继续",
        hint="进入 Madolumo 演示界面",
      ),
      small_text(
        "演示切片使用本地数据，不连接真实账户。", ink_tertiary,
      ),
    ],
    alignment=@core.HorizontalAlignment::Center,
    spacing=16.0,
    props=[
      fill_width(),
      fill_height(),
      @core.Padding(24.0),
      @core.Background(page_bg),
    ],
  ).test_id("madolumo.signin")
}

///|
fn destination_card(
  title : String,
  detail : String,
  tint : UInt32,
  test_id : String,
) -> @core.Node[MadolumoMsg] {
  @core.vstack(
    [
      @core.text(title, props=[
        @core.FontSize(14.0),
        @core.Bold(true),
        @core.Color(tint),
        @core.Width(@core.Size::Fill),
        @core.FrameAlignment(@core.Alignment::Leading),
      ]),
      @core.text(detail, props=[
        @core.FontSize(11.0),
        @core.Color(ink_secondary),
        @core.Width(@core.Size::Fill),
        @core.FrameAlignment(@core.Alignment::Leading),
      ]),
    ],
    alignment=@core.HorizontalAlignment::Leading,
    spacing=4.0,
    props=[
      @core.Width(@core.Size::Fill),
      @core.Padding(12.0),
      @core.Background(card_bg),
      @core.CornerRadius(16.0),
    ],
  ).test_id(test_id)
}

///|
fn unread_badge(count : Int32) -> @core.Node[MadolumoMsg] {
  if count <= 0 {
    @core.Node::new(@core.Kind::Column, props=[
      @core.Width(@core.Size::Px(20.0)),
      @core.Height(@core.Size::Px(20.0)),
    ])
  } else {
    circle_label(count.to_string(), @core.rgb(255, 59, 48), 20.0, 11.0)
  }
}

///|
fn thread_row(thread : Thread) -> @core.Node[MadolumoMsg] {
  let subtitle = if thread.subtitle == "" {
    thread.last
  } else {
    thread.subtitle + " · " + thread.last
  }
  @core.hstack(
    [
      circle_label(thread.initial, thread.tint, 48.0, 18.0),
      @core.vstack(
        [
          @core.text(thread.name, props=[
            @core.FontSize(16.0),
            @core.Bold(true),
            @core.Color(ink_primary),
            @core.Width(@core.Size::Fill),
            @core.FrameAlignment(@core.Alignment::Leading),
          ]),
          @core.text(subtitle, props=[
            @core.FontSize(13.0),
            @core.Color(ink_secondary),
            @core.Width(@core.Size::Fill),
            @core.FrameAlignment(@core.Alignment::Leading),
          ]),
        ],
        alignment=@core.HorizontalAlignment::Leading,
        spacing=3.0,
        props=[@core.Width(@core.Size::Fill)],
      ),
      @core.vstack(
        [small_text(thread.time, ink_tertiary), unread_badge(thread.unread)],
        alignment=@core.HorizontalAlignment::Trailing,
        spacing=5.0,
      ),
    ],
    alignment=@core.VerticalAlignment::Center,
    spacing=12.0,
    props=[
      fill_width(),
      @core.Padding(12.0),
      @core.Background(card_bg),
      @core.CornerRadius(18.0),
    ],
  )
  .on_click(MadolumoMsg::OpenThread(thread.peer))
  .keyed(thread.peer)
  .test_id("madolumo.thread." + thread.peer)
  .accessibility(label=thread.name, hint="打开会话")
}

///|
fn chats_home(model : MadolumoModel) -> @core.Node[MadolumoMsg] {
  let rows = model.threads.map(thread_row)
  let list_children : Array[@core.Node[MadolumoMsg]] = [
    @core.hstack(
      [
        destination_card(
          "开放空间", "附近正在发生", open_space_blue, "madolumo.entry.openspace",
        ),
        destination_card(
          "街区", "熟悉的小路", blocks_orange, "madolumo.entry.blocks",
        ),
        destination_card(
          "小伙伴", "你的 Agent", companion_purple, "madolumo.entry.companions",
        ),
      ],
      spacing=8.0,
      props=[fill_width()],
    ),
  ]
  for row in rows {
    list_children.push(row)
  }
  @core.vstack(
    [
      @core.text("消息", props=[
        @core.FontSize(34.0),
        @core.Bold(true),
        @core.Color(ink_primary),
        @core.Width(@core.Size::Fill),
        @core.FrameAlignment(@core.Alignment::Leading),
      ]),
      @core.scroll(
        @core.vstack(
          list_children,
          alignment=@core.HorizontalAlignment::Leading,
          spacing=10.0,
          props=[fill_width(), @core.Padding(2.0)],
        ),
        key="home",
        props=[fill_width(), fill_height()],
      ),
    ],
    alignment=@core.HorizontalAlignment::Leading,
    spacing=14.0,
    props=[fill_width(), fill_height(), @core.Padding(16.0)],
  ).test_id("madolumo.home.chats")
}

///|
fn settings_row(title : String, detail : String) -> @core.Node[MadolumoMsg] {
  @core.hstack(
    [
      @core.text(title, props=[@core.FontSize(15.0), @core.Color(ink_primary)]),
      spacerw(),
      @core.text(detail, props=[@core.FontSize(13.0), @core.Color(ink_tertiary)]),
    ],
    spacing=12.0,
    props=[
      fill_width(),
      @core.Padding(14.0),
      @core.Background(card_bg),
      @core.CornerRadius(14.0),
    ],
  )
}

///|
fn me_home() -> @core.Node[MadolumoMsg] {
  @core.vstack(
    [
      @core.hstack(
        [
          circle_label("我", brand_green, 64.0, 24.0),
          @core.vstack(
            [
              @core.text("演示用户", props=[
                @core.FontSize(22.0),
                @core.Bold(true),
                @core.Color(ink_primary),
                @core.Width(@core.Size::Fill),
                @core.FrameAlignment(@core.Alignment::Leading),
              ]),
              @core.text("user_demo", props=[
                @core.FontSize(13.0),
                @core.Color(ink_secondary),
                @core.Width(@core.Size::Fill),
                @core.FrameAlignment(@core.Alignment::Leading),
              ]),
            ],
            alignment=@core.HorizontalAlignment::Leading,
            spacing=4.0,
            props=[@core.Width(@core.Size::Fill)],
          ),
        ],
        spacing=14.0,
        props=[
          fill_width(),
          @core.Padding(16.0),
          @core.Background(card_bg),
          @core.CornerRadius(20.0),
        ],
      ),
      settings_row("余额", "$0.00"),
      settings_row("我的 Agent", "Lumo"),
      settings_row("设置", "通知、外观与隐私"),
      @core.button("退出登录", MadolumoMsg::SignOut, props=[
        @core.Width(@core.Size::Fill),
        @core.Height(@core.Size::Px(48.0)),
        @core.FontSize(16.0),
        @core.Color(@core.rgb(255, 59, 48)),
        @core.Background(@core.argb(0, 0, 0, 0)),
      ]).test_id("madolumo.signout"),
    ],
    alignment=@core.HorizontalAlignment::Leading,
    spacing=12.0,
    props=[fill_width(), fill_height(), @core.Padding(16.0)],
  ).test_id("madolumo.home.me")
}

///|
fn tab_item(
  label : String,
  id : String,
  tab : HomeTab,
  current : HomeTab,
) -> @core.Node[MadolumoMsg] {
  let active = tab == current
  @core.Node::new(
    @core.Kind::Column,
    props=[
      @core.Width(@core.Size::Fill),
      @core.Padding(10.0),
      @core.Background(
        if active {
          @core.argb(26, 48, 113, 74)
        } else {
          @core.argb(0, 0, 0, 0)
        },
      ),
      @core.CornerRadius(14.0),
    ],
    children=[
      @core.text(label, props=[
        @core.FontSize(13.0),
        @core.Bold(active),
        @core.Color(if active { brand_green } else { ink_secondary }),
        @core.Width(@core.Size::Fill),
        @core.FrameAlignment(@core.Alignment::Center),
      ]),
    ],
    on=[
      (@core.Event::Click, @core.Handler::Simple(MadolumoMsg::SelectTab(tab))),
    ],
  )
  .test_id("madolumo.tab." + id)
  .accessibility(label~, hint="切换到底部标签")
}

///|
fn home_view(model : MadolumoModel) -> @core.Node[MadolumoMsg] {
  let content = match model.tab {
    Chats => chats_home(model)
    Me => me_home()
  }
  @core.vstack(
    [
      content,
      @core.hstack(
        [
          tab_item("消息", "chats", Chats, model.tab),
          tab_item("我的", "me", Me, model.tab),
        ],
        spacing=8.0,
        props=[fill_width(), @core.Padding(8.0), @core.Background(card_bg)],
      ).test_id("madolumo.tabs"),
    ],
    alignment=@core.HorizontalAlignment::Leading,
    spacing=0.0,
    props=[fill_width(), fill_height(), @core.Background(page_bg)],
  ).test_id("madolumo.home")
}

///|
fn find_thread(model : MadolumoModel, peer : String) -> Thread? {
  for thread in model.threads {
    if thread.peer == peer {
      return Some(thread)
    }
  }
  None
}

///|
fn message_bubble(message : ChatMessage) -> @core.Node[MadolumoMsg] {
  let outgoing = message.outgoing
  let bubble_bg = if outgoing { brand_green } else { bubble_incoming }
  let fg = if outgoing { @core.rgb(255, 255, 255) } else { ink_primary }
  let meta = if outgoing {
    @core.argb(190, 255, 255, 255)
  } else {
    ink_tertiary
  }
  let bubble = @core.vstack(
    [
      @core.text(message.body, props=[@core.FontSize(16.0), @core.Color(fg)]),
      @core.text(message.time, props=[@core.FontSize(10.0), @core.Color(meta)]),
    ],
    alignment=@core.HorizontalAlignment::Leading,
    spacing=4.0,
    props=[
      @core.Padding(10.0),
      @core.Background(bubble_bg),
      @core.CornerRadius(18.0),
    ],
  ).keyed(message.id.to_string())
  let spacer = @core.Node::new(@core.Kind::Spacer, props=[
    @core.Width(@core.Size::Fill),
  ])
  if outgoing {
    @core.hstack([spacer, bubble], spacing=0.0, props=[fill_width()])
  } else {
    @core.hstack([bubble, spacer], spacing=0.0, props=[fill_width()])
  }
}

///|
fn chat_header(thread : Thread) -> @core.Node[MadolumoMsg] {
  @core.hstack(
    [
      @core.button("‹", MadolumoMsg::CloseThread, props=[
        @core.Width(@core.Size::Px(44.0)),
        @core.Height(@core.Size::Px(44.0)),
        @core.FontSize(22.0),
        @core.Color(brand_green),
        @core.Background(@core.argb(0, 0, 0, 0)),
      ])
      .test_id("madolumo.chat.back")
      .accessibility(label="返回", hint="回到消息列表"),
      circle_label(thread.initial, thread.tint, 36.0, 14.0),
      @core.vstack(
        [
          @core.text(thread.name, props=[
            @core.FontSize(17.0),
            @core.Bold(true),
            @core.Color(ink_primary),
            @core.Width(@core.Size::Fill),
            @core.FrameAlignment(@core.Alignment::Leading),
          ]),
          @core.text(thread.subtitle, props=[
            @core.FontSize(12.0),
            @core.Color(ink_secondary),
            @core.Width(@core.Size::Fill),
            @core.FrameAlignment(@core.Alignment::Leading),
          ]),
        ],
        alignment=@core.HorizontalAlignment::Leading,
        spacing=2.0,
        props=[@core.Width(@core.Size::Fill)],
      ),
    ],
    spacing=8.0,
    props=[fill_width(), @core.Padding(10.0), @core.Background(card_bg)],
  ).test_id("madolumo.chat.header")
}

///|
fn chat_view_for(
  model : MadolumoModel,
  thread : Thread,
) -> @core.Node[MadolumoMsg] {
  let bubbles = thread.messages.map(message_bubble)
  @core.vstack(
    [
      chat_header(thread),
      @core.scroll(
        @core.vstack(
          bubbles,
          alignment=@core.HorizontalAlignment::Leading,
          spacing=8.0,
          props=[fill_width(), @core.Padding(12.0)],
        ),
        key="messages",
        props=[
          fill_width(),
          fill_height(),
          @core.AnchorBottom(true),
          @core.Background(card_bg),
        ],
      ).test_id("madolumo.chat.messages"),
      @core.hstack(
        [
          @core.text_input(
            model.draft,
            fn(text) { MadolumoMsg::EditDraft(text) },
            on_submit=Some(MadolumoMsg::Send),
            key="composer",
            props=[
              @core.Placeholder("消息"),
              @core.Width(@core.Size::Fill),
              @core.Height(@core.Size::Px(40.0)),
              @core.Background(field_bg),
              @core.CornerRadius(20.0),
              @core.Padding(10.0),
            ],
          ).test_id("madolumo.chat.composer"),
          @core.button("发送", MadolumoMsg::Send, props=[
            @core.Height(@core.Size::Px(40.0)),
            @core.FontSize(16.0),
            @core.Background(brand_green),
            @core.CornerRadius(20.0),
          ]).test_id("madolumo.chat.send"),
        ],
        spacing=8.0,
        props=[fill_width(), @core.Padding(10.0), @core.Background(card_bg)],
      ).test_id("madolumo.chat.composerbar"),
    ],
    alignment=@core.HorizontalAlignment::Leading,
    spacing=0.0,
    props=[fill_width(), fill_height(), @core.Background(card_bg)],
  ).test_id("madolumo.chat")
}

///|
pub fn madolumo_view(model : MadolumoModel) -> Array[@core.Node[MadolumoMsg]] {
  match model.stage {
    SignedOut => [sign_in_view()]
    SignedIn =>
      match model.open_peer {
        Some(peer) =>
          match find_thread(model, peer) {
            Some(thread) => [chat_view_for(model, thread)]
            None => [home_view(model)]
          }
        None => [home_view(model)]
      }
  }
}
