///|
/// Zero-JSON `DGW2` binary encoder for Semantic UI screens and `$values`+`$lists` patches.
/// Enum ordinals strictly match `ui/protocol/semantic_ui_v1.schema.json`.
fn tone_ord(tone : UiTone) -> Byte {
  match tone {
    Default => b'\x00'
    Secondary => b'\x01'
    Accent => b'\x02'
    Destructive => b'\x03'
    Positive => b'\x04'
    Warning => b'\x05'
  }
}

///|
fn title_mode_ord(mode : UiTitleMode) -> Byte {
  match mode {
    Large => b'\x00'
    Inline => b'\x01'
  }
}

///|
fn button_role_ord(role : UiButtonRole) -> Byte {
  match role {
    Primary => b'\x00'
    Secondary => b'\x01'
    Destructive => b'\x02'
    Plain => b'\x03'
  }
}

///|
fn date_mode_ord(mode : UiDateMode) -> Byte {
  match mode {
    Date => b'\x00'
    Time => b'\x01'
    DateTime => b'\x02'
  }
}

///|
fn keyboard_ord(kb : UiKeyboard) -> Byte {
  match kb {
    Default => b'\x00'
    Email => b'\x01'
    Number => b'\x02'
    Decimal => b'\x03'
    Phone => b'\x04'
    Url => b'\x05'
  }
}

///|
fn submit_label_ord(sl : UiSubmitLabel) -> Byte {
  match sl {
    Default => b'\x00'
    Done => b'\x01'
    Next => b'\x02'
    Go => b'\x03'
    Search => b'\x04'
    Send => b'\x05'
  }
}

///|
fn picker_style_ord(style : UiPickerStyle) -> Byte {
  match style {
    Segmented => b'\x00'
    Menu => b'\x01'
  }
}

///|
fn column_align_ord(align : UiColumnAlign) -> Byte {
  match align {
    Start => b'\x00'
    Center => b'\x01'
    End => b'\x02'
  }
}

///|
fn sort_direction_ord(dir : UiSortDirection) -> Byte {
  match dir {
    Ascending => b'\x00'
    Descending => b'\x01'
  }
}

///|
fn curve_ord(curve : UiCurve) -> Byte {
  match curve {
    Linear => b'\x00'
    EaseOut => b'\x01'
    EaseInOut => b'\x02'
  }
}

///|
fn sheet_placement_ord(p : UiSheetPlacement) -> Byte {
  match p {
    Modal => b'\x00'
    Bottom => b'\x01'
    Fullscreen => b'\x02'
  }
}

///|
fn write_dgw2_accessory(
  w : @core.Dgw2Writer,
  st : @core.Dgw2StringTable,
  acc : UiAccessory,
) -> Unit {
  match acc {
    Empty => w.write_u8(b'\x00')
    Chevron => w.write_u8(b'\x01')
    Checkmark => w.write_u8(b'\x02')
    Badge(text) => {
      w.write_u8(b'\x03')
      write_dgw2_text(w, st, text)
    }
  }
}

///|
fn write_dgw2_palette(w : @core.Dgw2Writer, p : UiPalette) -> Unit {
  w.write_i32_le(p.page)
  w.write_i32_le(p.surface)
  w.write_i32_le(p.ink)
  w.write_i32_le(p.muted)
  w.write_i32_le(p.accent)
}

///|
fn write_dgw2_style(w : @core.Dgw2Writer, s : UiStyle) -> Unit {
  write_dgw2_palette(w, s.light)
  write_dgw2_palette(w, s.dark)
  w.write_i32_le(s.inset)
  w.write_i32_le(s.gap)
  w.write_i32_le(s.radius)
  w.write_i32_le(s.min_column)
  w.write_i32_le(s.max_width)
  w.write_i32_le(s.motion_ms)
  w.write_u8(if s.serif { b'\x01' } else { b'\x00' })
}

///|
fn write_dgw2_group(w : @core.Dgw2Writer, g : GroupSpec) -> Unit {
  w.write_i32_le(g.count)
  w.write_i32_le(g.columns)
  w.write_i32_le(g.min_column)
  w.write_i32_le(g.motion.ms)
  w.write_u8(curve_ord(g.motion.curve))
  w.write_u8(if g.motion.fade { b'\x01' } else { b'\x00' })
  w.write_i32_le(g.motion.rise)
  w.write_i32_le(g.motion.scale)
}

///|
fn write_dgw2_navigation(
  w : @core.Dgw2Writer,
  st : @core.Dgw2StringTable,
  nav : NavigationSpec,
) -> Unit {
  let nflags = (if nav.style is Some(_) { 1 } else { 0 }) |
    (if nav.destinations is Some(_) { 2 } else { 0 })
  w.write_u8(nflags.to_byte())
  w.write_str_ref(st, nav.section)
  w.write_str_ref(st, nav.selected)
  w.write_i32_le(nav.rail_width)
  if nav.style is Some(s) {
    w.write_str_ref(st, s)
  }
  if nav.destinations is Some(ds) {
    w.write_uvarint(ds.length())
    for d in ds {
      w.write_str_ref(st, d)
    }
  }
}

