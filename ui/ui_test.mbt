///| Unit tests for `dengui/ui` codec, lookup, i18n collection, and safety audits.

///|
fn sample_confirm() -> @ui.UiConfirm {
  {
    title: @ui.UiText::key("me.sign_out_confirm_title"),
    body: Some(@ui.UiText::key("me.sign_out_confirm_body")),
    confirm_label: @ui.UiText::key("me.sign_out"),
    cancel_label: Some(@ui.UiText::key("app.cancel")),
    destructive: true,
  }
}

///|
fn sample_full_screen() -> @ui.UiScreen {
  let sign_out_action = @ui.ui_dispatch(
    Json::object({ "type": Json::string("sign_out") }),
    confirm=Some(sample_confirm()),
  )
  let open_diag = @ui.ui_open_sheet("diagnostics")
  let theme_options : Array[@ui.UiOption] = [
    {
      value: "system",
      label: @ui.UiText::key("me.theme_system"),
      action: @ui.ui_dispatch(
        Json::object({
          "type": Json::string("set_theme_mode"),
          "mode": Json::string("system"),
        }),
      ),
    },
    {
      value: "light",
      label: @ui.UiText::key("me.theme_light"),
      action: @ui.ui_dispatch(
        Json::object({
          "type": Json::string("set_theme_mode"),
          "mode": Json::string("light"),
        }),
      ),
    },
    {
      value: "dark",
      label: @ui.UiText::key("me.theme_dark"),
      action: @ui.ui_dispatch(
        Json::object({
          "type": Json::string("set_theme_mode"),
          "mode": Json::string("dark"),
        }),
      ),
    },
  ]
  let diag_sheet : @ui.UiSheet = {
    id: "diagnostics",
    title: @ui.UiText::key("me.diagnostics_cta"),
    sections: [
      @ui.ui_section(
        "diag_rows",
        [
          @ui.ui_row(
            "realtime",
            @ui.UiText::key("me.label_realtime"),
            value=@ui.UiText::key("realtime.status_connected"),
            icon=@ui.UiIcon::Shield,
            tone=@ui.UiTone::Positive,
          ),
          @ui.UiItem::Divider,
          @ui.ui_row(
            "stats",
            @ui.UiText::key("me.label_local_store"),
            value=@ui.UiText::key("me.local_store_ready", args={
              "version": "3",
            }),
          ),
        ],
        header=Some(@ui.UiText::key("me.section_diagnostics")),
      ),
    ],
  }
  @ui.ui_screen(
    "me_ui",
    @ui.UiText::key("me.title"),
    [
      @ui.ui_section("banner_sec", [
        @ui.UiItem::Banner({
          id: "conn",
          text: @ui.UiText::key("realtime.banner_connecting"),
          tone: @ui.UiTone::Secondary,
          icon: Some(@ui.UiIcon::Refresh),
          retry_action: Some(
            @ui.ui_dispatch(
              Json::object({ "type": Json::string("realtime_retry") }),
            ),
          ),
          retry_label: Some(@ui.UiText::key("app.retry")),
        }),
      ]),
      @ui.composed_section(
        "account_sec",
        @ui.hero(
          "profile",
          @ui.UiText::literal("Haolin"),
          subtitle=@ui.UiText::literal("haolin@gmail.com"),
          mono_detail="#USER_HAOLIN",
          primary_action=@ui.ui_button(
            "roam",
            @ui.UiText::key("explore.cta_next"),
            @ui.ui_dispatch(
              Json::object({ "type": Json::string("explore_roam_next") }),
            ),
            role=@ui.UiButtonRole::Primary,
            icon=Some(@ui.UiIcon::Globe),
          ),
          secondary_action=@ui.ui_button(
            "windows",
            @ui.UiText::key("explore.blocks_title"),
            open_diag,
            role=@ui.UiButtonRole::Secondary,
            icon=Some(@ui.UiIcon::Buildings),
          ),
        ),
        header=Some(@ui.UiText::key("me.section_account")),
      ),
      @ui.ui_section(
        "prefs_sec",
        [
          @ui.ui_row(
            "diag_btn",
            @ui.UiText::key("me.diagnostics_cta"),
            action=open_diag,
            subtitle=@ui.UiText::key("me.section_diagnostics"),
            value=@ui.UiText::key("me.mode_live"),
            icon=@ui.UiIcon::Wrench,
            tone=@ui.UiTone::Default,
            accessory=@ui.UiAccessory::Badge(@ui.UiText::literal("1")),
          ),
          @ui.UiItem::Toggle(
            id="mute_toggle",
            title=@ui.UiText::literal("Notifications"),
            subtitle=Some(@ui.UiText::literal("Push alerts")),
            checked=true,
            action=@ui.ui_dispatch(
              Json::object({ "type": Json::string("toggle_mute") }),
            ),
          ),
          @ui.UiItem::Picker(
            id="theme_picker",
            title=@ui.UiText::key("me.section_appearance"),
            style=@ui.UiPickerStyle::Segmented,
            selected="system",
            options=theme_options,
          ),
        ],
        header=Some(@ui.UiText::key("me.section_appearance")),
      ),
      @ui.composed_section(
        "empty_sec",
        @ui.column(
          [
            @ui.empty_state(
              "no_comp",
              @ui.UiText::key("inbox.empty_title_none"),
              @ui.UiText::key("inbox.empty_desc_none"),
              action=@ui.ui_button(
                "meet",
                @ui.UiText::key("me.meet_companion_cta"),
                @ui.ui_dispatch(
                  Json::object({
                    "type": Json::string("open_companion_creation"),
                  }),
                ),
                role=@ui.UiButtonRole::Primary,
              ),
            ),
            @ui.item(
              @ui.UiItem::Button(
                @ui.ui_button(
                  "sign_out",
                  @ui.UiText::key("me.sign_out"),
                  sign_out_action,
                  icon=Some(@ui.UiIcon::SignOut),
                  role=@ui.UiButtonRole::Destructive,
                ),
              ),
            ),
          ],
          gap=12,
        ),
      ),
    ],
    title_mode=@ui.UiTitleMode::Large,
    sheets=[diag_sheet],
  )
}

