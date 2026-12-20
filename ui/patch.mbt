///|
fn compact_text_json(text : UiText) -> Json {
  match text {
    Literal(s) => Json::string(s)
    Key(_, _) => text.to_json_value()
  }
}

///|
fn compact_opt_text_json(text : UiText?) -> Json {
  match text {
    Some(t) => compact_text_json(t)
    None => Json::null()
  }
}

///|
fn write_compact_text(buf : StringBuilder, text : UiText) -> Unit {
  match text {
    Literal(s) => write_json_string(buf, s)
    Key(_, _) => write_ui_text(buf, text)
  }
}

///|
fn write_compact_opt_text(buf : StringBuilder, text : UiText?) -> Unit {
  match text {
    Some(t) => write_compact_text(buf, t)
    None => buf.write_string("null")
  }
}

///|
fn decode_compact_text(raw : Json) -> Result[UiText, String] {
  match raw {
    String(s) => Ok(Literal(s))
    _ => UiText::from_json_value(raw)
  }
}

///|
fn decode_compact_opt_text(raw : Json) -> Result[UiText?, String] {
  match raw {
    Null => Ok(None)
    _ => decode_compact_text(raw).map(t => Some(t))
  }
}

///|
fn valid_slot_id(id : String) -> Bool {
  !id.is_empty() && !id.has_prefix("$") && !id.contains(".$")
}

///|
fn encode_values_patch(pairs : Array[(String, String)]) -> String {
  let buf = StringBuilder(capacity=96)
  buf.write_string("{\"$values\":{")
  for i, pair in pairs {
    if i > 0 {
      buf.write_char(',')
    }
    write_json_string(buf, pair.0)
    buf.write_char(':')
    buf.write_string(pair.1)
  }
  buf.write_string("}}")
  buf.to_string()
}