///|
fn write_dgw2_floating_bars(
  w : @core.Dgw2Writer,
  st : @core.Dgw2StringTable,
  bars : FloatingBars,
) -> Unit {
  let bflags = (if bars.navigation is Some(_) { 1 } else { 0 }) |
    (if bars.toolbar is Some(_) { 2 } else { 0 })
  w.write_u8(bflags.to_byte())
  if bars.navigation is Some(n) {
    w.write_str_ref(st, n)
  }
  if bars.toolbar is Some(t) {
    w.write_str_ref(st, t)
  }
}

///|
fn write_dgw2_presentation(
  w : @core.Dgw2Writer,
  st : @core.Dgw2StringTable,
  p : SheetPresentation,
) -> Unit {
  let pflags = (if p.split { 1 } else { 0 }) |
    (if p.placement != Modal { 2 } else { 0 })
  w.write_u8(pflags.to_byte())
  w.write_str_ref(st, p.id)
  w.write_bval(st, p.on_dismiss)
  if p.placement != Modal {
    w.write_u8(sheet_placement_ord(p.placement))
  }
}

///|
fn write_dgw2_text(
  w : @core.Dgw2Writer,
  st : @core.Dgw2StringTable,
  text : UiText,
) -> Unit {
  match text {
    Literal(s) => {
      w.write_u8(b'\x00')
      w.write_str_ref(st, s)
    }
    Key(key, args) => {
      w.write_u8(b'\x01')
      w.write_str_ref(st, key)
      w.write_uvarint(args.length())
      for k, v in args {
        w.write_str_ref(st, k)
        w.write_str_ref(st, v)
      }
    }
    Rich(rich) => {
      w.write_u8(b'\x02')
      let flags = (if rich.line_limit is Some(_) { 1 } else { 0 }) |
        (if rich.selectable { 2 } else { 0 })
      w.write_u8(flags.to_byte())
      if rich.line_limit is Some(lim) {
        w.write_i32_le(lim)
      }
      w.write_uvarint(rich.spans.length())
      for sp in rich.spans {
        let sflags = (if sp.bold { 1 } else { 0 }) |
          (if sp.italic { 2 } else { 0 }) |
          (if sp.code { 4 } else { 0 }) |
          (if sp.strikethrough { 8 } else { 0 }) |
          (if sp.underline { 16 } else { 0 }) |
          (if sp.tone is Some(_) { 32 } else { 0 }) |
          (if sp.link is Some(_) { 64 } else { 0 })
        w.write_u8(sflags.to_byte())
        w.write_str_ref(st, sp.text)
        if sp.tone is Some(t) {
          w.write_u8(tone_ord(t))
        }
        if sp.link is Some(url) {
          w.write_str_ref(st, url)
        }
      }
    }
  }
}

///|
fn write_dgw2_icon(
  w : @core.Dgw2Writer,
  st : @core.Dgw2StringTable,
  icon : UiIcon?,
) -> Unit {
  match icon {
    None => w.write_u8(b'\x00')
    Some(Svg(d)) => {
      w.write_u8(b'\x02')
      w.write_str_ref(st, d)
    }
    Some(Asset(src)) => {
      w.write_u8(b'\x03')
      w.write_str_ref(st, src)
    }
    Some(builtin) => {
      let ord : Byte = match builtin {
        Sparkles => b'\x00'
        Person => b'\x01'
        Globe => b'\x02'
        Buildings => b'\x03'
        Chat => b'\x04'
        Wrench => b'\x05'
        SignOut => b'\x06'
        Search => b'\x07'
        Check => b'\x08'
        Refresh => b'\x09'
        Info => b'\x0A'
        Warning => b'\x0B'
        Shield => b'\x0C'
        Clock => b'\x0D'
        Home => b'\x0E'
        Bookmark => b'\x0F'
        Settings => b'\x10'
        Heart => b'\x11'
        Plus => b'\x12'
        Trash => b'\x13'
        Calendar => b'\x14'
        Mail => b'\x15'
        _ => b'\x00'
      }
      w.write_u8(b'\x01')
      w.write_u8(ord)
    }
  }
}

///|
fn write_dgw2_confirm(
  w : @core.Dgw2Writer,
  st : @core.Dgw2StringTable,
  c : UiConfirm,
) -> Unit {
  let flags = (if c.body is Some(_) { 1 } else { 0 }) |
    (if c.cancel_label is Some(_) { 2 } else { 0 }) |
    (if c.destructive { 4 } else { 0 })
  w.write_u8(flags.to_byte())
  write_dgw2_text(w, st, c.title)
  write_dgw2_text(w, st, c.confirm_label)
  if c.body is Some(b) {
    write_dgw2_text(w, st, b)
  }
  if c.cancel_label is Some(cl) {
    write_dgw2_text(w, st, cl)
  }
}

