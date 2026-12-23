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
fn write_ui_text_span(buf : StringBuilder, span : UiTextSpan) -> Unit {
  buf.write_string("{\"text\":")
  write_json_string(buf, span.text)
  buf.write_string(",\"bold\":")
  write_bool(buf, span.bold)
  buf.write_string(",\"italic\":")
  write_bool(buf, span.italic)
  buf.write_string(",\"code\":")
  write_bool(buf, span.code)
  buf.write_string(",\"strikethrough\":")
  write_bool(buf, span.strikethrough)
  buf.write_string(",\"underline\":")
  write_bool(buf, span.underline)
  if span.tone is Some(t) {
    buf.write_string(",\"tone\":")
    write_json_string(buf, t.to_wire())
  }
  if span.link is Some(url) {
    buf.write_string(",\"link\":")
    write_json_string(buf, url)
  }
  buf.write_char('}')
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
    Rich(rich) => {
      buf.write_string("{\"kind\":\"rich\",\"spans\":[")
      for i, sp in rich.spans {
        if i > 0 {
          buf.write_char(',')
        }
        write_ui_text_span(buf, sp)
      }
      buf.write_char(']')
      if rich.line_limit is Some(lim) {
        buf.write_string(",\"line_limit\":")
        write_int32(buf, lim)
      }
      if rich.selectable {
        buf.write_string(",\"selectable\":true")
      }
      buf.write_char('}')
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
fn write_ui_button(
  buf : StringBuilder,
  button : UiButton,
  appearance? : UiButtonStyle,
) -> Unit {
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
  if button.content is Some(slot) {
    buf.write_string(",\"content\":")
    buf.write_string(slot.to_json_value().stringify())
  }
  if appearance is Some(style) {
    buf.write_string(",\"appearance\":")
    buf.write_string(Json(style.looks.variants).stringify())
  }
  buf.write_char('}')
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
fn write_ui_toast(buf : StringBuilder, toast : UiToast) -> Unit {
  buf.write_string("{\"id\":")
  write_json_string(buf, toast.id)
  buf.write_string(",\"message\":")
  write_ui_text(buf, toast.message)
  buf.write_string(",\"tone\":")
  write_json_string(buf, toast.tone.to_wire())
  buf.write_string(",\"duration_ms\":")
  write_int32(buf, toast.duration_ms)
  buf.write_string(",\"action\":")
  match toast.action {
    Some(btn) => write_ui_button(buf, btn)
    None => buf.write_string("null")
  }
  buf.write_string(",\"on_dismiss\":")
  write_opt_action(buf, toast.on_dismiss)
  buf.write_char('}')
}

///|
fn write_ui_search(buf : StringBuilder, search : UiSearch) -> Unit {
  buf.write_string("{\"id\":")
  write_json_string(buf, search.id)
  buf.write_string(",\"value\":")
  write_json_string(buf, search.value)
  buf.write_string(",\"placeholder\":")
  write_opt_text(buf, search.placeholder)
  buf.write_string(",\"disabled\":")
  write_bool(buf, search.disabled)
  buf.write_string(",\"on_submit\":")
  write_opt_action(buf, search.on_submit)
  buf.write_char('}')
}

///|
fn write_ui_focus(buf : StringBuilder, focus : UiFocus) -> Unit {
  buf.write_string("{\"id\":")
  write_json_string(buf, focus.id)
  buf.write_string(",\"seq\":")
  write_int32(buf, focus.seq)
  buf.write_char('}')
}

///|
fn write_ui_scroll_target(buf : StringBuilder, target : UiScrollTarget) -> Unit {
  buf.write_string("{\"id\":")
  write_json_string(buf, target.id)
  buf.write_string(",\"anchor\":")
  write_json_string(buf, target.anchor.to_wire_string())
  buf.write_string(",\"animated\":")
  buf.write_string(if target.animated { "true" } else { "false" })
  buf.write_string(",\"seq\":")
  write_int32(buf, target.seq)
  buf.write_char('}')
}

///|
fn write_ui_shortcut(buf : StringBuilder, shortcut : UiShortcut) -> Unit {
  buf.write_string("{\"id\":")
  write_json_string(buf, shortcut.id)
  buf.write_string(",\"key\":")
  write_json_string(buf, shortcut.key)
  buf.write_string(",\"modifiers\":[")
  for i, m in shortcut.modifiers {
    if i > 0 {
      buf.write_char(',')
    }
    write_json_string(buf, m.to_wire())
  }
  buf.write_string("],\"label\":")
  write_opt_text(buf, shortcut.label)
  buf.write_string(",\"action\":")
  write_ui_action(buf, shortcut.action)
  buf.write_string(",\"allow_in_input\":")
  write_bool(buf, shortcut.allow_in_input)
  buf.write_char('}')
}

///|
fn write_ui_shortcuts(
  buf : StringBuilder,
  shortcuts : Array[UiShortcut],
) -> Unit {
  buf.write_char('[')
  for i, shortcut in shortcuts {
    if i > 0 {
      buf.write_char(',')
    }
    write_ui_shortcut(buf, shortcut)
  }
  buf.write_char(']')
}

///|
fn write_double(buf : StringBuilder, value : Double) -> Unit {
  buf.write_string(Json::number(value).stringify())
}

///|
fn write_ui_buttons(buf : StringBuilder, buttons : Array[UiButton]) -> Unit {
  buf.write_char('[')
  for i, button in buttons {
    if i > 0 {
      buf.write_char(',')
    }
    write_ui_button(buf, button)
  }
  buf.write_char(']')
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
fn write_ui_item(
  buf : StringBuilder,
  item : UiItem,
  styles : Map[String, UiButtonStyle],
) -> Unit {
  match item {
    Row(
      id~,
      title~,
      subtitle~,
      value~,
      icon~,
      tone~,
      accessory~,
      disabled~,
      action~,
      actions~,
      content~,
    ) => {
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
      buf.write_string(",\"tone\":")
      write_json_string(buf, tone.to_wire())
      buf.write_string(",\"accessory\":")
      write_ui_accessory(buf, accessory)
      buf.write_string(",\"disabled\":")
      write_bool(buf, disabled)
      buf.write_string(",\"action\":")
      write_opt_action(buf, action)
      buf.write_string(",\"actions\":")
      write_ui_buttons(buf, actions)
      if content is Some(slot) {
        buf.write_string(",\"content\":")
        buf.write_string(slot.to_json_value().stringify())
      }
      buf.write_char('}')
    }
    TextField(
      id~,
      title~,
      value~,
      placeholder~,
      disabled~,
      secure~,
      keyboard~,
      submit_label~,
      on_submit~,
      error~,
    ) => {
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
      if secure {
        buf.write_string(",\"secure\":true")
      }
      if keyboard != Default {
        buf.write_string(",\"keyboard\":")
        write_json_string(buf, keyboard.to_wire())
      }
      if submit_label != Default {
        buf.write_string(",\"submit_label\":")
        write_json_string(buf, submit_label.to_wire())
      }
      if on_submit is Some(a) {
        buf.write_string(",\"on_submit\":")
        write_ui_action(buf, a)
      }
      if error is Some(e) {
        buf.write_string(",\"error\":")
        write_ui_text(buf, e)
      }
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
      error~,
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
      if error is Some(e) {
        buf.write_string(",\"error\":")
        write_ui_text(buf, e)
      }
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
    Slider(id~, title~, value~, min~, max~, step~, label~, disabled~) => {
      buf.write_string("{\"kind\":\"slider\",\"id\":")
      write_json_string(buf, id)
      buf.write_string(",\"title\":")
      write_ui_text(buf, title)
      buf.write_string(",\"value\":")
      write_double(buf, value)
      buf.write_string(",\"min\":")
      write_double(buf, min)
      buf.write_string(",\"max\":")
      write_double(buf, max)
      buf.write_string(",\"step\":")
      write_double(buf, step)
      buf.write_string(",\"label\":")
      write_opt_text(buf, label)
      buf.write_string(",\"disabled\":")
      write_bool(buf, disabled)
      buf.write_char('}')
    }
    DatePicker(id~, title~, value~, mode~, min~, max~, disabled~) => {
      buf.write_string("{\"kind\":\"date_picker\",\"id\":")
      write_json_string(buf, id)
      buf.write_string(",\"title\":")
      write_ui_text(buf, title)
      buf.write_string(",\"value\":")
      write_json_string(buf, value)
      buf.write_string(",\"mode\":")
      write_json_string(buf, mode.to_wire())
      buf.write_string(",\"min\":")
      write_opt_string(buf, min)
      buf.write_string(",\"max\":")
      write_opt_string(buf, max)
      buf.write_string(",\"disabled\":")
      write_bool(buf, disabled)
      buf.write_char('}')
    }
    Menu(id~, title~, icon~, disabled~, actions~, content~) => {
      buf.write_string("{\"kind\":\"menu\",\"id\":")
      write_json_string(buf, id)
      buf.write_string(",\"title\":")
      write_ui_text(buf, title)
      buf.write_string(",\"icon\":")
      write_opt_icon(buf, icon)
      buf.write_string(",\"disabled\":")
      write_bool(buf, disabled)
      buf.write_string(",\"actions\":")
      write_ui_buttons(buf, actions)
      if content is Some(slot) {
        buf.write_string(",\"content\":")
        buf.write_string(slot.to_json_value().stringify())
      }
      buf.write_char('}')
    }
    SearchPicker(
      id~,
      title~,
      selected~,
      options~,
      placeholder~,
      clearable~,
      disabled~,
    ) => {
      buf.write_string("{\"kind\":\"search_picker\",\"id\":")
      write_json_string(buf, id)
      buf.write_string(",\"title\":")
      write_ui_text(buf, title)
      buf.write_string(",\"selected\":")
      write_opt_string(buf, selected)
      buf.write_string(",\"placeholder\":")
      write_opt_text(buf, placeholder)
      buf.write_string(",\"clearable\":")
      write_bool(buf, clearable)
      buf.write_string(",\"disabled\":")
      write_bool(buf, disabled)
      buf.write_string(",\"options\":[")
      for i, c in options {
        if i > 0 {
          buf.write_char(',')
        }
        buf.write_string("{\"value\":")
        write_json_string(buf, c.value)
        buf.write_string(",\"label\":")
        write_ui_text(buf, c.label)
        if c.detail is Some(d) {
          buf.write_string(",\"detail\":")
          write_ui_text(buf, d)
        }
        if c.icon is Some(ic) {
          buf.write_string(",\"icon\":")
          write_json_string(buf, ic.to_wire())
        }
        buf.write_char('}')
      }
      buf.write_string("]}")
    }
    Table(id~, title~, columns~, rows~, sort~, striped~) => {
      buf.write_string("{\"kind\":\"table\",\"id\":")
      write_json_string(buf, id)
      buf.write_string(",\"title\":")
      write_ui_text(buf, title)
      buf.write_string(",\"columns\":[")
      for i, c in columns {
        if i > 0 {
          buf.write_char(',')
        }
        buf.write_string("{\"id\":")
        write_json_string(buf, c.id)
        buf.write_string(",\"title\":")
        write_ui_text(buf, c.title)
        if c.align != Start {
          buf.write_string(",\"align\":")
          write_json_string(buf, c.align.to_wire())
        }
        if c.sortable {
          buf.write_string(",\"sortable\":true")
        }
        if c.width is Some(w) {
          buf.write_string(",\"width\":")
          write_int32(buf, w)
        }
        buf.write_char('}')
      }
      buf.write_string("],\"rows\":[")
      for i, r in rows {
        if i > 0 {
          buf.write_char(',')
        }
        buf.write_string("{\"id\":")
        write_json_string(buf, r.id)
        buf.write_string(",\"cells\":[")
        for j, cell in r.cells {
          if j > 0 {
            buf.write_char(',')
          }
          write_ui_text(buf, cell)
        }
        buf.write_char(']')
        if r.action is Some(a) {
          buf.write_string(",\"action\":")
          write_ui_action(buf, a)
        }
        if !r.cell_contents.is_empty() {
          buf.write_string(",\"cell_contents\":{")
          let mut first = true
          for col_index, slot in r.cell_contents {
            if !first {
              buf.write_char(',')
            }
            first = false
            write_json_string(buf, col_index.to_string())
            buf.write_char(':')
            buf.write_string(slot.to_json_value().stringify())
          }
          buf.write_char('}')
        }
        buf.write_char('}')
      }
      buf.write_char(']')
      if sort is Some(s) {
        buf.write_string(",\"sort\":{\"column\":")
        write_json_string(buf, s.column)
        buf.write_string(",\"direction\":")
        write_json_string(buf, s.direction.to_wire())
        buf.write_char('}')
      }
      if striped {
        buf.write_string(",\"striped\":true")
      }
      buf.write_char('}')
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
    Button(button) => {
      buf.write_string("{\"kind\":\"button\",\"button\":")
      write_ui_button(buf, button, appearance?=styles.get(button.id))
      buf.write_char('}')
    }
    Divider => buf.write_string("{\"kind\":\"divider\"}")
  }
}

///|
fn write_ui_section(buf : StringBuilder, section : UiSection) -> Unit {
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
    write_ui_item(buf, item, section.button_styles)
  }
  buf.write_char(']')
  if section.sticky_header {
    buf.write_string(",\"sticky_header\":true")
  }
  if section.reorderable {
    buf.write_string(",\"reorderable\":true")
  }
  if section.grid is Some(g) {
    buf.write_string(",\"grid\":{\"spacing\":")
    buf.write_string(g.spacing.to_string())
    if g.columns is Some(c) {
      buf.write_string(",\"columns\":")
      buf.write_string(c.to_string())
    }
    if g.min_width is Some(w) {
      buf.write_string(",\"min_width\":")
      buf.write_string(w.to_string())
    }
    buf.write_char('}')
  }
  if section.composition is Some(tree) {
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
    write_ui_section(buf, section)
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
  buf.write_string(",\"sections\":")
  write_ui_sections(buf, screen.sections)
  buf.write_string(",\"sheets\":")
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
  if self.floating_bars is Some(bars) {
    buf.write_string(",\"floating_bars\":")
    buf.write_string(Json(bars).stringify())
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
    if p.placement != Modal {
      buf.write_string(",\"placement\":")
      write_json_string(buf, p.placement.to_wire())
    }
    buf.write_char('}')
  }
  if self.nav_stack is Some(ns) && !ns.entries.is_empty() {
    buf.write_string(",\"nav_stack\":")
    write_ui_nav_stack(buf, ns)
  }
  if self.popover is Some(pop) {
    buf.write_string(",\"popover\":")
    write_ui_popover(buf, pop)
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
  if self.refresh is Some(r) {
    buf.write_string(",\"refresh\":{\"action\":")
    write_ui_action(buf, r.action)
    buf.write_string(",\"refreshing\":")
    write_bool(buf, r.refreshing)
    buf.write_char('}')
  }
  if self.toast is Some(t) {
    buf.write_string(",\"toast\":")
    write_ui_toast(buf, t)
  }
  if self.search is Some(s) {
    buf.write_string(",\"search\":")
    write_ui_search(buf, s)
  }
  if self.focus is Some(f) {
    buf.write_string(",\"focus\":")
    write_ui_focus(buf, f)
  }
  if self.scroll_to is Some(st) {
    buf.write_string(",\"scroll_to\":")
    write_ui_scroll_target(buf, st)
  }
  if !self.shortcuts.is_empty() {
    buf.write_string(",\"shortcuts\":")
    write_ui_shortcuts(buf, self.shortcuts)
  }
  buf.write_char('}')
  buf.to_string()
}