///|
fn collect_values_diff(
  prev : UiLayout,
  next : UiLayout,
) -> (Bool, Array[(String, Json)], Array[(String, String)]) {
  if prev.screen.id != next.screen.id ||
    prev.screen.title_mode != next.screen.title_mode ||
    prev.style != next.style ||
    prev.labels != next.labels ||
    prev.navigation != next.navigation ||
    prev.floating_bars != next.floating_bars ||
    prev.route != next.route ||
    prev.allows_exit != next.allows_exit ||
    prev.motion_theme != next.motion_theme ||
    prev.presentation != next.presentation ||
    prev.row_source != next.row_source ||
    prev.selected_row != next.selected_row ||
    prev.sheet_rows != next.sheet_rows ||
    prev.refresh != next.refresh ||
    prev.toast != next.toast ||
    prev.search != next.search ||
    prev.focus != next.focus ||
    prev.shortcuts != next.shortcuts ||
    prev.groups != next.groups ||
    prev.screen.sections.length() != next.screen.sections.length() ||
    prev.screen.sheets.length() != next.screen.sheets.length() {
    return (false, [], [])
  }
  let seen : Map[String, Bool] = Map([])
  let json_entries : Array[(String, Json)] = []
  let wire_entries : Array[(String, String)] = []
  fn push_entry(key : String, json_val : Json, wire_val : String) -> Unit {
    json_entries.push((key, json_val))
    wire_entries.push((key, wire_val))
  }
  fn reserve_id(id : String) -> Bool {
    if !valid_slot_id(id) || seen.contains(id) {
      return false
    }
    seen[id] = true
    true
  }
  if next.search is Some(s) && !reserve_id(s.id) {
    return (false, [], [])
  }
  for sc in next.shortcuts {
    if !reserve_id(sc.id) {
      return (false, [], [])
    }
  }
  if prev.screen.title != next.screen.title {
    let buf = StringBuilder(capacity=48)
    write_compact_text(buf, next.screen.title)
    push_entry("$title", compact_text_json(next.screen.title), buf.to_string())
  }
  fn diff_items(
    prev_items : Array[UiItem],
    next_items : Array[UiItem],
  ) -> Bool {
    if prev_items.length() != next_items.length() {
      return false
    }
    for i, p_item in prev_items {
      let n_item = next_items[i]
      match (p_item, n_item) {
        (
          Row(
            id=p_id,
            title=p_title,
            subtitle=p_sub,
            value=p_val,
            icon=p_icon,
            tone=p_tone,
            accessory=p_acc,
            disabled=p_dis,
            action=p_act,
            actions=p_acts,
          ),
          Row(
            id=n_id,
            title=n_title,
            subtitle=n_sub,
            value=n_val,
            icon=n_icon,
            tone=n_tone,
            accessory=n_acc,
            disabled=n_dis,
            action=n_act,
            actions=n_acts,
          ),
        ) => {
          if p_id != n_id ||
            !reserve_id(n_id) ||
            p_icon != n_icon ||
            p_tone != n_tone ||
            p_acc != n_acc ||
            p_dis != n_dis ||
            p_act != n_act ||
            p_acts != n_acts {
            return false
          }
          if p_title != n_title {
            let buf = StringBuilder(capacity=48)
            write_compact_text(buf, n_title)
            push_entry(n_id, compact_text_json(n_title), buf.to_string())
          }
          if p_sub != n_sub {
            let buf = StringBuilder(capacity=48)
            write_compact_opt_text(buf, n_sub)
            push_entry(
              n_id + ".$subtitle",
              compact_opt_text_json(n_sub),
              buf.to_string(),
            )
          }
          if p_val != n_val {
            let buf = StringBuilder(capacity=48)
            write_compact_opt_text(buf, n_val)
            push_entry(
              n_id + ".$value",
              compact_opt_text_json(n_val),
              buf.to_string(),
            )
          }
        }
        (
          Slider(
            id=p_id,
            title=p_title,
            value=p_val,
            min=p_min,
            max=p_max,
            step=p_step,
            label=p_lbl,
            disabled=p_dis,
          ),
          Slider(
            id=n_id,
            title=n_title,
            value=n_val,
            min=n_min,
            max=n_max,
            step=n_step,
            label=n_lbl,
            disabled=n_dis,
          ),
        ) => {
          if p_id != n_id ||
            !reserve_id(n_id) ||
            p_title != n_title ||
            p_min != n_min ||
            p_max != n_max ||
            p_step != n_step ||
            p_dis != n_dis {
            return false
          }
          if p_val != n_val {
            let num = Json::number(n_val)
            push_entry(n_id, num, num.stringify())
          }
          if p_lbl != n_lbl {
            let buf = StringBuilder(capacity=48)
            write_compact_opt_text(buf, n_lbl)
            push_entry(
              n_id + ".$label",
              compact_opt_text_json(n_lbl),
              buf.to_string(),
            )
          }
        }
        (
          TextField(
            id=p_id,
            title=p_title,
            value=p_val,
            placeholder=p_ph,
            disabled=p_dis,
            secure=p_sec,
            keyboard=p_kb,
            submit_label=p_sl,
            on_submit=p_sub,
            error=p_err,
          ),
          TextField(
            id=n_id,
            title=n_title,
            value=n_val,
            placeholder=n_ph,
            disabled=n_dis,
            secure=n_sec,
            keyboard=n_kb,
            submit_label=n_sl,
            on_submit=n_sub,
            error=n_err,
          ),
        ) => {
          if p_id != n_id ||
            !reserve_id(n_id) ||
            p_title != n_title ||
            p_ph != n_ph ||
            p_dis != n_dis ||
            p_sec != n_sec ||
            p_kb != n_kb ||
            p_sl != n_sl ||
            p_sub != n_sub {
            return false
          }
          if p_val != n_val {
            let buf = StringBuilder(capacity=48)
            write_json_string(buf, n_val)
            push_entry(n_id, Json::string(n_val), buf.to_string())
          }
          if p_err != n_err {
            let buf = StringBuilder(capacity=48)
            write_compact_opt_text(buf, n_err)
            push_entry(
              n_id + ".$error",
              compact_opt_text_json(n_err),
              buf.to_string(),
            )
          }
        }
        (
          TextArea(
            id=p_id,
            title=p_title,
            value=p_val,
            placeholder=p_ph,
            disabled=p_dis,
            min_lines=p_min,
            max_lines=p_max,
            error=p_err,
          ),
          TextArea(
            id=n_id,
            title=n_title,
            value=n_val,
            placeholder=n_ph,
            disabled=n_dis,
            min_lines=n_min,
            max_lines=n_max,
            error=n_err,
          ),
        ) => {
          if p_id != n_id ||
            !reserve_id(n_id) ||
            p_title != n_title ||
            p_ph != n_ph ||
            p_dis != n_dis ||
            p_min != n_min ||
            p_max != n_max {
            return false
          }
          if p_val != n_val {
            let buf = StringBuilder(capacity=48)
            write_json_string(buf, n_val)
            push_entry(n_id, Json::string(n_val), buf.to_string())
          }
          if p_err != n_err {
            let buf = StringBuilder(capacity=48)
            write_compact_opt_text(buf, n_err)
            push_entry(
              n_id + ".$error",
              compact_opt_text_json(n_err),
              buf.to_string(),
            )
          }
        }
        (
          SearchPicker(
            id=p_id,
            title=p_title,
            selected=p_sel,
            options=p_opts,
            placeholder=p_ph,
            clearable=p_clr,
            disabled=p_dis,
          ),
          SearchPicker(
            id=n_id,
            title=n_title,
            selected=n_sel,
            options=n_opts,
            placeholder=n_ph,
            clearable=n_clr,
            disabled=n_dis,
          ),
        ) => {
          if p_id != n_id ||
            !reserve_id(n_id) ||
            p_title != n_title ||
            p_ph != n_ph ||
            p_clr != n_clr ||
            p_dis != n_dis ||
            p_opts != n_opts {
            return false
          }
          if p_sel != n_sel {
            let buf = StringBuilder(capacity=32)
            write_opt_string(buf, n_sel)
            push_entry(n_id, opt_to_json(n_sel), buf.to_string())
          }
        }
        (
          DatePicker(
            id=p_id,
            title=p_title,
            value=p_val,
            mode=p_mode,
            min=p_min,
            max=p_max,
            disabled=p_dis,
          ),
          DatePicker(
            id=n_id,
            title=n_title,
            value=n_val,
            mode=n_mode,
            min=n_min,
            max=n_max,
            disabled=n_dis,
          ),
        ) => {
          if p_id != n_id ||
            !reserve_id(n_id) ||
            p_title != n_title ||
            p_mode != n_mode ||
            p_min != n_min ||
            p_max != n_max ||
            p_dis != n_dis {
            return false
          }
          if p_val != n_val {
            let buf = StringBuilder(capacity=32)
            write_json_string(buf, n_val)
            push_entry(n_id, Json::string(n_val), buf.to_string())
          }
        }
        (
          Toggle(
            id=p_id,
            title=p_title,
            subtitle=p_sub,
            checked=p_chk,
            action=p_act,
          ),
          Toggle(
            id=n_id,
            title=n_title,
            subtitle=n_sub,
            checked=n_chk,
            action=n_act,
          ),
        ) => {
          if p_id != n_id ||
            !reserve_id(n_id) ||
            p_title != n_title ||
            p_sub != n_sub ||
            p_act != n_act {
            return false
          }
          if p_chk != n_chk {
            push_entry(
              n_id,
              Json::boolean(n_chk),
              if n_chk {
                "true"
              } else {
                "false"
              },
            )
          }
        }
        (Progress(p), Progress(n)) => {
          if p.id != n.id ||
            !reserve_id(n.id) ||
            p.title != n.title ||
            p.total != n.total {
            return false
          }
          if p.completed != n.completed || p.label != n.label {
            let obj = Json::object({
              "completed": match n.completed {
                Some(c) => Json(c)
                None => Json::null()
              },
              "label": compact_text_json(n.label),
            })
            let buf = StringBuilder(capacity=64)
            buf.write_string("{\"completed\":")
            write_opt_int32(buf, n.completed)
            buf.write_string(",\"label\":")
            write_compact_text(buf, n.label)
            buf.write_char('}')
            push_entry(n.id, obj, buf.to_string())
          }
        }
        _ => {
          match n_item {
            Button(b) => if !reserve_id(b.id) { return false }
            Picker(id~, ..) | Menu(id~, ..) =>
              if !reserve_id(id) {
                return false
              }
            Table(id~, rows~, ..) => {
              if !reserve_id(id) {
                return false
              }
              for r in rows {
                if r.action is Some(_) && !reserve_id(r.id) {
                  return false
                }
              }
            }
            Banner(b) => if !reserve_id(b.id) { return false }
            Graphic(g) => if !reserve_id(g.id) { return false }
            Divider => ()
            _ => return false
          }
          if p_item != n_item {
            return false
          }
        }
      }
    }
    true
  }
  fn diff_sections(
    prev_secs : Array[UiSection],
    next_secs : Array[UiSection],
  ) -> Bool {
    if prev_secs.length() != next_secs.length() {
      return false
    }
    for i, p_sec in prev_secs {
      let n_sec = next_secs[i]
      if p_sec.id != n_sec.id ||
        p_sec.header != n_sec.header ||
        p_sec.footer != n_sec.footer ||
        p_sec.sticky_header != n_sec.sticky_header ||
        p_sec.reorderable != n_sec.reorderable ||
        p_sec.button_styles != n_sec.button_styles ||
        p_sec.composition != n_sec.composition {
        return false
      }
      if n_sec.reorderable && !reserve_id(n_sec.id) {
        return false
      }
      if !diff_items(p_sec.items, n_sec.items) {
        return false
      }
    }
    true
  }
  if !diff_sections(prev.screen.sections, next.screen.sections) {
    return (false, [], [])
  }
  for i, p_sheet in prev.screen.sheets {
    let n_sheet = next.screen.sheets[i]
    if p_sheet.id != n_sheet.id ||
      p_sheet.title != n_sheet.title ||
      !diff_sections(p_sheet.sections, n_sheet.sections) {
      return (false, [], [])
    }
  }
  (true, json_entries, wire_entries)
}

