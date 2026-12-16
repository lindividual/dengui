///|
fn write_json_string(buf : StringBuilder, s : String) -> Unit {
  for c in s {
    if c < ' ' || c == '"' || c == '\\' {
      buf.write_string(Json::string(s).stringify())
      return
    }
  }
  buf.write_char('"')
  buf.write_string(s)
  buf.write_char('"')
}

///|
fn write_bool(buf : StringBuilder, value : Bool) -> Unit {
  buf.write_string(if value { "true" } else { "false" })
}

///|
fn write_int32(buf : StringBuilder, value : Int32) -> Unit {
  buf.write_string(value.to_string())
}

///|
fn write_int(buf : StringBuilder, value : Int32) -> Unit {
  buf.write_string(value.to_string())
}

///|
fn write_opt_string(buf : StringBuilder, value : String?) -> Unit {
  match value {
    Some(s) => write_json_string(buf, s)
    None => buf.write_string("null")
  }
}

///|
fn write_opt_icon(buf : StringBuilder, value : UiIcon?) -> Unit {
  match value {
    Some(icon) => write_json_string(buf, icon.to_wire())
    None => buf.write_string("null")
  }
}

///|
fn write_opt_int32(buf : StringBuilder, value : Int32?) -> Unit {
  match value {
    Some(n) => write_int32(buf, n)
    None => buf.write_string("null")
  }
}

///|
fn write_ui_text(buf : StringBuilder, text : UiText) -> Unit {
  match text {
    Literal(s) => {
      buf.write_string("{\"kind\":\"literal\",\"text\":")
      write_json_string(buf, s)
      buf.write_char('}')
    }
    Key(key, args) => {
      buf.write_string("{\"kind\":\"key\",\"key\":")
      write_json_string(buf, key)
      buf.write_string(",\"args\":{")
      let mut first = true
      for k, v in args {
        if !first {
          buf.write_char(',')
        }
        first = false
        write_json_string(buf, k)
        buf.write_char(':')
        write_json_string(buf, v)
      }
      buf.write_string("}}")
    }
  }
}

///|
fn write_opt_text(buf : StringBuilder, value : UiText?) -> Unit {
  match value {
    Some(text) => write_ui_text(buf, text)
    None => buf.write_string("null")
  }
}

///|
fn write_ui_accessory(buf : StringBuilder, acc : UiAccessory) -> Unit {
  match acc {
    Empty => buf.write_string("{\"kind\":\"none\"}")
    Chevron => buf.write_string("{\"kind\":\"chevron\"}")
    Checkmark => buf.write_string("{\"kind\":\"checkmark\"}")
    Badge(text) => {
      buf.write_string("{\"kind\":\"badge\",\"text\":")
      write_ui_text(buf, text)
      buf.write_char('}')
    }
  }
}

///|
fn write_ui_confirm(buf : StringBuilder, confirm : UiConfirm) -> Unit {
  buf.write_string("{\"title\":")
  write_ui_text(buf, confirm.title)
  buf.write_string(",\"body\":")
  write_opt_text(buf, confirm.body)
  buf.write_string(",\"confirm_label\":")
  write_ui_text(buf, confirm.confirm_label)
  buf.write_string(",\"cancel_label\":")
  write_opt_text(buf, confirm.cancel_label)
  buf.write_string(",\"destructive\":")
  write_bool(buf, confirm.destructive)
  buf.write_char('}')
}

///|
fn write_ui_action(buf : StringBuilder, action : UiAction) -> Unit {
  buf.write_string("{\"event_json\":")
  match action.event_json {
    Some(ev) => buf.write_string(ev.stringify())
    None => buf.write_string("null")
  }
  buf.write_string(",\"open_sheet\":")
  write_opt_string(buf, action.open_sheet)
  buf.write_string(",\"dismiss_sheet\":")
  write_bool(buf, action.dismiss_sheet)
  buf.write_string(",\"confirm\":")
  match action.confirm {
    Some(confirm) => write_ui_confirm(buf, confirm)
    None => buf.write_string("null")
  }
  buf.write_char('}')
}

///|
fn write_opt_action(buf : StringBuilder, value : UiAction?) -> Unit {
  match value {
    Some(action) => write_ui_action(buf, action)
    None => buf.write_string("null")
  }
}

