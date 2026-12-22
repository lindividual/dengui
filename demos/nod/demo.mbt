///|
#derive(Eq)
pub struct Model {
  level : Int32
  chat : Bool
  draft : String
  question : String
  notice : String
}

///|
fn label(
  id : String,
  s : String,
  size~ : Int32 = 17,
  muted~ : Bool = false,
) -> @ui.UiNode {
  @ui.text(
    id,
    Literal(s),
    size~,
    weight=650,
    color=@ui.paint(if muted { 0x788594 } else { 0x1d2227 }),
  )
}

///|
fn link(id : String, s : String, muted~ : Bool = false) -> @ui.UiNode {
  label(id, s, muted~).padding(y=8).gestures(id, [Tap])
}

///|
fn line(id : String, s : String, value : String) -> @ui.UiNode {
  @ui.row(
    [
      label(id, s, size=15).grow(),
      label(id + "-value", value, size=15, muted=true),
    ],
    align=Center,
  ).padding(y=8)
}

///|
fn panel(id : String, rows : Array[@ui.UiNode], height : Int32) -> @ui.UiNode {
  let cash = id == "cash"
  let grip = @ui.column([])
    .width(38)
    .height(4)
    .radius(2)
    .background(@ui.paint(if cash { 0x81aaa0 } else { 0xc4ccd0 }))
  let content = [
    @ui.row([@ui.spacer(), grip, @ui.spacer()], align=Center),
    ..rows,
    @ui.spacer(),
  ]
  @ui.column(content, gap=8)
  .padding(x=18, y=10)
  .height(height)
  .background(@ui.paint(if cash { 0xc6e9df } else { 0xffffff }))
  .radius(24)
  .elevation(if cash { 1 } else { 3 })
  .grow()
  .gestures(id, [Tap, Drag], axis=Vertical, preview=true)
}

