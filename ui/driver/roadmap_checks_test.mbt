///|
#derive(Eq)
priv struct ComposerModel {
  peer : String
  draft : String
  sent : Array[String]
}

///|
fn composer_regression_app(broken~ : Bool) -> @core.Core[ComposerModel, Json] {
  @ui.app(
    init=() => @core.pure({ peer: "ava", draft: "", sent: ["Welcome"] }),
    update=(event, model) => {
      match event {
        { "kind": "send", .. } => {
          let body = model.draft.trim().to_owned()
          if body == "" {
            @core.pure(model)
          } else {
            let next_sent = model.sent.copy()
            next_sent.push(body)
            // Regression: broken version forgets to clear draft after sending.
            let next_draft = if broken { model.draft } else { "" }
            @core.pure({ ..model, draft: next_draft, sent: next_sent })
          }
        }
        { "kind": "draft", "value": String(next), .. } =>
          @core.pure({ ..model, draft: next })
        { "kind": "peer", "value": String(next_peer), .. } =>
          @core.pure({ ..model, peer: next_peer })
        _ => @core.pure(model)
      }
    },
    on_input=(id, input) => {
      match (id, input) {
        ("composer", Text(value)) =>
          Ok({ "kind": "draft", "value": Json(value) })
        _ => Err("unsupported input")
      }
    },
    view=(model, _) => {
      let rows : Array[@ui.UiItem] = []
      for i, msg in model.sent {
        rows.push(@ui.ui_row("msg-\{i}", Literal(msg)))
      }
      // Regression: broken composer mistakenly keeps Send disabled even with non-empty draft.
      let send_disabled = if broken {
        true
      } else {
        model.draft.trim().to_owned() == ""
      }
      let composer = @ui.text_field(
        "composer",
        Literal("Message"),
        model.draft,
        placeholder=Literal("Write a reply"),
      )
      let send_btn = @ui.ui_button(
        "send",
        Literal("Send"),
        @ui.ui_event(({ "kind": "send" } : Json)),
        disabled=send_disabled,
      )
      @ui.ui_page("chat_" + model.peer, Literal("Chat with " + model.peer), [
        @ui.stack([
          @ui.ui_section("messages", rows),
          @ui.ui_section("composer_bar", [composer, Button(send_btn)]),
        ]),
      ])
    },
  )
}

///|
test "roadmap check 3: headless driver diagnoses broken composer state and proves patch" {
  // 1. Reproduce the broken composer regression headlessly:
  // typing into "composer" succeeds, but activating "send" fails at step 2
  // because the button remains disabled in the broken build.
  let diagnosis_steps : Array[Json] = [
    {
      "cmd": "edit",
      "rev": "current",
      "id": "composer",
      "value": "Hello roadmap",
    },
    {
      "cmd": "control",
      "id": "composer",
      "expect": { "value": "Hello roadmap" },
    },
    { "cmd": "activate", "rev": "current", "id": "send" },
    { "cmd": "control", "id": "composer", "expect": { "value": "" } },
    {
      "cmd": "content",
      "expect": {
        "items": [
          { "item": { "title": { "text": "Welcome" } } },
          { "item": { "title": { "text": "Hello roadmap" } } },
          {},
          {},
        ],
      },
    },
    {
      "cmd": "audit",
      "expect": { "passed": true, "conflict_count": 0, "pending_effects": 0 },
    },
  ]

  let broken_app = composer_regression_app(broken=true)
  let broken_report = @driver.run(broken_app, diagnosis_steps)
  guard broken_report is { "ok": false, "failed_step": 2, .. } else {
    fail(
      "expected broken composer to fail at step 2: " + broken_report.stringify(),
    )
  }
  // Message was never sent because the disabled button blocked activation.
  assert_eq(broken_app.model().sent.length(), 1)
  assert_eq(broken_app.model().draft, "Hello roadmap")

  // 2. Prove the patched composer passes the exact same headless trace and explore check.
  let fixed_app = composer_regression_app(broken=false)
  let fixed_report = @driver.run(fixed_app, diagnosis_steps)
  assert_true(fixed_report is { "ok": true, .. }, msg=fixed_report.stringify())
  assert_eq(fixed_app.model().sent, ["Welcome", "Hello roadmap"])
  assert_eq(fixed_app.model().draft, "")

  let explore_report = @driver.run(composer_regression_app(broken=false), [
    {
      "cmd": "explore",
      "widths": [390, 1024],
      "expect": {
        "ok": true,
        "passed": true,
        "audit_conflicts": 0,
        "contrast_problems": [],
      },
    },
  ])
  assert_true(
    explore_report is { "ok": true, .. },
    msg=explore_report.stringify(),
  )
}