///|
fn write_dgw2_action(
  w : @core.Dgw2Writer,
  st : @core.Dgw2StringTable,
  a : UiAction,
) -> Unit {
  let flags = (if a.event_json is Some(_) { 1 } else { 0 }) |
    (if a.open_sheet is Some(_) { 2 } else { 0 }) |
    (if a.dismiss_sheet { 4 } else { 0 }) |
    (if a.confirm is Some(_) { 8 } else { 0 })
  w.write_u8(flags.to_byte())
  if a.event_json is Some(ev) {
    w.write_bval(st, ev)
  }
  if a.open_sheet is Some(sid) {
    w.write_str_ref(st, sid)
  }
  if a.confirm is Some(c) {
    write_dgw2_confirm(w, st, c)
  }
}

///|
fn write_dgw2_button(
  w : @core.Dgw2Writer,
  st : @core.Dgw2StringTable,
  b : UiButton,
  appearance : UiButtonStyle?,
) -> Unit {
  let flags = (if b.icon is Some(_) { 1 } else { 0 }) |
    (if b.disabled { 2 } else { 0 }) |
    (if appearance is Some(_) { 4 } else { 0 }) |
    (if b.content is Some(_) { 8 } else { 0 })
  w.write_u8(flags.to_byte())
  w.write_str_ref(st, b.id)
  write_dgw2_text(w, st, b.label)
  w.write_u8(button_role_ord(b.role))
  write_dgw2_action(w, st, b.action)
  if b.icon is Some(ic) {
    write_dgw2_icon(w, st, Some(ic))
  }
  if appearance is Some(style) {
    w.write_bval(st, Json(style.looks.variants))
  }
  if b.content is Some(slot) {
    w.write_bval(st, slot.to_json_value())
  }
}

///|
fn write_dgw2_toast(
  w : @core.Dgw2Writer,
  st : @core.Dgw2StringTable,
  t : UiToast,
) -> Unit {
  let flags = (if t.action is Some(_) { 1 } else { 0 }) |
    (if t.on_dismiss is Some(_) { 2 } else { 0 })
  w.write_u8(flags.to_byte())
  w.write_str_ref(st, t.id)
  write_dgw2_text(w, st, t.message)
  w.write_u8(tone_ord(t.tone))
  w.write_i32_le(t.duration_ms)
  if t.action is Some(btn) {
    write_dgw2_button(w, st, btn, None)
  }
  if t.on_dismiss is Some(act) {
    write_dgw2_action(w, st, act)
  }
}

///|
fn write_dgw2_focus(
  w : @core.Dgw2Writer,
  st : @core.Dgw2StringTable,
  f : UiFocus,
) -> Unit {
  w.write_str_ref(st, f.id)
  w.write_i32_le(f.seq)
}

///|
fn scroll_anchor_ord(a : UiScrollAnchor) -> Byte {
  match a {
    Start => b'\x00'
    Center => b'\x01'
    End => b'\x02'
  }
}

///|
fn write_dgw2_scroll_target(
  w : @core.Dgw2Writer,
  st : @core.Dgw2StringTable,
  target : UiScrollTarget,
) -> Unit {
  w.write_str_ref(st, target.id)
  w.write_u8(scroll_anchor_ord(target.anchor))
  w.write_u8(if target.animated { b'\x01' } else { b'\x00' })
  w.write_i32_le(target.seq)
}

///|
fn write_dgw2_banner(
  w : @core.Dgw2Writer,
  st : @core.Dgw2StringTable,
  b : UiBanner,
) -> Unit {
  let flags = (if b.icon is Some(_) { 1 } else { 0 }) |
    (if b.retry_action is Some(_) { 2 } else { 0 }) |
    (if b.retry_label is Some(_) { 4 } else { 0 })
  w.write_u8(flags.to_byte())
  w.write_str_ref(st, b.id)
  write_dgw2_text(w, st, b.text)
  w.write_u8(tone_ord(b.tone))
  if b.icon is Some(ic) {
    write_dgw2_icon(w, st, Some(ic))
  }
  if b.retry_action is Some(act) {
    write_dgw2_action(w, st, act)
  }
  if b.retry_label is Some(rl) {
    write_dgw2_text(w, st, rl)
  }
}

///|
fn write_dgw2_choice(
  w : @core.Dgw2Writer,
  st : @core.Dgw2StringTable,
  c : UiChoice,
) -> Unit {
  let flags = (if c.detail is Some(_) { 1 } else { 0 }) |
    (if c.icon is Some(_) { 2 } else { 0 })
  w.write_u8(flags.to_byte())
  w.write_str_ref(st, c.value)
  write_dgw2_text(w, st, c.label)
  if c.detail is Some(d) {
    write_dgw2_text(w, st, d)
  }
  if c.icon is Some(ic) {
    write_dgw2_icon(w, st, Some(ic))
  }
}