///|
fn view(m : Model) -> @ui.UiLayout {
  let parts : Array[@ui.UiNode] = []
  if m.chat {
    parts.push(
      @ui.row(
        [
          link("back", "‹  Nod").grow(),
          label("mode", "Demo", size=13, muted=true),
        ],
        align=Center,
      ),
    )
    parts.push(@ui.text("space", Literal(" ")).height(306))
    let q = if m.question == "" {
      "How much cash do I have?"
    } else {
      m.question
    }
    parts.push(
      @ui.row([
        @ui.spacer(),
        label("q", q, size=15)
        .padding(x=14, y=12)
        .background(@ui.paint(0xdaebe6))
        .radius(14)
        .weight(3),
      ]),
    )
    let answer = if q.contains("Cash") || q.contains("cash") {
      "Cash balance: $234.13"
    } else {
      "Demo holdings: $234.13 cash and $234.13 invested."
    }
    parts.push(
      @ui.row([
        label("answer", answer, size=15)
        .padding(x=14, y=12)
        .background(@ui.paint(0xffffff))
        .radius(14)
        .weight(3),
        @ui.spacer(),
      ]),
    )
    parts.push(
      @ui.item(
        @ui.text_field(
          "ask",
          Literal("Search or ask"),
          m.draft,
          placeholder=Literal("Ask about cash"),
          on_submit=@ui.ui_event("send"),
        ),
      ),
    )
    parts.push(
      @ui.item(
        Button(@ui.ui_button("submit", Literal("Send"), @ui.ui_event("send"))),
      ),
    )
  } else {
    parts.push(
      @ui.row(
        [
          link(
            "home",
            if m.level == 0 {
              "Holdings"
            } else {
              "Home"
            },
            muted=m.level == 3,
          ),
          link("explore", "Explore", muted=m.level != 3),
          @ui.spacer(),
          link("account", "◯"),
        ],
        gap=20,
      ),
    )
    parts.push(label("balance", "$468.26", size=31))
    let layers : Array[@ui.UiNode] = []
    if m.level >= 1 {
      let menu = if m.level != 3 {
        ["Profile", "Security", "Settings"]
      } else {
        ["Bitcoin", "Ethereum", "Solana"]
      }
      let links = menu.map(s => {
        (if m.level == 1 { label(s, s) } else { link(s, s) })
        .padding(x=14, y=12)
        .background(@ui.paint(0xffffff))
        .radius(10)
      })
      links.push(@ui.spacer())
      layers.push(
        @ui.column(links, gap=8)
        .padding_edges(top=15, leading=20, trailing=20)
        .height(454)
        .grow(),
      )
    }
    let cash = [label("cash-title", "Cash", muted=m.level >= 2)]
    if m.level <= 1 {
      cash.push(
        @ui.row(
          [
            label("cash-balance", "$234.13", size=25).grow(),
            @ui.item(
              Button(@ui.ui_button("add", Literal("+"), @ui.ui_event("Add"))),
            )
            .style(Plain)
            .width(48)
            .height(44),
            @ui.item(
              Button(
                @ui.ui_button("move", Literal("→"), @ui.ui_event("Transfer")),
              ),
            )
            .style(Plain)
            .width(48)
            .height(44),
          ],
          align=Center,
        ).height(46),
      )
    }
    if m.level <= 1 {
      cash.push(label("activity", "Activities").padding_edges(top=24))
      cash.push(line("in", "Deposit", "+$250.00"))
      cash.push(line("out", "Coffee", "−$15.87"))
    }
    let cashHeight = if m.level < 2 { 454 } else { 192 }
    let cashPanel = panel("cash", cash, cashHeight)
    layers.push(
      @ui.column([cashPanel])
      .height(cashHeight)
      .padding_edges(leading=9, trailing=9)
      .grow(),
    )
    let investments = [label("inv-title", "Investment", muted=m.level != 0)]
    if m.level == 0 {
      investments.push(label("inv-balance", "$234.13", size=25))
      investments.push(label("crypto", "Crypto", size=15, muted=true))
      investments.push(line("btc", "₿   Bitcoin", "$152.00"))
      investments.push(line("eth", "◇   Ethereum", "$82.13"))
    }
    layers.push(
      panel("investment", investments, if m.level == 0 { 338 } else { 130 }),
    )
    layers.push(
      @ui.column([
        @ui.row(
          [
            @ui.text(
              "search",
              Literal("⌕    Search or ask"),
              size=17,
              weight=600,
              color=@ui.paint(0xffffff),
            ).grow(),
            @ui.text(
              "arrow",
              Literal("↑"),
              size=19,
              color=@ui.paint(0xbff3dc),
            ),
          ],
          align=Center,
        )
        .gestures("search", [Tap])
        .padding(x=14, y=12)
        .background(@ui.paint(0x173c37))
        .radius(18),
      ])
      .padding_edges(leading=12, trailing=12, bottom=12)
      .grow(),
    )
    parts.push(@ui.overlay(layers, align=End).height(454))
    if m.notice != "" {
      parts.push(label("notice", m.notice, size=13, muted=true))
    }
  }
  @ui.ui_page(
    "nod",
    Literal("Nod"),
    [
      @ui.compose(
        "body",
        @ui.column(parts, gap=6)
        .padding(x=10, y=10)
        .background(@ui.paint(0xeff1f3))
        .radius(20),
      ),
    ],
    title_mode=Inline,
  )
}

///|
pub fn runtime() -> @core.Core[Model, String] {
  @ui.app(
    init=() => {
      @core.pure({ level: 0, chat: false, draft: "", question: "", notice: "", })
    },
    view=(m, _) => view(m),
    on_input=(_, v) => {
      match v {
        Text(s) => Ok("edit:" + s)
        _ => Err("unexpected input")
      }
    },
    on_gesture=g => {
      Ok(
        match g.kind {
          Drag =>
            if g.dy > 48 {
              "down"
            } else if g.dy < -48 {
              "up"
            } else {
              "cancel"
            }
          _ => g.id
        },
      )
    },
    update=(e, m) => {
      @core.pure(
        match e {
          "search" => { ..m, chat: true, }
          "back" => { ..m, chat: false, }
          "send" =>
            if m.draft == "" {
              m
            } else {
              { ..m, question: m.draft, draft: "", }
            }
          "cancel" => m
          _ if e.has_prefix("edit:") => { ..m, draft: e[5:].to_owned(), }
          _ => {
            let next = match e {
              "home" | "investment" => 0
              "cash" => 1
              "account" => if m.level == 2 { 0 } else { 2 }
              "explore" => 3
              "down" => (m.level + 1).min(2)
              "up" => (m.level - 1).max(0)
              _ => m.level
            }
            {
              ..m,
              level: next,
              notice: if next == m.level {
                "Demo · " + e
              } else {
                ""
              },
            }
          }
        },
      )
    },
  )
}