///|
#derive(Eq)
priv struct ExpressiveModel {
  tab : String
  display_name : String
  notifications : Bool
  text_pref : Double
  draft : String
  messages : Array[String]
}

///|
fn expressive_strings() -> @i18n.StringSpec {
  let raw =
    #|{
    #|  "name": "ExpressiveChat",
    #|  "default_locale": "en",
    #|  "locales": ["en", "zh-Hans"],
    #|  "entries": [
    #|    { "key": "nav.tabs", "values": { "en": "Navigation", "zh-Hans": "导航" } },
    #|    { "key": "nav.chat", "values": { "en": "Chat", "zh-Hans": "聊天" } },
    #|    { "key": "nav.settings", "values": { "en": "Settings", "zh-Hans": "设置" } },
    #|    { "key": "chat.title", "values": { "en": "Team Chat", "zh-Hans": "团队聊天" } },
    #|    { "key": "chat.header_a11y", "values": { "en": "Conversation summary", "zh-Hans": "会话摘要" } },
    #|    { "key": "chat.header_hint", "values": { "en": "Shows active message count", "zh-Hans": "显示当前消息数量" } },
    #|    {
    #|      "key": "chat.summary",
    #|      "params": [{ "name": "count", "type": "int" }],
    #|      "values": { "en": "{count} messages", "zh-Hans": "共 {count} 条消息" }
    #|    },
    #|    { "key": "chat.empty", "values": { "en": "No messages yet", "zh-Hans": "暂无消息" } },
    #|    { "key": "chat.composer", "values": { "en": "Message", "zh-Hans": "消息" } },
    #|    { "key": "chat.placeholder", "values": { "en": "Type a message", "zh-Hans": "输入消息" } },
    #|    { "key": "chat.send", "values": { "en": "Send", "zh-Hans": "发送" } },
    #|    { "key": "settings.title", "values": { "en": "Preferences", "zh-Hans": "偏好设置" } },
    #|    { "key": "settings.name", "values": { "en": "Display Name", "zh-Hans": "显示名称" } },
    #|    { "key": "settings.notify", "values": { "en": "Push Notifications", "zh-Hans": "推送通知" } },
    #|    { "key": "settings.notify_sub", "values": { "en": "Alert on new messages", "zh-Hans": "有新消息时提醒" } },
    #|    { "key": "settings.scale", "values": { "en": "Reading Scale", "zh-Hans": "阅读字号" } },
    #|    { "key": "settings.clear", "values": { "en": "Clear History", "zh-Hans": "清空聊天记录" } },
    #|    { "key": "confirm.clear_title", "values": { "en": "Clear all messages?", "zh-Hans": "确认清空所有消息？" } },
    #|    { "key": "confirm.clear_body", "values": { "en": "This removes local messages on this device.", "zh-Hans": "此操作将清除本设备的本地消息。" } },
    #|    { "key": "confirm.yes", "values": { "en": "Clear", "zh-Hans": "确认清空" } },
    #|    { "key": "confirm.no", "values": { "en": "Cancel", "zh-Hans": "取消" } }
    #|  ]
    #|}
  match @i18n.parse_strings(raw) {
    Ok(spec) => spec
    Err(err) => abort("invalid expressive strings: " + err)
  }
}