///|
test "ui_screen full JSON round-trip and safety audit" {
  let screen = sample_full_screen()
  let encoded = screen.to_json_value()
  let decoded = @ui.UiScreen::from_json_value(encoded)
  assert_eq(decoded, Ok(screen))
  assert_eq(@ui.audit_safety(screen), [])

  let keys = @ui.collect_i18n_keys(screen)
  assert_true(keys.contains("me.title"))
  assert_true(keys.contains("me.sign_out_confirm_title"))
  assert_true(keys.contains("realtime.status_connected"))
  assert_true(keys.contains("me.local_store_ready"))

  let sign_out_act = @ui.find_action(screen, "sign_out")
  assert_true(sign_out_act is Some(_))
  assert_true(@ui.find_action(screen, "nonexistent") is None)
}

///|
test "audit_safety rejects unsafe destructive button, empty section, unknown sheet, invalid picker" {
  let unsafe_screen : @ui.UiScreen = @ui.ui_screen(
    "bad",
    @ui.UiText::literal(""),
    [
      @ui.ui_section("empty", []),
      @ui.ui_section("controls", [
        @ui.UiItem::Button(
          @ui.ui_button(
            "danger",
            @ui.UiText::literal("Delete"),
            @ui.ui_dispatch(Json::object({ "type": Json::string("delete") })),
            role=@ui.UiButtonRole::Destructive,
          ),
        ),
        @ui.UiItem::Picker(
          id="p",
          title=@ui.UiText::literal("Pick"),
          style=@ui.UiPickerStyle::Menu,
          selected="missing",
          options=[
            {
              value: "only",
              label: @ui.UiText::literal("Only"),
              action: @ui.ui_open_sheet("ghost_sheet"),
            },
          ],
        ),
      ]),
    ],
  )
  let errs = @ui.audit_safety(unsafe_screen)
  assert_true(errs.length() >= 5)
}