///|
/// Compute a minimal `$values` patch when only leaf values changed between
/// two structurally identical layouts. Returns `None` if structure changed
/// or if no values changed.
pub fn UiLayout::diff_values_patch(
  prev : UiLayout,
  next : UiLayout,
) -> (Json, String)? {
  let (ok, json_entries, wire_entries) = collect_values_diff(prev, next)
  if !ok || wire_entries.is_empty() {
    return None
  }
  let map : Map[String, Json] = Map([])
  for entry in json_entries {
    map[entry.0] = entry.1
  }
  Some(
    (
      Json::object({ "$values": Json::object(map) }),
      encode_values_patch(wire_entries),
    ),
  )
}

///|
fn diff_layout_patch(
  prev : UiLayout,
  next : UiLayout,
  wire_only : Bool,
) -> @core.SlicePatch {
  let (ok, json_entries, wire_entries) = collect_values_diff(prev, next)
  if !ok {
    let j = if wire_only { Json::null() } else { next.to_json_value() }
    return Full(j, next.to_json_string())
  }
  if wire_entries.is_empty() {
    return Unchanged
  }
  let patch_wire = encode_values_patch(wire_entries)
  let patch_json = if wire_only {
    Json::null()
  } else {
    let map : Map[String, Json] = Map([])
    for entry in json_entries {
      map[entry.0] = entry.1
    }
    Json::object({ "$values": Json::object(map) })
  }
  Patch(patch_json, patch_wire)
}