///|
fn expressive_chat_app() -> @core.Core[ExpressiveModel, Json] {
  @ui.app(
    init=() => {
      @core.pure({
        tab: "chat",
        display_name: "Kai",
        notifications: true,
        text_pref: 1.0,
        draft: "",
        messages: ["Hello team"],
      })
    },
    update=(event, model) => {
      match event {
        { "kind": "tab", "value": String(tab), .. } =>
          @core.pure({ ..model, tab })
        { "kind": "toggle_notifications", .. } =>
          @core.pure({ ..model, notifications: !model.notifications })
        { "kind": "send", .. } => {
          let body = model.draft.trim().to_owned()
          if body == "" {
            @core.pure(model)
          } else {
            let next = model.messages.copy()
            next.push(body)
            @core.pure({ ..model, draft: "", messages: next })
          }
        }
        { "kind": "clear", .. } => @core.pure({ ..model, messages: [] })
        { "kind": "draft", "value": String(draft), .. } =>
          @core.pure({ ..model, draft })
        { "kind": "name", "value": String(display_name), .. } =>
          @core.pure({ ..model, display_name })
        { "kind": "scale", "value": Number(text_pref, ..), .. } =>
          @core.pure({ ..model, text_pref })
        _ => @core.pure(model)
      }
    },
    on_input=(id, input) => {
      match (id, input) {
        ("composer", Text(value)) =>
          Ok({ "kind": "draft", "value": Json(value) })
        ("display_name", Text(value)) =>
          Ok({ "kind": "name", "value": Json(value) })
        ("reading_scale", Number(value)) =>
          Ok({ "kind": "scale", "value": Json(value) })
        _ => Err("unsupported input")
      }
    },
    view=(model, env) => {
      let nav = @ui.navigation(
        "tabs",
        @ui.UiText::key("nav.tabs"),
        [
          @ui.destination(
            "nav_chat",
            @ui.UiText::key("nav.chat"),
            ({ "kind": "tab", "value": "chat" } : Json),
          ),
          @ui.destination(
            "nav_settings",
            @ui.UiText::key("nav.settings"),
            ({ "kind": "tab", "value": "settings" } : Json),
          ),
        ],
        selected="nav_" + model.tab,
        env~,
      )
      if model.tab == "chat" {
        let summary_node = @ui.text(
            "chat_summary",
            @ui.UiText::key("chat.summary", args={
              "count": model.messages.length().to_string(),
            }),
            heading=2,
          ).accessibility(
            label=@ui.UiText::key("chat.header_a11y"),
            hint=@ui.UiText::key("chat.header_hint"),
            role=Header,
          )
        let msg_items : Array[@ui.UiItem] = []
        if model.messages.is_empty() {
          msg_items.push(@ui.ui_row("msg_empty", @ui.UiText::key("chat.empty")))
        } else {
          for i, msg in model.messages {
            msg_items.push(@ui.ui_row("msg-\{i}", Literal(msg)))
          }
        }
        let composer = @ui.text_field(
          "composer",
          @ui.UiText::key("chat.composer"),
          model.draft,
          placeholder=@ui.UiText::key("chat.placeholder"),
        )
        let send_btn = @ui.ui_button(
          "send",
          @ui.UiText::key("chat.send"),
          @ui.ui_event(({ "kind": "send" } : Json)),
          disabled=model.draft.trim().to_owned() == "",
        )
        @ui.ui_page(
          "chat",
          @ui.UiText::key("chat.title"),
          [
            @ui.compose("header_group", summary_node),
            @ui.stack(
              [
                @ui.ui_section("messages", msg_items),
                @ui.ui_section("composer_bar", [composer, Button(send_btn)]),
              ],
              motion=@ui.motion(180, [Fade]),
            ),
          ],
          navigation=nav,
        )
      } else {
        let name_field = @ui.text_field(
          "display_name",
          @ui.UiText::key("settings.name"),
          model.display_name,
        )
        let notify_toggle = @ui.UiItem::Toggle(
          id="notifications",
          title=@ui.UiText::key("settings.notify"),
          subtitle=Some(@ui.UiText::key("settings.notify_sub")),
          checked=model.notifications,
          action=@ui.ui_event(({ "kind": "toggle_notifications" } : Json)),
        )
        let scale_slider = @ui.slider(
          "reading_scale",
          @ui.UiText::key("settings.scale"),
          model.text_pref,
          min=1.0,
          max=2.0,
          step=0.25,
        )
        let clear_btn = @ui.ui_button(
          "clear_history",
          @ui.UiText::key("settings.clear"),
          @ui.ui_event(
            ({ "kind": "clear" } : Json),
            confirm={
              title: @ui.UiText::key("confirm.clear_title"),
              body: Some(@ui.UiText::key("confirm.clear_body")),
              confirm_label: @ui.UiText::key("confirm.yes"),
              cancel_label: Some(@ui.UiText::key("confirm.no")),
              destructive: true,
            },
          ),
          role=Destructive,
        )
        @ui.ui_page(
          "settings",
          @ui.UiText::key("settings.title"),
          [
            @ui.grid(
              [
                @ui.ui_section("profile", [
                  name_field, notify_toggle, scale_slider,
                ]),
                @ui.ui_section("danger_zone", [Button(clear_btn)]),
              ],
              motion=@ui.motion(200, [Fade]),
            ),
          ],
          navigation=nav,
        )
      }
    },
  )
}