///|
fn write_ui_button(buf : StringBuilder, button : UiButton) -> Unit {
  buf.write_string("{\"id\":")
  write_json_string(buf, button.id)
  buf.write_string(",\"label\":")
  write_ui_text(buf, button.label)
  buf.write_string(",\"icon\":")
  write_opt_icon(buf, button.icon)
  buf.write_string(",\"role\":")
  write_json_string(buf, button.role.to_wire())
  buf.write_string(",\"disabled\":")
  write_bool(buf, button.disabled)
  buf.write_string(",\"action\":")
  write_ui_action(buf, button.action)
  buf.write_char('}')
}

///|
fn write_opt_button(buf : StringBuilder, value : UiButton?) -> Unit {
  match value {
    Some(button) => write_ui_button(buf, button)
    None => buf.write_string("null")
  }
}

///|
fn write_ui_banner(buf : StringBuilder, banner : UiBanner) -> Unit {
  buf.write_string("{\"id\":")
  write_json_string(buf, banner.id)
  buf.write_string(",\"text\":")
  write_ui_text(buf, banner.text)
  buf.write_string(",\"tone\":")
  write_json_string(buf, banner.tone.to_wire())
  buf.write_string(",\"icon\":")
  write_opt_icon(buf, banner.icon)
  buf.write_string(",\"retry_action\":")
  write_opt_action(buf, banner.retry_action)
  buf.write_string(",\"retry_label\":")
  write_opt_text(buf, banner.retry_label)
  buf.write_char('}')
}

///|
fn write_ui_hero_item(buf : StringBuilder, hero : UiHeroItem) -> Unit {
  buf.write_string("{\"id\":")
  write_json_string(buf, hero.id)
  buf.write_string(",\"title\":")
  write_ui_text(buf, hero.title)
  buf.write_string(",\"subtitle\":")
  write_opt_text(buf, hero.subtitle)
  buf.write_string(",\"mono_detail\":")
  write_opt_string(buf, hero.mono_detail)
  buf.write_string(",\"avatar_seed\":")
  write_opt_string(buf, hero.avatar_seed)
  buf.write_string(",\"icon\":")
  write_opt_icon(buf, hero.icon)
  buf.write_string(",\"primary_action\":")
  write_opt_button(buf, hero.primary_action)
  buf.write_string(",\"secondary_action\":")
  write_opt_button(buf, hero.secondary_action)
  buf.write_char('}')
}

///|
fn write_ui_option(buf : StringBuilder, option : UiOption) -> Unit {
  buf.write_string("{\"value\":")
  write_json_string(buf, option.value)
  buf.write_string(",\"label\":")
  write_ui_text(buf, option.label)
  buf.write_string(",\"action\":")
  write_ui_action(buf, option.action)
  buf.write_char('}')
}

///|
fn write_ui_metric(buf : StringBuilder, metric : UiMetric) -> Unit {
  buf.write_string("{\"label\":")
  write_ui_text(buf, metric.label)
  buf.write_string(",\"value\":")
  write_ui_text(buf, metric.value)
  buf.write_char('}')
}

///|
fn write_ui_progress(buf : StringBuilder, progress : UiProgress) -> Unit {
  buf.write_string("{\"kind\":\"progress\",\"id\":")
  write_json_string(buf, progress.id)
  buf.write_string(",\"title\":")
  write_ui_text(buf, progress.title)
  buf.write_string(",\"label\":")
  write_ui_text(buf, progress.label)
  buf.write_string(",\"completed\":")
  write_opt_int32(buf, progress.completed)
  buf.write_string(",\"total\":")
  write_int32(buf, progress.total)
  buf.write_char('}')
}