///|
fn write_dgw2_item(
  w : @core.Dgw2Writer,
  st : @core.Dgw2StringTable,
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
      w.write_u8(b'\x00')
      let has_acc = accessory != Empty
      let flags = (if subtitle is Some(_) { 1 } else { 0 }) |
        (if value is Some(_) { 2 } else { 0 }) |
        (if icon is Some(_) { 4 } else { 0 }) |
        (if disabled { 8 } else { 0 }) |
        (if action is Some(_) { 16 } else { 0 }) |
        (if !actions.is_empty() { 32 } else { 0 }) |
        (if has_acc { 64 } else { 0 }) |
        (if content is Some(_) { 128 } else { 0 })
      w.write_u8(flags.to_byte())
      w.write_str_ref(st, id)
      write_dgw2_text(w, st, title)
      w.write_u8(tone_ord(tone))
      if subtitle is Some(s) {
        write_dgw2_text(w, st, s)
      }
      if value is Some(v) {
        write_dgw2_text(w, st, v)
      }
      if icon is Some(ic) {
        write_dgw2_icon(w, st, Some(ic))
      }
      if action is Some(a) {
        write_dgw2_action(w, st, a)
      }
      if !actions.is_empty() {
        w.write_uvarint(actions.length())
        for b in actions {
          write_dgw2_button(w, st, b, None)
        }
      }
      if has_acc {
        write_dgw2_accessory(w, st, accessory)
      }
      if content is Some(slot) {
        w.write_bval(st, slot.to_json_value())
      }
    }
    Slider(id~, title~, value~, min~, max~, step~, label~, disabled~) => {
      w.write_u8(b'\x01')
      let flags = (if label is Some(_) { 1 } else { 0 }) |
        (if disabled { 2 } else { 0 })
      w.write_u8(flags.to_byte())
      w.write_str_ref(st, id)
      write_dgw2_text(w, st, title)
      w.write_f64_le(value)
      w.write_f64_le(min)
      w.write_f64_le(max)
      w.write_f64_le(step)
      if label is Some(l) {
        write_dgw2_text(w, st, l)
      }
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
      w.write_u8(b'\x02')
      let flags = (if placeholder is Some(_) { 1 } else { 0 }) |
        (if disabled { 2 } else { 0 }) |
        (if secure { 4 } else { 0 }) |
        (if on_submit is Some(_) { 8 } else { 0 }) |
        (if error is Some(_) { 16 } else { 0 }) |
        (if keyboard != Default { 32 } else { 0 }) |
        (if submit_label != Default { 64 } else { 0 })
      w.write_u16_le(flags)
      w.write_str_ref(st, id)
      write_dgw2_text(w, st, title)
      w.write_str_ref(st, value)
      if placeholder is Some(p) {
        write_dgw2_text(w, st, p)
      }
      if keyboard != Default {
        w.write_u8(keyboard_ord(keyboard))
      }
      if submit_label != Default {
        w.write_u8(submit_label_ord(submit_label))
      }
      if on_submit is Some(a) {
        write_dgw2_action(w, st, a)
      }
      if error is Some(e) {
        write_dgw2_text(w, st, e)
      }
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
      w.write_u8(b'\x03')
      let flags = (if placeholder is Some(_) { 1 } else { 0 }) |
        (if disabled { 2 } else { 0 }) |
        (if error is Some(_) { 4 } else { 0 })
      w.write_u8(flags.to_byte())
      w.write_str_ref(st, id)
      write_dgw2_text(w, st, title)
      w.write_str_ref(st, value)
      w.write_i32_le(min_lines)
      w.write_i32_le(max_lines)
      if placeholder is Some(p) {
        write_dgw2_text(w, st, p)
      }
      if error is Some(e) {
        write_dgw2_text(w, st, e)
      }
    }
    Toggle(id~, title~, subtitle~, checked~, action~) => {
      w.write_u8(b'\x04')
      let flags = (if checked { 1 } else { 0 }) |
        (if subtitle is Some(_) { 2 } else { 0 })
      w.write_u8(flags.to_byte())
      w.write_str_ref(st, id)
      write_dgw2_text(w, st, title)
      if subtitle is Some(s) {
        write_dgw2_text(w, st, s)
      }
      write_dgw2_action(w, st, action)
    }
    DatePicker(id~, title~, value~, mode~, min~, max~, disabled~) => {
      w.write_u8(b'\x05')
      let flags = (if min is Some(_) { 1 } else { 0 }) |
        (if max is Some(_) { 2 } else { 0 }) |
        (if disabled { 4 } else { 0 })
      w.write_u8(flags.to_byte())
      w.write_str_ref(st, id)
      write_dgw2_text(w, st, title)
      w.write_str_ref(st, value)
      w.write_u8(date_mode_ord(mode))
      if min is Some(lo) {
        w.write_str_ref(st, lo)
      }
      if max is Some(hi) {
        w.write_str_ref(st, hi)
      }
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
      w.write_u8(b'\x06')
      let flags = (if selected is Some(_) { 1 } else { 0 }) |
        (if placeholder is Some(_) { 2 } else { 0 }) |
        (if clearable { 4 } else { 0 }) |
        (if disabled { 8 } else { 0 })
      w.write_u8(flags.to_byte())
      w.write_str_ref(st, id)
      write_dgw2_text(w, st, title)
      if selected is Some(s) {
        w.write_str_ref(st, s)
      }
      if placeholder is Some(p) {
        write_dgw2_text(w, st, p)
      }
      w.write_uvarint(options.length())
      for c in options {
        write_dgw2_choice(w, st, c)
      }
    }
    Progress(p) => {
      w.write_u8(b'\x07')
      w.write_u8(if p.completed is Some(_) { b'\x01' } else { b'\x00' })
      w.write_str_ref(st, p.id)
      write_dgw2_text(w, st, p.title)
      write_dgw2_text(w, st, p.label)
      if p.completed is Some(c) {
        w.write_i32_le(c)
      }
      w.write_i32_le(p.total)
    }
    Button(b) => {
      w.write_u8(b'\x08')
      write_dgw2_button(w, st, b, styles.get(b.id))
    }
    Banner(b) => {
      w.write_u8(b'\x09')
      write_dgw2_banner(w, st, b)
    }
    Divider => w.write_u8(b'\x0A')
    Picker(id~, title~, style~, selected~, options~) => {
      w.write_u8(b'\x0C')
      w.write_str_ref(st, id)
      write_dgw2_text(w, st, title)
      w.write_u8(picker_style_ord(style))
      w.write_str_ref(st, selected)
      w.write_uvarint(options.length())
      for opt in options {
        w.write_str_ref(st, opt.value)
        write_dgw2_text(w, st, opt.label)
        write_dgw2_action(w, st, opt.action)
      }
    }
    Menu(id~, title~, icon~, disabled~, actions~, content~) => {
      w.write_u8(b'\x0D')
      let flags = (if icon is Some(_) { 1 } else { 0 }) |
        (if disabled { 2 } else { 0 }) |
        (if content is Some(_) { 4 } else { 0 })
      w.write_u8(flags.to_byte())
      w.write_str_ref(st, id)
      write_dgw2_text(w, st, title)
      if icon is Some(ic) {
        write_dgw2_icon(w, st, Some(ic))
      }
      w.write_uvarint(actions.length())
      for b in actions {
        write_dgw2_button(w, st, b, None)
      }
      if content is Some(slot) {
        w.write_bval(st, slot.to_json_value())
      }
    }
    Table(id~, title~, columns~, rows~, sort~, striped~) => {
      w.write_u8(b'\x0E')
      let flags = (if sort is Some(_) { 1 } else { 0 }) |
        (if striped { 2 } else { 0 })
      w.write_u8(flags.to_byte())
      w.write_str_ref(st, id)
      write_dgw2_text(w, st, title)
      w.write_uvarint(columns.length())
      for c in columns {
        let cflags = (if c.sortable { 1 } else { 0 }) |
          (if c.width is Some(_) { 2 } else { 0 }) |
          (if c.align != Start { 4 } else { 0 })
        w.write_u8(cflags.to_byte())
        w.write_str_ref(st, c.id)
        write_dgw2_text(w, st, c.title)
        if c.align != Start {
          w.write_u8(column_align_ord(c.align))
        }
        if c.width is Some(width) {
          w.write_i32_le(width)
        }
      }
      w.write_uvarint(rows.length())
      for r in rows {
        let rflags = (if r.action is Some(_) { 1 } else { 0 }) |
          (if !r.cell_contents.is_empty() { 2 } else { 0 })
        w.write_u8(rflags.to_byte())
        w.write_str_ref(st, r.id)
        w.write_uvarint(r.cells.length())
        for cell in r.cells {
          write_dgw2_text(w, st, cell)
        }
        if r.action is Some(a) {
          write_dgw2_action(w, st, a)
        }
        if !r.cell_contents.is_empty() {
          w.write_uvarint(r.cell_contents.length())
          for col_index, slot in r.cell_contents {
            w.write_uvarint(col_index)
            w.write_bval(st, slot.to_json_value())
          }
        }
      }
      if sort is Some(s) {
        w.write_str_ref(st, s.column)
        w.write_u8(sort_direction_ord(s.direction))
      }
    }
    other => {
      w.write_u8(b'\x0B')
      w.write_bval(st, item_to_json_with_styles(other, styles))
    }
  }
}