///|
test "codec decodes all enum variants and rejects malformed payloads" {
  let icons : Array[@ui.UiIcon] = [
    Sparkles,
    Person,
    Globe,
    Buildings,
    Chat,
    Wrench,
    SignOut,
    Search,
    Check,
    Refresh,
    Info,
    Warning,
    Shield,
    Clock,
    Home,
    Bookmark,
    Settings,
    Heart,
    Plus,
    Trash,
    Calendar,
    Mail,
    @ui.svg_icon("M3 13h4l3-7 4 14 3-7h4"),
    @ui.asset_icon("icons/pulse.png"),
  ]
  for icon in icons {
    assert_true(icon.valid())
    assert_eq(@ui.UiIcon::from_json_value(icon.to_json_value()), Ok(icon))
  }
  for
    bad_icon in [
      "unknown", "svg:", "svg:<script>", "svg:123", "asset:", "asset:../secret.png",
      "asset:/abs.png", "asset:https://x.com/a.png",
    ] {
    assert_true(@ui.UiIcon::from_json_value(Json::string(bad_icon)) is Err(_))
  }
  assert_false(@ui.svg_icon("<bad>").valid())
  assert_false(@ui.asset_icon("../secret.png").valid())
  assert_false(
    @ui.audit_safety(
      @ui.ui_screen("bad-icon", Literal("Bad"), [
        @ui.ui_section("s", [
          @ui.ui_row("r", Literal("R"), icon=@ui.svg_icon("123")),
        ]),
      ]),
    ).is_empty(),
  )
  assert_false(
    @ui.audit_safety(
      @ui.ui_screen("bad-asset", Literal("Bad"), [
        @ui.ui_section("s", [
          Button(
            @ui.ui_button(
              "b",
              Literal("B"),
              @ui.ui_event(1),
              icon=Some(@ui.asset_icon("/abs.png")),
            ),
          ),
        ]),
      ]),
    ).is_empty(),
  )
  let tones : Array[@ui.UiTone] = [
    Default,
    Secondary,
    Accent,
    Destructive,
    Positive,
    Warning,
  ]
  for tone in tones {
    assert_eq(@ui.UiTone::from_json_value(tone.to_json_value()), Ok(tone))
  }
  let roles : Array[@ui.UiButtonRole] = [Primary, Secondary, Destructive, Plain]
  for role in roles {
    assert_eq(@ui.UiButtonRole::from_json_value(role.to_json_value()), Ok(role))
  }
  let accessories : Array[@ui.UiAccessory] = [
    Empty,
    Chevron,
    Checkmark,
    Badge(@ui.UiText::literal("9+")),
  ]
  for acc in accessories {
    assert_eq(@ui.UiAccessory::from_json_value(acc.to_json_value()), Ok(acc))
  }
  assert_eq(
    @ui.UiTitleMode::from_json_value(Json::string("inline")),
    Ok(Inline),
  )
  assert_true(@ui.UiScreen::from_json_value(Json::null()) is Err(_))
  assert_true(
    @ui.UiText::from_json_value(Json::object({ "kind": Json::string("bad") }))
    is Err(_),
  )
  assert_true(@ui.UiIcon::from_json_value(Json::string("unknown")) is Err(_))

  let full = sample_full_screen()
  assert_true(@ui.find_action(full, "explore_roam_next") is Some(_))
  assert_true(@ui.find_action(full, "toggle_mute") is Some(_))
  assert_true(@ui.find_action(full, "set_theme_mode") is Some(_))
  assert_true(@ui.find_action(full, "realtime_retry") is Some(_))
  assert_true(@ui.find_action(full, "open_companion_creation") is Some(_))

  let sheet_screen = @ui.ui_screen(
    "sheet_host",
    @ui.UiText::literal("Host"),
    [
      @ui.ui_section("s1", [
        @ui.ui_row(
          "row",
          @ui.UiText::literal("Danger"),
          tone=Destructive,
          action={
            event_json: None,
            open_sheet: None,
            dismiss_sheet: false,
            confirm: None,
          },
        ),
      ]),
    ],
    sheets=[
      {
        id: "sh",
        title: @ui.UiText::literal(""),
        sections: [
          @ui.ui_section("sh_s", [
            @ui.UiItem::Button(
              @ui.ui_button(
                "in_sheet",
                @ui.UiText::literal("Go"),
                @ui.ui_dispatch(
                  Json::object({ "type": Json::string("in_sheet_ev") }),
                ),
              ),
            ),
          ]),
        ],
      },
    ],
  )
  assert_true(@ui.find_action(sheet_screen, "in_sheet_ev") is Some(_))
  assert_true(@ui.audit_safety(sheet_screen).length() >= 3)
  assert_true(@ui.UiScreen::from_json_value(Json::object({})) is Err(_))
  assert_true(
    @ui.UiScreen::from_json_value(Json::object({ "id": Json::number(1.0) }))
    is Err(_),
  )
  assert_true(@ui.UiTone::from_json_value(Json::string("unknown")) is Err(_))
  assert_true(
    @ui.UiButtonRole::from_json_value(Json::string("unknown")) is Err(_),
  )
  assert_true(
    @ui.UiPickerStyle::from_json_value(Json::string("unknown")) is Err(_),
  )
  assert_true(
    @ui.UiAccessory::from_json_value(
      Json::object({ "kind": Json::string("bad") }),
    )
    is Err(_),
  )
  assert_true(
    @ui.UiItem::from_json_value(
      Json::object({ "kind": Json::string("unknown") }),
    )
    is Err(_),
  )
}