///|
fn write_ui_item(buf : StringBuilder, item : UiItem) -> Unit {
  match item {
    Hero(hero) => {
      buf.write_string("{\"kind\":\"hero\",\"hero\":")
      write_ui_hero_item(buf, hero)
      buf.write_char('}')
    }
    Row(id~, title~, subtitle~, value~, icon~, avatar_seed~, tone~) => {
      buf.write_string("{\"kind\":\"row\",\"id\":")
      write_json_string(buf, id)
      buf.write_string(",\"title\":")
      write_ui_text(buf, title)
      buf.write_string(",\"subtitle\":")
      write_opt_text(buf, subtitle)
      buf.write_string(",\"value\":")
      write_opt_text(buf, value)
      buf.write_string(",\"icon\":")
      write_opt_icon(buf, icon)
      buf.write_string(",\"avatar_seed\":")
      write_opt_string(buf, avatar_seed)
      buf.write_string(",\"tone\":")
      write_json_string(buf, tone.to_wire())
      buf.write_char('}')
    }
    ActionRow(
      id~,
      title~,
      subtitle~,
      value~,
      icon~,
      avatar_seed~,
      tone~,
      accessory~,
      disabled~,
      action~,
    ) => {
      buf.write_string("{\"kind\":\"action_row\",\"id\":")
      write_json_string(buf, id)
      buf.write_string(",\"title\":")
      write_ui_text(buf, title)
      buf.write_string(",\"subtitle\":")
      write_opt_text(buf, subtitle)
      buf.write_string(",\"value\":")
      write_opt_text(buf, value)
      buf.write_string(",\"icon\":")
      write_opt_icon(buf, icon)
      buf.write_string(",\"avatar_seed\":")
      write_opt_string(buf, avatar_seed)
      buf.write_string(",\"tone\":")
      write_json_string(buf, tone.to_wire())
      buf.write_string(",\"accessory\":")
      write_ui_accessory(buf, accessory)
      buf.write_string(",\"disabled\":")
      write_bool(buf, disabled)
      buf.write_string(",\"action\":")
      write_ui_action(buf, action)
      buf.write_char('}')
    }
    TextField(id~, title~, value~, placeholder~, disabled~) => {
      buf.write_string("{\"kind\":\"text_field\",\"id\":")
      write_json_string(buf, id)
      buf.write_string(",\"title\":")
      write_ui_text(buf, title)
      buf.write_string(",\"value\":")
      write_json_string(buf, value)
      buf.write_string(",\"placeholder\":")
      write_opt_text(buf, placeholder)
      buf.write_string(",\"disabled\":")
      write_bool(buf, disabled)
      buf.write_char('}')
    }
    TextArea(
      id~,
      title~,
      value~,
      placeholder~,
      disabled~,
      min_lines~,
      max_lines~,
    ) => {
      buf.write_string("{\"kind\":\"text_area\",\"id\":")
      write_json_string(buf, id)
      buf.write_string(",\"title\":")
      write_ui_text(buf, title)
      buf.write_string(",\"value\":")
      write_json_string(buf, value)
      buf.write_string(",\"placeholder\":")
      write_opt_text(buf, placeholder)
      buf.write_string(",\"disabled\":")
      write_bool(buf, disabled)
      buf.write_string(",\"min_lines\":")
      write_int32(buf, min_lines)
      buf.write_string(",\"max_lines\":")
      write_int32(buf, max_lines)
      buf.write_char('}')
    }
    Toggle(id~, title~, subtitle~, checked~, action~) => {
      buf.write_string("{\"kind\":\"toggle\",\"id\":")
      write_json_string(buf, id)
      buf.write_string(",\"title\":")
      write_ui_text(buf, title)
      buf.write_string(",\"subtitle\":")
      write_opt_text(buf, subtitle)
      buf.write_string(",\"checked\":")
      write_bool(buf, checked)
      buf.write_string(",\"action\":")
      write_ui_action(buf, action)
      buf.write_char('}')
    }
    Picker(id~, title~, style~, selected~, options~) => {
      buf.write_string("{\"kind\":\"picker\",\"id\":")
      write_json_string(buf, id)
      buf.write_string(",\"title\":")
      write_ui_text(buf, title)
      buf.write_string(",\"style\":")
      write_json_string(buf, style.to_wire())
      buf.write_string(",\"selected\":")
      write_json_string(buf, selected)
      buf.write_string(",\"options\":[")
      for i, option in options {
        if i > 0 {
          buf.write_char(',')
        }
        write_ui_option(buf, option)
      }
      buf.write_string("]}")
    }
    Banner(banner) => {
      buf.write_string("{\"kind\":\"banner\",\"banner\":")
      write_ui_banner(buf, banner)
      buf.write_char('}')
    }
    Progress(progress) => write_ui_progress(buf, progress)
    Graphic(graphic) => {
      buf.write_string("{\"kind\":\"graphic\",\"graphic\":")
      buf.write_string(graphic.to_json_value().stringify())
      buf.write_char('}')
    }
    MetricStrip(id~, items~) => {
      buf.write_string("{\"kind\":\"metric_strip\",\"id\":")
      write_json_string(buf, id)
      buf.write_string(",\"items\":[")
      for i, metric in items {
        if i > 0 {
          buf.write_char(',')
        }
        write_ui_metric(buf, metric)
      }
      buf.write_string("]}")
    }
    Button(button) => {
      buf.write_string("{\"kind\":\"button\",\"button\":")
      write_ui_button(buf, button)
      buf.write_char('}')
    }
    EmptyState(id~, title~, body~, icon~, action~) => {
      buf.write_string("{\"kind\":\"empty_state\",\"id\":")
      write_json_string(buf, id)
      buf.write_string(",\"title\":")
      write_ui_text(buf, title)
      buf.write_string(",\"body\":")
      write_ui_text(buf, body)
      buf.write_string(",\"icon\":")
      write_opt_icon(buf, icon)
      buf.write_string(",\"action\":")
      write_opt_button(buf, action)
      buf.write_char('}')
    }
    Divider => buf.write_string("{\"kind\":\"divider\"}")
  }
}

