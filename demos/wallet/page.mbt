///|
fn button(
  id : String,
  label : String,
  event : Event,
  primary~ : Bool = false,
) -> @ui.UiNode {
  @ui.item(
    Button(
      @ui.ui_button(
        id,
        Literal(label),
        @ui.ui_event(event),
        role=if primary { Primary } else { Secondary },
      ),
    ),
  )
}

///|
fn note(id : String, s : String) -> @ui.UiNode {
  @ui.text(id, Literal(s), size=14, color=@ui.paint(0x536080, dark=0xb8c2e0))
}

///|
fn dashboard(m : Model, document : String) -> @ui.UiNode raise {
  let surface = home("", document)
  surface.render(
    read=path => binding(m.saved.account, path, m.hidden, m.credited),
    action=name => {
      match name {
        "receive" => Some(("收款", @ui.ui_event(Event::Receive)))
        "send" => Some(("转账", @ui.ui_event(Event::Send)))
        "privacy" =>
          Some(
            (
              if m.hidden {
                "显示金额"
              } else {
                "隐藏金额"
              },
              @ui.ui_event(Event::Privacy),
            ),
          )
        _ => None
      }
    },
  )
}

///|
fn page(m : Model, status : @core.StorageStatus) -> @ui.UiLayout {
  let items = []
  let saved = m.saved
  let creating = saved.document == ""
  let preview = m.draft != ""
  let title = if preview {
    "预览首页"
  } else if !creating {
    "我的钱包"
  } else {
    "Deng’s Wallet"
  }
  let name = match saved.account {
    "fresh" => "新钱包"
    "daily" => "日常钱包"
    "mix" => "多资产钱包"
    _ => "本地体验"
  }
  items.push(note("scope", name + "   /   示例资产   ·   无真实资金"))
  if status == Restoring {
    items.push(note("loading", "正在读取本地布局"))
  } else if saved.account == "" {
    items.push(
      @ui.column(
        [
          @ui.text(
            "headline",
            Literal("你的钱包，你来定义"),
            size=24,
            weight=700,
            color=@ui.paint(0xffffff),
          ),
          @ui.text(
            "intro",
            Literal(
              "先选一个示例钱包，再让 ChatGPT 根据你的使用习惯设计首页。",
            ),
            size=16,
            color=@ui.paint(0xe0eaff),
          ),
        ],
        gap=14,
      )
      .padding(x=22, y=26)
      .background(@ui.paint(0x3046bc))
      .radius(22),
    )
    items.push(
      button("create", "创建新钱包", Choose("fresh"), primary=true),
    )
    items.push(button("daily", "导入日常钱包", Choose("daily")))
    items.push(button("mix", "导入多资产钱包", Choose("mix")))
  } else if m.waiting {
    items.push(note("wait", "等待本机 ChatGPT · 可随时取消"))
    items.push(button("cancel", "取消连接", Cancel))
  } else if m.editor {
    items.push(
      note(
        "how",
        if creating {
          "粘贴 A2UI 1.0 的 createSurface 消息"
        } else {
          "粘贴 A2UI 1.0 的 updateComponents 消息"
        },
      ),
    )
    items.push(
      @ui.item(
        @ui.text_area("message", Literal("A2UI JSON"), m.input, min_lines=5),
      ),
    )
    items.push(button("preview", "检查并预览", Preview, primary=true))
    items.push(button("cancel", "取消", Cancel))
  } else {
    if preview || !creating {
      let doc = if preview { m.draft } else { saved.document }
      let node = dashboard(m, doc) catch {
        _ => note("invalid", "布局不可用")
      }
      items.push(node)
      if m.notice != "" {
        items.push(note("demo", m.notice))
      }
    }
    if preview {
      items.push(button("save", "保存为我的首页", Save, primary=true))
      items.push(button("cancel", "放弃草稿", Cancel))
    } else {
      if creating {
        items.push(
          @ui.text(
            "connect-title",
            Literal("设计你的首页"),
            size=24,
            weight=700,
          ),
        )
        items.push(
          note(
            "goals", "示例问答   /   常用 USDT 和 USDC 收付，BTC 和 ETH 长期持有。日常资金优先。",
          ),
        )
        items.push(
          button(
            "replay",
            "回放示例问答的布局",
            Replay,
            primary=!m.connected,
          ),
        )
      } else {
        items.push(
          note("revision", "已确认的布局   ·   版本 \{saved.revision}"),
        )
        items.push(
          button(
            "credit",
            if m.credited {
              "撤销模拟入账"
            } else {
              "模拟入账 25 USDT"
            },
            Credit,
          ),
        )
        if is_recording(saved.document) {
          items.push(
            button("revise", "预览局部修改 · 单币余额优先", Replay),
          )
        }
        if saved.previous != "" {
          items.push(button("restore", "恢复上一版布局", Restore))
        }
      }
      if m.connected {
        items.push(
          note(
            "sharing", "连接时分享示例币种和当前布局，不传金额。草稿需手动保存。",
          ),
        )
        items.push(
          button("connect", "连接本机 ChatGPT", Connect, primary=true),
        )
      }
      items.push(
        button(
          "edit",
          if creating {
            "导入 A2UI 草稿"
          } else {
            "导入局部修改"
          },
          Edit,
        ),
      )
      items.push(
        button(
          "reset",
          if creating {
            "重选钱包"
          } else {
            "清除示例并重新开始"
          },
          Reset,
        ),
      )
    }
  }
  if m.notice != "" && (m.editor || (creating && !preview)) {
    items.push(note("error", m.notice))
  }
  if status != Ready && status != Saving && status != Restoring {
    items.push(note("storage", "存储异常 · 当前改动可能未保存"))
  }
  let style : @ui.UiStyle = {
    ..@ui.UiStyle::default(),
    light: {
      page: 0xf8f9ff,
      surface: 0xffffff,
      ink: 0x141d36,
      muted: 0x546080,
      accent: 0x3046bc,
    },
    dark: {
      page: 0x101322,
      surface: 0x181d33,
      ink: 0xf4f6ff,
      muted: 0xb9c4ed,
      accent: 0xa8b9ff,
    },
    max_width: 560,
  }
  @ui.ui_page(
    "home",
    Literal(title),
    [@ui.compose("main", @ui.column(items, gap=13))],
    style~,
  )
}