///|
fn write_dgw2_section(
  w : @core.Dgw2Writer,
  st : @core.Dgw2StringTable,
  sec : UiSection,
) -> Unit {
  w.write_str_ref(st, sec.id)
  let flags = (if sec.header is Some(_) { 1 } else { 0 }) |
    (if sec.footer is Some(_) { 2 } else { 0 }) |
    (if sec.sticky_header { 4 } else { 0 }) |
    (if sec.reorderable { 8 } else { 0 }) |
    (if sec.composition is Some(_) { 16 } else { 0 }) |
    (if sec.grid is Some(_) { 32 } else { 0 })
  w.write_u8(flags.to_byte())
  if sec.header is Some(h) {
    write_dgw2_text(w, st, h)
  }
  if sec.footer is Some(f) {
    write_dgw2_text(w, st, f)
  }
  if sec.composition is Some(comp) {
    w.write_bval(st, Json(comp))
  }
  if sec.grid is Some(g) {
    let gflags = (if g.columns is Some(_) { 1 } else { 0 }) |
      (if g.min_width is Some(_) { 2 } else { 0 })
    w.write_u8(gflags.to_byte())
    if g.columns is Some(c) {
      w.write_i32_le(c)
    }
    if g.min_width is Some(mw) {
      w.write_i32_le(mw)
    }
    w.write_i32_le(g.spacing)
  }
  w.write_uvarint(sec.items.length())
  for item in sec.items {
    write_dgw2_item(w, st, item, sec.button_styles)
  }
}