///|
test "roadmap check 4: chat, localized settings form, modal confirmation, a11y and large text" {
  let strings = expressive_strings()
  let app = expressive_chat_app()
  let report = @driver.run(
    app,
    [
      // 1. Default English chat: verify localized title, send a message.
      {
        "cmd": "content",
        "expect": { "title": { "key": "chat.title", "text": "Team Chat" } },
      },
      {
        "cmd": "edit",
        "rev": "current",
        "id": "composer",
        "value": "Ship v1.0",
      },
      { "cmd": "activate", "rev": "current", "id": "send" },
      // 2. Switch to Settings tab and switch viewport to large text (1.6x),
      // reduce_motion, dark mode, and zh-Hans locale.
      { "cmd": "activate", "rev": "current", "id": "nav_settings" },
      {
        "cmd": "viewport",
        "rev": "current",
        "width": 390,
        "height": 844,
        "font_scale": 1.6,
        "reduce_motion": true,
        "locale": "zh_Hans_CN",
        "color_scheme": "dark",
      },
      // 3. Verify localized settings screen & large-text compact layout with reduced motion.
      {
        "cmd": "content",
        "expect": { "title": { "key": "settings.title", "text": "偏好设置" } },
      },
      {
        "cmd": "layout",
        "expect": { "groups": [{ "columns": 1, "motion": { "ms": 0 } }] },
      },
      // 4. Interact with localized settings form controls.
      {
        "cmd": "edit",
        "rev": "current",
        "id": "display_name",
        "value": "林浩",
      },
      { "cmd": "activate", "rev": "current", "id": "notifications" },
      { "cmd": "edit", "rev": "current", "id": "reading_scale", "value": 1.5 },
      // 5. Trigger destructive modal confirmation, verify localized dialog, cancel then confirm.
      {
        "cmd": "activate",
        "rev": "current",
        "id": "clear_history",
        "expect": {
          "confirm": {
            "title": { "key": "confirm.clear_title", "text": "确认清空所有消息？" },
            "confirm_label": { "key": "confirm.yes", "text": "确认清空" },
            "cancel_label": { "key": "confirm.no", "text": "取消" },
          },
        },
      },
      { "cmd": "cancel", "rev": "current" },
      { "cmd": "activate", "rev": "current", "id": "clear_history" },
      { "cmd": "confirm", "rev": "current" },
      // 6. Accessibility & contrast & audit checks.
      {
        "cmd": "contrast",
        "minimum": 4.5,
        "expect": { "passed": true, "problems": [] },
      },
      {
        "cmd": "audit",
        "expect": { "passed": true, "conflict_count": 0, "pending_effects": 0 },
      },
      {
        "cmd": "explore",
        "widths": [390, 1024],
        "expect": {
          "ok": true,
          "passed": true,
          "audit_conflicts": 0,
          "contrast_problems": [],
          "screens": ["chat", "settings"],
        },
      },
    ],
    strings~,
  )
  assert_true(report is { "ok": true, .. }, msg=report.stringify())
  let final_model = app.model()
  assert_eq(final_model.display_name, "林浩")
  assert_eq(final_model.notifications, false)
  assert_eq(final_model.text_pref, 1.5)
  assert_eq(final_model.messages.length(), 0)
}
