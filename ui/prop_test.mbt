///| Property-based round-trip and safety tests for `dengui/ui`.

///|
fn pick_tone(idx : Int32) -> @ui.UiTone {
  match (idx & 0x7fff_ffff) % 6 {
    0 => Default
    1 => Secondary
    2 => Accent
    3 => Destructive
    4 => Positive
    _ => Warning
  }
}

///|
fn pick_icon(idx : Int32) -> @ui.UiIcon {
  match (idx & 0x7fff_ffff) % 14 {
    0 => Sparkles
    1 => Person
    2 => Globe
    3 => Buildings
    4 => Chat
    5 => Wrench
    6 => SignOut
    7 => Search
    8 => Check
    9 => Refresh
    10 => Info
    11 => Warning
    12 => Shield
    _ => Clock
  }
}

///|
fn prop_ui_screen_json_roundtrip(
  input : (String, String, Int32, Int32, Bool),
) -> Bool {
  let (raw_title, raw_sub, tone_seed, icon_seed, confirmed) = input
  let title_str = if raw_title.trim() == "" { "Title" } else { raw_title }
  let tone = pick_tone(tone_seed)
  let icon = pick_icon(icon_seed)
  let confirm : @ui.UiConfirm? = if confirmed {
    Some({
      title: @ui.UiText::literal("Confirm"),
      body: Some(@ui.UiText::literal(raw_sub)),
      confirm_label: @ui.UiText::literal("OK"),
      cancel_label: None,
      destructive: true,
    })
  } else {
    None
  }
  let screen = @ui.ui_screen("prop_screen", @ui.UiText::literal(title_str), [
    @ui.ui_section("sec", [
      @ui.UiItem::Row(
        id="r1",
        title=@ui.UiText::literal(title_str),
        subtitle=Some(@ui.UiText::literal(raw_sub)),
        value=Some(@ui.UiText::key("k.val")),
        icon=Some(icon),
        tone~,
        accessory=@ui.UiAccessory::Chevron,
        disabled=false,
        action=Some(
          @ui.ui_dispatch(
            Json::object({ "type": Json::string("tap") }),
            confirm~,
          ),
        ),
        actions=[],
        content=None,
      ),
      @ui.UiItem::Button(
        @ui.ui_button(
          "b1",
          @ui.UiText::literal("Go"),
          @ui.ui_dispatch(
            Json::object({ "type": Json::string("go") }),
            confirm~,
          ),
          role=if confirmed { Destructive } else { Primary },
        ),
      ),
    ]),
  ])
  let decoded = @ui.UiScreen::from_json_value(screen.to_json_value())
  if decoded != Ok(screen) {
    return false
  }
  if confirmed || !(tone is Destructive) {
    @ui.audit_safety(screen).is_empty()
  } else {
    !@ui.audit_safety(screen).is_empty()
  }
}

///|
test "prop_ui_screen_json_roundtrip_and_safety" {
  @qc.quick_check_fn(prop_ui_screen_json_roundtrip, max_success=200)
}