///|
fn write_ui_section(
  buf : StringBuilder,
  section : UiSection,
  composition : NodeSpec?,
) -> Unit {
  buf.write_string("{\"id\":")
  write_json_string(buf, section.id)
  buf.write_string(",\"header\":")
  write_opt_text(buf, section.header)
  buf.write_string(",\"footer\":")
  write_opt_text(buf, section.footer)
  buf.write_string(",\"items\":[")
  for i, item in section.items {
    if i > 0 {
      buf.write_char(',')
    }
    write_ui_item(buf, item)
  }
  buf.write_char(']')
  if composition is Some(tree) {
    buf.write_string(",\"composition\":")
    buf.write_string(Json(tree).stringify())
  }
  buf.write_char('}')
}

///|
fn write_ui_sections(buf : StringBuilder, sections : Array[UiSection]) -> Unit {
  buf.write_char('[')
  for i, section in sections {
    if i > 0 {
      buf.write_char(',')
    }
    write_ui_section(buf, section, None)
  }
  buf.write_char(']')
}

///|
fn write_ui_sheets(buf : StringBuilder, sheets : Array[UiSheet]) -> Unit {
  buf.write_char('[')
  for i, sheet in sheets {
    if i > 0 {
      buf.write_char(',')
    }
    buf.write_string("{\"id\":")
    write_json_string(buf, sheet.id)
    buf.write_string(",\"title\":")
    write_ui_text(buf, sheet.title)
    buf.write_string(",\"sections\":")
    write_ui_sections(buf, sheet.sections)
    buf.write_char('}')
  }
  buf.write_char(']')
}

///|
fn write_ui_palette(buf : StringBuilder, palette : UiPalette) -> Unit {
  buf.write_string("{\"page\":")
  write_int(buf, palette.page)
  buf.write_string(",\"surface\":")
  write_int(buf, palette.surface)
  buf.write_string(",\"ink\":")
  write_int(buf, palette.ink)
  buf.write_string(",\"muted\":")
  write_int(buf, palette.muted)
  buf.write_string(",\"accent\":")
  write_int(buf, palette.accent)
  buf.write_string(",\"hero\":")
  write_int(buf, palette.hero)
  buf.write_string(",\"on_hero\":")
  write_int(buf, palette.on_hero)
  buf.write_string(",\"highlight\":")
  write_int(buf, palette.highlight)
  buf.write_char('}')
}