///|
/// Apply a `$values` delta map onto a `UiScreen` while enforcing control invariants.
pub fn UiScreen::apply_values_patch(
  self : UiScreen,
  values : Map[String, Json],
) -> Result[UiScreen, String] {
  let remaining : Map[String, Json] = Map([])
  for k, v in values {
    remaining[k] = v
  }
  let title = match remaining.get("$title") {
    Some(raw) => {
      remaining.remove("$title")
      match decode_compact_text(raw) {
        Ok(t) => t
        Err(msg) => return Err("invalid $title patch: " + msg)
      }
    }
    None => self.title
  }
  fn patch_items(items : Array[UiItem]) -> Result[Array[UiItem], String] {
    let out : Array[UiItem] = []
    for item in items {
      let updated = match item {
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
        ) => {
          let next_title = match remaining.get(id) {
            Some(raw) => {
              remaining.remove(id)
              match decode_compact_text(raw) {
                Ok(t) => t
                Err(msg) => return Err("invalid row title patch: " + msg)
              }
            }
            None => title
          }
          let sub_key = id + ".$subtitle"
          let next_sub = match remaining.get(sub_key) {
            Some(raw) => {
              remaining.remove(sub_key)
              match decode_compact_opt_text(raw) {
                Ok(t) => t
                Err(msg) => return Err("invalid row subtitle patch: " + msg)
              }
            }
            None => subtitle
          }
          let val_key = id + ".$value"
          let next_val = match remaining.get(val_key) {
            Some(raw) => {
              remaining.remove(val_key)
              match decode_compact_opt_text(raw) {
                Ok(t) => t
                Err(msg) => return Err("invalid row value patch: " + msg)
              }
            }
            None => value
          }
          UiItem::Row(
            id~,
            title=next_title,
            subtitle=next_sub,
            value=next_val,
            icon~,
            tone~,
            accessory~,
            disabled~,
            action~,
            actions~,
          )
        }
        Slider(id~, title~, value~, min~, max~, step~, label~, disabled~) => {
          let next_val = match remaining.get(id) {
            Some(Number(n, ..)) => {
              remaining.remove(id)
              guard !n.is_nan() && !n.is_inf() && n >= min && n <= max else {
                return Err("slider patch value out of range for " + id)
              }
              n
            }
            Some(_) => return Err("invalid slider patch value for " + id)
            None => value
          }
          let lbl_key = id + ".$label"
          let next_lbl = match remaining.get(lbl_key) {
            Some(raw) => {
              remaining.remove(lbl_key)
              match decode_compact_opt_text(raw) {
                Ok(t) => t
                Err(msg) => return Err("invalid slider label patch: " + msg)
              }
            }
            None => label
          }
          Slider(
            id~,
            title~,
            value=next_val,
            min~,
            max~,
            step~,
            label=next_lbl,
            disabled~,
          )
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
          let next_val = match remaining.get(id) {
            Some(String(s)) => {
              remaining.remove(id)
              guard !s.contains("\r") && !s.contains("\n") else {
                return Err("invalid single-line text patch for " + id)
              }
              s
            }
            Some(_) => return Err("invalid text_field patch value for " + id)
            None => value
          }
          let next_err = match take_error_patch(remaining, id) {
            Ok(Some(e)) => e
            Ok(None) => error
            Err(msg) => return Err(msg)
          }
          TextField(
            id~,
            title~,
            value=next_val,
            placeholder~,
            disabled~,
            secure~,
            keyboard~,
            submit_label~,
            on_submit~,
            error=next_err,
          )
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
          let next_val = match remaining.get(id) {
            Some(String(s)) => {
              remaining.remove(id)
              guard !s.contains("\r") else {
                return Err("invalid text_area patch for " + id)
              }
              s
            }
            Some(_) => return Err("invalid text_area patch value for " + id)
            None => value
          }
          let next_err = match take_error_patch(remaining, id) {
            Ok(Some(e)) => e
            Ok(None) => error
            Err(msg) => return Err(msg)
          }
          TextArea(
            id~,
            title~,
            value=next_val,
            placeholder~,
            disabled~,
            min_lines~,
            max_lines~,
            error=next_err,
          )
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
          let next_sel = match remaining.get(id) {
            Some(Null) => {
              remaining.remove(id)
              None
            }
            Some(String(s)) => {
              remaining.remove(id)
              guard options.iter().any(c => c.value == s) else {
                return Err("unknown search_picker patch choice for " + id)
              }
              Some(s)
            }
            Some(_) => return Err("invalid search_picker patch value for " + id)
            None => selected
          }
          SearchPicker(
            id~,
            title~,
            selected=next_sel,
            options~,
            placeholder~,
            clearable~,
            disabled~,
          )
        }
        DatePicker(id~, title~, value~, mode~, min~, max~, disabled~) =>
          match remaining.get(id) {
            Some(String(s)) => {
              remaining.remove(id)
              guard valid_date_value(s, mode) else {
                return Err("invalid date patch value for " + id)
              }
              DatePicker(id~, title~, value=s, mode~, min~, max~, disabled~)
            }
            Some(_) => return Err("invalid date_picker patch value for " + id)
            None =>
              DatePicker(id~, title~, value~, mode~, min~, max~, disabled~)
          }
        Toggle(id~, title~, subtitle~, checked~, action~) =>
          match remaining.get(id) {
            Some(True) => {
              remaining.remove(id)
              Toggle(id~, title~, subtitle~, checked=true, action~)
            }
            Some(False) => {
              remaining.remove(id)
              Toggle(id~, title~, subtitle~, checked=false, action~)
            }
            Some(_) => return Err("invalid toggle patch value for " + id)
            None => Toggle(id~, title~, subtitle~, checked~, action~)
          }
        Progress(p) =>
          match remaining.get(p.id) {
            Some(Object(obj)) => {
              remaining.remove(p.id)
              let completed = match obj.get("completed") {
                Some(Null) => None
                Some(Number(n, ..)) if positive_or_zero_int32(n) => {
                  let c = n.to_int()
                  guard c <= p.total else {
                    return Err("progress completed out of range for " + p.id)
                  }
                  Some(c)
                }
                _ => return Err("invalid progress completed patch for " + p.id)
              }
              let label = match obj.get("label") {
                Some(raw) =>
                  match decode_compact_text(raw) {
                    Ok(t) => t
                    Err(msg) =>
                      return Err("invalid progress label patch: " + msg)
                  }
                None => p.label
              }
              Progress({ ..p, completed, label, })
            }
            Some(_) => return Err("invalid progress patch for " + p.id)
            None => Progress(p)
          }
        other => other
      }
      out.push(updated)
    }
    Ok(out)
  }
  fn patch_sections(
    sections : Array[UiSection],
  ) -> Result[Array[UiSection], String] {
    let out : Array[UiSection] = []
    for sec in sections {
      match patch_items(sec.items) {
        Ok(items) => out.push({ ..sec, items, })
        Err(msg) => return Err(msg)
      }
    }
    Ok(out)
  }
  let sections = match patch_sections(self.sections) {
    Ok(s) => s
    Err(msg) => return Err(msg)
  }
  let sheets : Array[UiSheet] = []
  for sheet in self.sheets {
    match patch_sections(sheet.sections) {
      Ok(s) => sheets.push({ ..sheet, sections: s, })
      Err(msg) => return Err(msg)
    }
  }
  for key, _ in remaining {
    return Err("unknown $values slot key: " + key)
  }
  Ok({ ..self, title, sections, sheets, })
}

///|
/// Take an optional `<id>.$error` slot. `Ok(None)` when absent,
/// `Ok(Some(next))` when present (where `next` may clear the message).
fn take_error_patch(
  remaining : Map[String, Json],
  id : String,
) -> Result[UiText??, String] {
  let key = id + ".$error"
  match remaining.get(key) {
    None => Ok(None)
    Some(raw) => {
      remaining.remove(key)
      match decode_compact_opt_text(raw) {
        Ok(t) => Ok(Some(t))
        Err(msg) => Err("invalid field error patch: " + msg)
      }
    }
  }
}

///|
fn positive_or_zero_int32(n : Double) -> Bool {
  !n.is_nan() && !n.is_inf() && n >= 0.0 && n <= 2147483647.0 && n.floor() == n
}

///|
/// Apply a `$values` delta map onto a `UiLayout`.
pub fn UiLayout::apply_values_patch(
  self : UiLayout,
  values : Map[String, Json],
) -> Result[UiLayout, String] {
  match self.screen.apply_values_patch(values) {
    Ok(screen) => Ok({ ..self, screen, })
    Err(msg) => Err(msg)
  }
}