///|
/// Encode a complete `UiLayout` into a zero-JSON `DGW2` screen payload.
pub fn UiLayout::encode_dgw2_screen(
  self : UiLayout,
  st : @core.Dgw2StringTable,
) -> Bytes {
  let w = @core.Dgw2Writer::new(capacity=256)
  w.write_str_ref(st, self.screen.id)
  write_dgw2_text(w, st, self.screen.title)
  w.write_u8(title_mode_ord(self.screen.title_mode))
  let extras : Map[String, Json] = Map([])
  if self.route is Some(route) && route.valid() {
    extras["route"] = Json(route)
    if self.allows_exit {
      extras["allows_exit"] = true
    }
  }
  if self.motion_theme is Some(theme) && theme.valid() {
    extras["motion_theme"] = Json(theme)
  }
  if !self.sheet_rows.is_empty() {
    extras["sheet_rows"] = Json(self.sheet_rows)
  }
  if !self.shortcuts.is_empty() {
    extras["shortcuts"] = Json::array(
      self.shortcuts.map(sc => sc.to_json_value()),
    )
  }
  if self.nav_stack is Some(ns) && !ns.entries.is_empty() {
    extras["nav_stack"] = ns.to_json_value()
  }
  if self.popover is Some(pop) {
    extras["popover"] = pop.to_json_value()
  }
  let has_extras = !extras.is_empty()
  let has_style = self.style.valid()
  let has_layout = !self.groups.is_empty()
  let flags = (if self.selected_row is Some(_) { 1 } else { 0 }) |
    (if self.row_source is Some(_) { 2 } else { 0 }) |
    (if self.toast is Some(_) { 4 } else { 0 }) |
    (if self.focus is Some(_) { 8 } else { 0 }) |
    (if self.search is Some(_) { 16 } else { 0 }) |
    (if self.refresh is Some(_) { 32 } else { 0 }) |
    (if self.labels is Some(_) { 64 } else { 0 }) |
    (if has_extras { 128 } else { 0 }) |
    (if self.scroll_to is Some(_) { 256 } else { 0 }) |
    (if has_style { 512 } else { 0 }) |
    (if has_layout { 1024 } else { 0 }) |
    (if self.navigation is Some(_) { 2048 } else { 0 }) |
    (if self.floating_bars is Some(_) { 4096 } else { 0 }) |
    (if self.presentation is Some(_) { 8192 } else { 0 })
  w.write_u16_le(flags)
  w.write_uvarint(self.screen.sections.length())
  for sec in self.screen.sections {
    write_dgw2_section(w, st, sec)
  }
  w.write_uvarint(self.screen.sheets.length())
  for sheet in self.screen.sheets {
    w.write_str_ref(st, sheet.id)
    write_dgw2_text(w, st, sheet.title)
    w.write_uvarint(sheet.sections.length())
    for sec in sheet.sections {
      write_dgw2_section(w, st, sec)
    }
  }
  if self.selected_row is Some(sr) {
    w.write_str_ref(st, sr)
  }
  if self.row_source is Some(rs) {
    w.write_str_ref(st, rs)
  }
  if self.toast is Some(t) {
    write_dgw2_toast(w, st, t)
  }
  if self.focus is Some(f) {
    write_dgw2_focus(w, st, f)
  }
  if self.search is Some(s) {
    let sflags = (if s.placeholder is Some(_) { 1 } else { 0 }) |
      (if s.disabled { 2 } else { 0 }) |
      (if s.on_submit is Some(_) { 4 } else { 0 })
    w.write_u8(sflags.to_byte())
    w.write_str_ref(st, s.id)
    w.write_str_ref(st, s.value)
    if s.placeholder is Some(p) {
      write_dgw2_text(w, st, p)
    }
    if s.on_submit is Some(a) {
      write_dgw2_action(w, st, a)
    }
  }
  if self.refresh is Some(r) {
    w.write_u8(if r.refreshing { b'\x01' } else { b'\x00' })
    write_dgw2_action(w, st, r.action)
  }
  if self.labels is Some(l) {
    w.write_str_ref(st, l.done)
    w.write_str_ref(st, l.cancel)
    w.write_str_ref(st, l.retry)
  }
  if has_extras {
    w.write_bval(st, Json::object(extras))
  }
  if self.scroll_to is Some(target) {
    write_dgw2_scroll_target(w, st, target)
  }
  if has_style {
    write_dgw2_style(w, self.style)
  }
  if has_layout {
    w.write_uvarint(self.groups.length())
    for g in self.groups {
      write_dgw2_group(w, g)
    }
  }
  if self.navigation is Some(nav) {
    write_dgw2_navigation(w, st, nav)
  }
  if self.floating_bars is Some(bars) {
    write_dgw2_floating_bars(w, st, bars)
  }
  if self.presentation is Some(p) {
    write_dgw2_presentation(w, st, p)
  }
  w.to_bytes()
}