///|
fn write_ui_style(buf : StringBuilder, style : UiStyle) -> Unit {
  buf.write_string("{\"light\":")
  write_ui_palette(buf, style.light)
  buf.write_string(",\"dark\":")
  write_ui_palette(buf, style.dark)
  buf.write_string(",\"inset\":")
  write_int(buf, style.inset)
  buf.write_string(",\"gap\":")
  write_int(buf, style.gap)
  buf.write_string(",\"radius\":")
  write_int(buf, style.radius)
  buf.write_string(",\"min_column\":")
  write_int(buf, style.min_column)
  buf.write_string(",\"max_width\":")
  write_int(buf, style.max_width)
  buf.write_string(",\"motion_ms\":")
  write_int32(buf, style.motion_ms)
  buf.write_string(",\"serif\":")
  write_bool(buf, style.serif)
  buf.write_string(",\"rings\":")
  write_bool(buf, style.rings)
  buf.write_char('}')
}

///|
/// Serialize a screen directly into its canonical wire JSON string.
/// The output is byte-for-byte identical to `self.to_json_value().stringify()`.
pub fn UiScreen::to_json_string(self : UiScreen) -> String {
  let buf = StringBuilder(capacity=512)
  buf.write_string("{\"id\":")
  write_json_string(buf, self.id)
  buf.write_string(",\"title\":")
  write_ui_text(buf, self.title)
  buf.write_string(",\"title_mode\":")
  write_json_string(buf, self.title_mode.to_wire())
  buf.write_string(",\"sections\":")
  write_ui_sections(buf, self.sections)
  buf.write_string(",\"sheets\":")
  write_ui_sheets(buf, self.sheets)
  buf.write_char('}')
  buf.to_string()
}

///|
/// Serialize a layout directly into its canonical wire JSON string.
/// The output is byte-for-byte identical to `self.to_json_value().stringify()`.
pub fn UiLayout::to_json_string(self : UiLayout) -> String {
  let buf = StringBuilder(capacity=512)
  let screen = self.screen
  buf.write_string("{\"id\":")
  write_json_string(buf, screen.id)
  buf.write_string(",\"title\":")
  write_ui_text(buf, screen.title)
  buf.write_string(",\"title_mode\":")
  write_json_string(buf, screen.title_mode.to_wire())
  buf.write_string(",\"sections\":[")
  for i, section in screen.sections {
    if i > 0 {
      buf.write_char(',')
    }
    write_ui_section(buf, section, self.trees.get(i))
  }
  buf.write_string("],\"sheets\":")
  write_ui_sheets(buf, screen.sheets)
  if self.style.valid() {
    buf.write_string(",\"style\":")
    write_ui_style(buf, self.style)
  }
  buf.write_string(",\"layout\":[")
  for i, spec in self.groups {
    if i > 0 {
      buf.write_char(',')
    }
    buf.write_string(Json(spec).stringify())
  }
  buf.write_char(']')
  if self.labels is Some(labels) {
    buf.write_string(",\"labels\":{\"done\":")
    write_json_string(buf, labels.done)
    buf.write_string(",\"cancel\":")
    write_json_string(buf, labels.cancel)
    buf.write_string(",\"retry\":")
    write_json_string(buf, labels.retry)
    buf.write_char('}')
  }
  if self.navigation is Some(nav) {
    buf.write_string(",\"navigation\":")
    buf.write_string(Json(nav).stringify())
  }
  if self.route is Some(route) && route.valid() {
    buf.write_string(",\"route\":")
    buf.write_string(Json(route).stringify())
    if self.allows_exit {
      buf.write_string(",\"allows_exit\":true")
    }
  }
  if self.motion_theme is Some(theme) && theme.valid() {
    buf.write_string(",\"motion_theme\":")
    buf.write_string(Json(theme).stringify())
  }
  if self.presentation is Some(p) {
    buf.write_string(",\"presentation\":{\"id\":")
    write_json_string(buf, p.id)
    buf.write_string(",\"on_dismiss\":")
    buf.write_string(p.on_dismiss.stringify())
    if p.split {
      buf.write_string(",\"split\":true")
    }
    buf.write_char('}')
  }
  if self.row_source is Some(key) {
    buf.write_string(",\"row_source\":")
    write_json_string(buf, key)
  }
  if self.selected_row is Some(id) {
    buf.write_string(",\"selected_row\":")
    write_json_string(buf, id)
  }
  if !self.sheet_rows.is_empty() {
    buf.write_string(",\"sheet_rows\":")
    buf.write_string(Json(self.sheet_rows).stringify())
  }
  buf.write_char('}')
  buf.to_string()
}
