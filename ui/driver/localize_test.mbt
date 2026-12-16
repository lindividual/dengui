///|
fn localized_app() -> @core.Core[Int32, Int32] {
  @ui.app(
    init=() => @core.pure(2),
    update=(delta, count) => @core.pure(count + delta),
    view=(count, _) => {
      let greet = @ui.ui_row(
        "greeting",
        @ui.UiText::key("auth.welcome", args={
          "name": "Kai",
          "count": count.to_string(),
        }),
        subtitle=@ui.UiText::key("unknown.subtitle"),
      )
      let add = @ui.ui_button(
        "add",
        @ui.UiText::key("action.add"),
        @ui.ui_event(1, confirm={
          title: @ui.UiText::key("confirm.title"),
          body: None,
          confirm_label: @ui.UiText::key("confirm.yes"),
          cancel_label: Some(@ui.UiText::key("confirm.no")),
          destructive: false,
        }),
      )
      let banner : @ui.UiBanner = {
        id: "notice",
        text: @ui.UiText::key("notice.ready"),
        tone: Accent,
        icon: None,
        retry_action: None,
        retry_label: None,
      }
      @ui.ui_page("home", @ui.UiText::key("app.title"), [
        @ui.stack([@ui.ui_section("main", [greet, Banner(banner), Button(add)])]),
      ])
    },
  )
}

///|
fn sample_strings() -> @i18n.StringSpec {
  let raw =
    #|{
    #|  "name": "Sample",
    #|  "default_locale": "en",
    #|  "locales": ["en", "zh-Hans"],
    #|  "entries": [
    #|    { "key": "app.title", "values": { "en": "Inbox", "zh-Hans": "收件箱" } },
    #|    {
    #|      "key": "auth.welcome",
    #|      "params": [
    #|        { "name": "name", "type": "string" },
    #|        { "name": "count", "type": "int" }
    #|      ],
    #|      "values": {
    #|        "en": "Hi {name}, {count} unread",
    #|        "zh-Hans": "你好 {name}，{count} 条未读"
    #|      }
    #|    },
    #|    { "key": "action.add", "values": { "en": "Add one", "zh-Hans": "加一" } },
    #|    { "key": "notice.ready", "values": { "en": "Ready", "zh-Hans": "就绪" } },
    #|    { "key": "confirm.title", "values": { "en": "Proceed?", "zh-Hans": "继续吗？" } },
    #|    { "key": "confirm.yes", "values": { "en": "Confirm", "zh-Hans": "确认" } },
    #|    { "key": "confirm.no", "values": { "en": "Cancel", "zh-Hans": "取消" } }
    #|  ]
    #|}
  match @i18n.parse_strings(raw) {
    Ok(spec) => spec
    Err(err) => abort("invalid test strings: " + err)
  }
}

///|
test "strings resolves UiText::Key across content, actions, control, inspect, and state" {
  let strings = sample_strings()
  let report = @driver.run(
    localized_app(),
    [
      {
        "cmd": "content",
        "expect": {
          "title": { "kind": "key", "key": "app.title", "text": "Inbox" },
          "items": [
            {
              "item": {
                "title": {
                  "kind": "key",
                  "key": "auth.welcome",
                  "text": "Hi Kai, 2 unread",
                },
                "subtitle": { "kind": "key", "key": "unknown.subtitle" },
              },
            },
            {
              "item": {
                "banner": {
                  "text": {
                    "kind": "key",
                    "key": "notice.ready",
                    "text": "Ready",
                  },
                },
              },
            },
            {
              "item": {
                "button": {
                  "label": {
                    "kind": "key",
                    "key": "action.add",
                    "text": "Add one",
                  },
                },
              },
            },
          ],
        },
      },
      {
        "cmd": "actions",
        "expect": {
          "items": [
            {
              "label": { "kind": "key", "key": "action.add", "text": "Add one" },
            },
          ],
        },
      },
      {
        "cmd": "control",
        "id": "add",
        "expect": {
          "control": {
            "label": { "kind": "key", "key": "action.add", "text": "Add one" },
          },
        },
      },
      {
        "cmd": "viewport",
        "rev": "current",
        "width": 390,
        "locale": "zh_Hans_CN",
      },
      {
        "cmd": "content",
        "expect": {
          "title": { "kind": "key", "key": "app.title", "text": "收件箱" },
          "items": [
            { "item": { "title": { "text": "你好 Kai，2 条未读" } } },
            { "item": { "banner": { "text": { "text": "就绪" } } } },
            { "item": { "button": { "label": { "text": "加一" } } } },
          ],
        },
      },
      {
        "cmd": "inspect",
        "expect": {
          "screen": "home",
          "controls": [
            { "id": "add", "label": { "key": "action.add", "text": "加一" } },
          ],
        },
      },
      {
        "cmd": "activate",
        "id": "add",
        "rev": "current",
        "expect": {
          "confirm": {
            "title": { "key": "confirm.title", "text": "继续吗？" },
            "confirm_label": { "key": "confirm.yes", "text": "确认" },
            "cancel_label": { "key": "confirm.no", "text": "取消" },
          },
        },
      },
      { "cmd": "cancel", "rev": "current" },
    ],
    strings~,
  )
  assert_true(report is { "ok": true, .. }, msg=report.stringify())
  // Without strings, UiText::Key keeps its existing raw shape without "text".
  let raw_driver = @driver.Driver::new(localized_app()).unwrap()
  let raw_content = raw_driver.command({ "cmd": "content" })
  assert_true(
    raw_content
    is {
      "title": { "kind": "key", "key": "app.title", "text"? : None, .. },
      ..
    },
  )
}