///|
/// Encode the minimal `$values` + `$lists` delta between two layouts into a
/// zero-JSON `DGW2` binary patch payload. Returns `None` on structural bailout
/// or when no fields changed.
pub fn UiLayout::diff_dgw2_patch(
  prev : UiLayout,
  next : UiLayout,
  st : @core.Dgw2StringTable,
) -> Bytes? {
  let (ok, json_entries, _) = collect_values_diff(prev, next)
  if !ok || json_entries.is_empty() {
    return None
  }
  // Build O(1) lookup maps once only when `$lists` inserts or string slot patches need them.
  let mut need_list_items = false
  let mut need_string_kinds = false
  for entry in json_entries {
    if entry.0 == "$lists" {
      need_list_items = true
    } else if entry.1 is String(_) && !entry.0.has_prefix("$") && !entry.0.contains(".$") {
      need_string_kinds = true
    }
  }
  let item_by_id : Map[(String?, String, String), (UiItem, Map[String, UiButtonStyle])] = Map([])
  let row_ids : Map[String, Bool] = Map([])
  let picker_ids : Map[String, Bool] = Map([])
  if need_list_items || need_string_kinds {
    for sec in next.screen.sections {
      for it in sec.items {
        if need_list_items && item_id(it) is Some(id) {
          item_by_id[(None, sec.id, id)] = (it, sec.button_styles)
        }
        if need_string_kinds {
          match it {
            Row(id~, ..) => row_ids[id] = true
            SearchPicker(id~, ..) => picker_ids[id] = true
            _ => ()
          }
        }
      }
    }
    for sheet in next.screen.sheets {
      for sec in sheet.sections {
        for it in sec.items {
          if need_list_items && item_id(it) is Some(id) {
            item_by_id[(Some(sheet.id), sec.id, id)] = (it, sec.button_styles)
          }
          if need_string_kinds {
            match it {
              Row(id~, ..) => row_ids[id] = true
              SearchPicker(id~, ..) => picker_ids[id] = true
              _ => ()
            }
          }
        }
      }
    }
  }
  let w = @core.Dgw2Writer::new(capacity=64)
  let mut op_count = 0
  let body = @core.Dgw2Writer::new(capacity=64)
  for entry in json_entries {
    let (key, val) = entry
    if key == "$title" {
      guard decode_compact_text(val) is Ok(t) else { return None }
      body.write_u8(b'\x01')
      write_dgw2_text(body, st, t)
      op_count += 1
    } else if key == "$selected_row" {
      body.write_u8(b'\x02')
      match val {
        Null => body.write_u8(b'\x00')
        String(s) => {
          body.write_u8(b'\x01')
          body.write_str_ref(st, s)
        }
        _ => return None
      }
      op_count += 1
    } else if key == "$toast" {
      body.write_u8(b'\x03')
      match val {
        Null => body.write_u8(b'\x00')
        _ => {
          guard UiToast::from_json_value(val) is Ok(t) else { return None }
          body.write_u8(b'\x01')
          write_dgw2_toast(body, st, t)
        }
      }
      op_count += 1
    } else if key == "$focus" {
      body.write_u8(b'\x04')
      match val {
        Null => body.write_u8(b'\x00')
        _ => {
          guard UiFocus::from_json_value(val) is Ok(f) else { return None }
          body.write_u8(b'\x01')
          write_dgw2_focus(body, st, f)
        }
      }
      op_count += 1
    } else if key == "$scroll_to" {
      body.write_u8(b'\x10')
      match val {
        Null => body.write_u8(b'\x00')
        _ => {
          guard UiScrollTarget::from_json_value(val) is Ok(target) else {
            return None
          }
          body.write_u8(b'\x01')
          write_dgw2_scroll_target(body, st, target)
        }
      }
      op_count += 1
    } else if key == "$lists" {
      guard val is Array(entries) else { return None }
      for raw_entry in entries {
        guard raw_entry is Object(eobj) &&
          eobj.get("section") is Some(String(sec_id)) &&
          eobj.get("ops") is Some(Array(ops)) else {
          return None
        }
        let sheet_id : String? = match eobj.get("sheet") {
          Some(String(sid)) if !sid.is_empty() => Some(sid)
          _ => None
        }
        body.write_u8(b'\x0F')
        match sheet_id {
          Some(sid) => {
            body.write_u8(b'\x01')
            body.write_str_ref(st, sid)
          }
          None => body.write_u8(b'\x00')
        }
        body.write_str_ref(st, sec_id)
        body.write_uvarint(ops.length())
        for raw_op in ops {
          guard raw_op is Object(op_obj) else { return None }
          match op_obj.get("op") {
            Some(String("remove")) => {
              guard op_obj.get("id") is Some(String(id)) else { return None }
              body.write_u8(b'\x00')
              body.write_str_ref(st, id)
            }
            Some(String("move")) => {
              guard op_obj.get("id") is Some(String(id)) &&
                op_obj.get("index") is Some(Number(n, ..)) else {
                return None
              }
              body.write_u8(b'\x01')
              body.write_str_ref(st, id)
              body.write_uvarint(n.to_int())
            }
            Some(String("insert")) => {
              guard op_obj.get("index") is Some(Number(n, ..)) &&
                op_obj.get("item") is Some(raw_item) &&
                UiItem::from_json_value(raw_item) is Ok(decoded_item) &&
                item_id(decoded_item) is Some(new_id) else {
                return None
              }
              body.write_u8(b'\x02')
              body.write_uvarint(n.to_int())
              match item_by_id.get((sheet_id, sec_id, new_id)) {
                Some((it, styles)) => write_dgw2_item(body, st, it, styles)
                None => write_dgw2_item(body, st, decoded_item, Map([]))
              }
            }
            _ => return None
          }
        }
        op_count += 1
      }
    } else if key.has_suffix(".$subtitle") {
      let id = key[:key.length() - ".$subtitle".length()].to_owned()
      guard decode_compact_opt_text(val) is Ok(opt) else { return None }
      body.write_u8(b'\x06')
      body.write_str_ref(st, id)
      match opt {
        None => body.write_u8(b'\x00')
        Some(t) => {
          body.write_u8(b'\x01')
          write_dgw2_text(body, st, t)
        }
      }
      op_count += 1
    } else if key.has_suffix(".$value") {
      let id = key[:key.length() - ".$value".length()].to_owned()
      guard decode_compact_opt_text(val) is Ok(opt) else { return None }
      body.write_u8(b'\x07')
      body.write_str_ref(st, id)
      match opt {
        None => body.write_u8(b'\x00')
        Some(t) => {
          body.write_u8(b'\x01')
          write_dgw2_text(body, st, t)
        }
      }
      op_count += 1
    } else if key.has_suffix(".$label") {
      let id = key[:key.length() - ".$label".length()].to_owned()
      guard decode_compact_opt_text(val) is Ok(opt) else { return None }
      body.write_u8(b'\x09')
      body.write_str_ref(st, id)
      match opt {
        None => body.write_u8(b'\x00')
        Some(t) => {
          body.write_u8(b'\x01')
          write_dgw2_text(body, st, t)
        }
      }
      op_count += 1
    } else if key.has_suffix(".$error") {
      let id = key[:key.length() - ".$error".length()].to_owned()
      guard decode_compact_opt_text(val) is Ok(opt) else { return None }
      body.write_u8(b'\x0B')
      body.write_str_ref(st, id)
      match opt {
        None => body.write_u8(b'\x00')
        Some(t) => {
          body.write_u8(b'\x01')
          write_dgw2_text(body, st, t)
        }
      }
      op_count += 1
    } else {
      match val {
        Number(n, ..) => {
          body.write_u8(b'\x08')
          body.write_str_ref(st, key)
          body.write_f64_le(n)
          op_count += 1
        }
        True => {
          body.write_u8(b'\x0D')
          body.write_str_ref(st, key)
          body.write_u8(b'\x01')
          op_count += 1
        }
        False => {
          body.write_u8(b'\x0D')
          body.write_str_ref(st, key)
          body.write_u8(b'\x00')
          op_count += 1
        }
        Null => {
          body.write_u8(b'\x0C')
          body.write_str_ref(st, key)
          body.write_u8(b'\x00')
          op_count += 1
        }
        String(s) => {
          // Determine whether this key targets a row title or a string/choice field in O(1).
          let is_row = row_ids.contains(key)
          let is_picker = picker_ids.contains(key)
          if is_row {
            body.write_u8(b'\x05')
            body.write_str_ref(st, key)
            write_dgw2_text(body, st, Literal(s))
          } else if is_picker {
            body.write_u8(b'\x0C')
            body.write_str_ref(st, key)
            body.write_u8(b'\x01')
            body.write_str_ref(st, s)
          } else {
            body.write_u8(b'\x0A')
            body.write_str_ref(st, key)
            body.write_str_ref(st, s)
          }
          op_count += 1
        }
        Object(obj) => {
          if obj.get("completed") is Some(_) && obj.get("label") is Some(lbl_raw) {
            guard decode_compact_text(lbl_raw) is Ok(lbl) else { return None }
            body.write_u8(b'\x0E')
            body.write_str_ref(st, key)
            match obj.get("completed") {
              Some(Number(n, ..)) => {
                body.write_u8(b'\x01')
                body.write_i32_le(n.to_int())
              }
              _ => body.write_u8(b'\x00')
            }
            write_dgw2_text(body, st, lbl)
            op_count += 1
          } else {
            guard decode_compact_text(val) is Ok(t) else { return None }
            body.write_u8(b'\x05')
            body.write_str_ref(st, key)
            write_dgw2_text(body, st, t)
            op_count += 1
          }
        }
        Array(_) => return None
      }
    }
  }
  if op_count == 0 {
    return None
  }
  w.write_uvarint(op_count)
  w.write_bytes(body.to_bytes())
  Some(w.to_bytes())
}
