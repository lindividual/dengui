///|
fn compact_text_json(text : UiText) -> Json {
  match text {
    Literal(s) => Json::string(s)
    Key(_, _) | Rich(_) => text.to_json_value()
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
    Key(_, _) | Rich(_) => write_ui_text(buf, text)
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
fn item_to_json_with_styles(
  item : UiItem,
  styles : Map[String, UiButtonStyle],
) -> Json {
  let value = item.to_json_value()
  if item is Button(b) &&
    styles.get(b.id) is Some(style) &&
    value is { "button": Object(button), .. } {
    button["appearance"] = Json(style.looks.variants)
  }
  value
}

///|
fn reserve_item_ids(item : UiItem, reserve_id : (String) -> Bool) -> Bool {
  match item {
    Button(b) => reserve_id(b.id)
    Row(id~, ..)
    | TextField(id~, ..)
    | TextArea(id~, ..)
    | SearchPicker(id~, ..)
    | DatePicker(id~, ..)
    | Toggle(id~, ..)
    | Slider(id~, ..)
    | Picker(id~, ..)
    | Menu(id~, ..) => reserve_id(id)
    Progress(p) => reserve_id(p.id)
    Banner(b) => reserve_id(b.id)
    Graphic(g) => reserve_id(g.id)
    Table(id~, rows~, ..) => {
      if !reserve_id(id) {
        return false
      }
      for r in rows {
        if r.action is Some(_) && !reserve_id(r.id) {
          return false
        }
      }
      true
    }
    Divider => true
  }
}

///|
fn lis_anchored_ids(
  cur : Array[String],
  rank : Map[String, Int],
) -> Map[String, Bool] {
  let anchored : Map[String, Bool] = Map([])
  let n = cur.length()
  if n == 0 {
    return anchored
  }
  let tail_idx : Array[Int] = []
  let prev_idx : Array[Int] = Array::make(n, -1)
  for i = 0; i < n; i = i + 1 {
    let r = rank.get(cur[i]).unwrap_or(-1)
    let mut lo = 0
    let mut hi = tail_idx.length()
    while lo < hi {
      let mid = (lo + hi) / 2
      if rank.get(cur[tail_idx[mid]]).unwrap_or(-1) < r {
        lo = mid + 1
      } else {
        hi = mid
      }
    }
    if lo > 0 {
      prev_idx[i] = tail_idx[lo - 1]
    }
    if lo == tail_idx.length() {
      tail_idx.push(i)
    } else {
      tail_idx[lo] = i
    }
  }
  let mut k = tail_idx[tail_idx.length() - 1]
  while k >= 0 {
    anchored[cur[k]] = true
    k = prev_idx[k]
  }
  anchored
}

///|
fn index_of_id(arr : Array[String], target : String) -> Int {
  for i, id in arr {
    if id == target {
      return i
    }
  }
  -1
}

///|
fn find_item_index_by_id(items : Array[UiItem], target : String) -> Int {
  for i, item in items {
    if item_id(item) == Some(target) {
      return i
    }
  }
  -1
}

///|
fn parse_list_index(raw : Json?, max_inclusive : Int) -> Result[Int, String] {
  match raw {
    Some(Number(n, ..)) =>
      if !n.is_nan() &&
        !n.is_inf() &&
        n.floor() == n &&
        n >= 0.0 &&
        n <= max_inclusive.to_double() {
        Ok(n.to_int())
      } else {
        Err("list op index out of bounds")
      }
    _ => Err("invalid list op index")
  }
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
    prev.nav_stack != next.nav_stack ||
    prev.popover != next.popover ||
    prev.row_source != next.row_source ||
    prev.sheet_rows != next.sheet_rows ||
    prev.refresh != next.refresh ||
    prev.search != next.search ||
    prev.shortcuts != next.shortcuts ||
    prev.groups != next.groups ||
    prev.screen.sections.length() != next.screen.sections.length() ||
    prev.screen.sheets.length() != next.screen.sheets.length() {
    return (false, [], [])
  }
  let seen : Map[String, Bool] = Map([])
  let json_entries : Array[(String, Json)] = []
  let wire_entries : Array[(String, String)] = []
  let list_json_entries : Array[Json] = []
  let list_wire_entries : Array[String] = []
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
  if prev.selected_row != next.selected_row {
    let buf = StringBuilder(capacity=32)
    write_opt_string(buf, next.selected_row)
    push_entry("$selected_row", opt_to_json(next.selected_row), buf.to_string())
  }
  if prev.toast != next.toast {
    let (j, w) = match next.toast {
      Some(t) => {
        let buf = StringBuilder(capacity=96)
        write_ui_toast(buf, t)
        (t.to_json_value(), buf.to_string())
      }
      None => (Json::null(), "null")
    }
    push_entry("$toast", j, w)
  }
  if prev.focus != next.focus {
    let (j, w) = match next.focus {
      Some(f) => {
        let buf = StringBuilder(capacity=48)
        write_ui_focus(buf, f)
        (f.to_json_value(), buf.to_string())
      }
      None => (Json::null(), "null")
    }
    push_entry("$focus", j, w)
  }
  if prev.scroll_to != next.scroll_to {
    let (j, w) = match next.scroll_to {
      Some(st) => {
        let buf = StringBuilder(capacity=64)
        write_ui_scroll_target(buf, st)
        (st.to_json_value(), buf.to_string())
      }
      None => (Json::null(), "null")
    }
    push_entry("$scroll_to", j, w)
  }
  fn diff_single_item(p_item : UiItem, n_item : UiItem) -> Bool {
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
            content=p_cnt,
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
            content=n_cnt,
          ),
        ) => {
          if p_id != n_id ||
            !reserve_id(n_id) ||
            p_icon != n_icon ||
            p_tone != n_tone ||
            p_acc != n_acc ||
            p_dis != n_dis ||
            p_act != n_act ||
            p_acts != n_acts ||
            p_cnt != n_cnt {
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
          if !reserve_item_ids(n_item, reserve_id) {
            return false
          }
          if p_item != n_item {
            return false
          }
        }
      }
      true
  }
  fn same_order_keys(
    prev_items : Array[UiItem],
    next_items : Array[UiItem],
  ) -> Bool {
    if prev_items.length() != next_items.length() {
      return false
    }
    for i, p_item in prev_items {
      if item_id(p_item) != item_id(next_items[i]) {
        return false
      }
    }
    true
  }
  fn diff_items(
    prev_items : Array[UiItem],
    next_items : Array[UiItem],
  ) -> Bool {
    for i, p_item in prev_items {
      if !diff_single_item(p_item, next_items[i]) {
        return false
      }
    }
    true
  }
  fn diff_keyed_list(
    sheet_id : String?,
    n_sec : UiSection,
    prev_items : Array[UiItem],
    next_items : Array[UiItem],
  ) -> Bool {
    // Composition slots are index-addressed, so keyed list ops cannot apply.
    if n_sec.composition is Some(_) {
      return false
    }
    let prev_ids : Array[String] = []
    let prev_map : Map[String, UiItem] = Map([])
    for item in prev_items {
      guard item_id(item) is Some(id) && valid_slot_id(id) else {
        return false
      }
      if prev_map.contains(id) {
        return false
      }
      prev_ids.push(id)
      prev_map[id] = item
    }
    let next_ids : Array[String] = []
    let next_set : Map[String, Bool] = Map([])
    for item in next_items {
      guard item_id(item) is Some(id) && valid_slot_id(id) else {
        return false
      }
      if next_set.contains(id) {
        return false
      }
      next_ids.push(id)
      next_set[id] = true
    }
    // Pass 1: removals & surviving IDs in previous order.
    let ops_json : Array[Json] = []
    let ops_wire : Array[String] = []
    let cur : Array[String] = []
    for id in prev_ids {
      if next_set.contains(id) {
        cur.push(id)
      } else {
        ops_json.push(
          Json::object({
            "op": Json::string("remove"),
            "id": Json::string(id),
          }),
        )
        let buf = StringBuilder(capacity=48)
        buf.write_string("{\"op\":\"remove\",\"id\":")
        write_json_string(buf, id)
        buf.write_char('}')
        ops_wire.push(buf.to_string())
      }
    }
    // Replacing 100% of the sole section is smaller as a full screen.
    if !prev_items.is_empty() &&
      !next_items.is_empty() &&
      cur.is_empty() &&
      prev.screen.sections.length() == 1 &&
      prev.screen.sheets.is_empty() {
      return false
    }
    // Pass 2: minimal moves via LIS over surviving IDs.
    let target_surviving : Array[String] = []
    let rank : Map[String, Int] = Map([])
    for id in next_ids {
      if prev_map.contains(id) {
        rank[id] = target_surviving.length()
        target_surviving.push(id)
      }
    }
    let anchored = lis_anchored_ids(cur, rank)
    let mut idx = target_surviving.length() - 1
    while idx >= 0 {
      let u = target_surviving[idx]
      if !anchored.contains(u) {
        let old_pos = index_of_id(cur, u)
        let _ = cur.remove(old_pos)
        let pos = if idx == target_surviving.length() - 1 {
          cur.length()
        } else {
          index_of_id(cur, target_surviving[idx + 1])
        }
        cur.insert(pos, u)
        ops_json.push(
          Json::object({
            "op": Json::string("move"),
            "id": Json::string(u),
            "index": Json(pos),
          }),
        )
        let buf = StringBuilder(capacity=64)
        buf.write_string("{\"op\":\"move\",\"id\":")
        write_json_string(buf, u)
        buf.write_string(",\"index\":")
        write_int32(buf, pos)
        buf.write_char('}')
        ops_wire.push(buf.to_string())
      }
      idx = idx - 1
    }
    // Pass 3: insertions in final index order.
    for i, item in next_items {
      let id = next_ids[i]
      if !prev_map.contains(id) {
        if !reserve_item_ids(item, reserve_id) {
          return false
        }
        ops_json.push(
          Json::object({
            "op": Json::string("insert"),
            "index": Json(i),
            "item": item_to_json_with_styles(item, n_sec.button_styles),
          }),
        )
        let buf = StringBuilder(capacity=128)
        buf.write_string("{\"op\":\"insert\",\"index\":")
        write_int32(buf, i)
        buf.write_string(",\"item\":")
        write_ui_item(buf, item, n_sec.button_styles)
        buf.write_char('}')
        ops_wire.push(buf.to_string())
      }
    }
    // Pass 4: surviving leaf diffs.
    for i, n_item in next_items {
      let id = next_ids[i]
      if prev_map.get(id) is Some(p_item) {
        if !diff_single_item(p_item, n_item) {
          return false
        }
      }
    }
    if !ops_wire.is_empty() {
      let entry_map : Map[String, Json] = Map([])
      let buf = StringBuilder(capacity=128)
      buf.write_char('{')
      if sheet_id is Some(sid) {
        entry_map["sheet"] = Json::string(sid)
        buf.write_string("\"sheet\":")
        write_json_string(buf, sid)
        buf.write_char(',')
      }
      entry_map["section"] = Json::string(n_sec.id)
      entry_map["ops"] = Json::array(ops_json)
      buf.write_string("\"section\":")
      write_json_string(buf, n_sec.id)
      buf.write_string(",\"ops\":[")
      for j, op_wire in ops_wire {
        if j > 0 {
          buf.write_char(',')
        }
        buf.write_string(op_wire)
      }
      buf.write_string("]}")
      list_json_entries.push(Json::object(entry_map))
      list_wire_entries.push(buf.to_string())
    }
    true
  }
  fn diff_sections(
    sheet_id : String?,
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
        p_sec.grid != n_sec.grid ||
        p_sec.button_styles != n_sec.button_styles ||
        p_sec.composition != n_sec.composition {
        return false
      }
      if n_sec.reorderable && !reserve_id(n_sec.id) {
        return false
      }
      if same_order_keys(p_sec.items, n_sec.items) {
        if !diff_items(p_sec.items, n_sec.items) {
          return false
        }
      } else if !diff_keyed_list(sheet_id, n_sec, p_sec.items, n_sec.items) {
        return false
      }
    }
    true
  }
  if !diff_sections(None, prev.screen.sections, next.screen.sections) {
    return (false, [], [])
  }
  for i, p_sheet in prev.screen.sheets {
    let n_sheet = next.screen.sheets[i]
    if p_sheet.id != n_sheet.id ||
      p_sheet.title != n_sheet.title ||
      !diff_sections(Some(n_sheet.id), p_sheet.sections, n_sheet.sections) {
      return (false, [], [])
    }
  }
  if !list_wire_entries.is_empty() {
    let buf = StringBuilder(capacity=160)
    buf.write_char('[')
    for i, w in list_wire_entries {
      if i > 0 {
        buf.write_char(',')
      }
      buf.write_string(w)
    }
    buf.write_char(']')
    push_entry("$lists", Json::array(list_json_entries), buf.to_string())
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
          content~,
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
            content~,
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
  let base_sections = self.sections.copy()
  let base_sheets = self.sheets.copy()
  match remaining.get("$lists") {
    None => ()
    Some(raw_lists) => {
      remaining.remove("$lists")
      guard raw_lists is Array(entries) && !entries.is_empty() else {
        return Err("invalid $lists patch")
      }
      let touched : Map[(String?, String), Bool] = Map([])
      fn apply_ops_to_section(
        sec : UiSection,
        ops : Array[Json],
      ) -> Result[UiSection, String] {
        guard sec.composition is None else {
          return Err("cannot apply $lists patch to composition section: " + sec.id)
        }
        guard !ops.is_empty() else {
          return Err("empty $lists ops for section: " + sec.id)
        }
        let items = sec.items.copy()
        for raw_op in ops {
          guard raw_op is Object(op_obj) else {
            return Err("invalid $lists op object")
          }
          match op_obj.get("op") {
            Some(String("remove")) => {
              guard op_obj.get("id") is Some(String(id)) && !id.is_empty() else {
                return Err("invalid $lists remove id")
              }
              let pos = find_item_index_by_id(items, id)
              if pos < 0 {
                return Err("unknown $lists remove id: " + id)
              }
              let _ = items.remove(pos)
            }
            Some(String("move")) => {
              guard op_obj.get("id") is Some(String(id)) && !id.is_empty() else {
                return Err("invalid $lists move id")
              }
              let old_pos = find_item_index_by_id(items, id)
              if old_pos < 0 {
                return Err("unknown $lists move id: " + id)
              }
              let new_pos = match
                parse_list_index(op_obj.get("index"), items.length() - 1) {
                Ok(idx) => idx
                Err(msg) => return Err(msg)
              }
              let moved = items.remove(old_pos)
              items.insert(new_pos, moved)
            }
            Some(String("insert")) => {
              let idx = match
                parse_list_index(op_obj.get("index"), items.length()) {
                Ok(v) => v
                Err(msg) => return Err(msg)
              }
              guard op_obj.get("item") is Some(raw_item) else {
                return Err("missing $lists insert item")
              }
              let decoded = match UiItem::from_json_value(raw_item) {
                Ok(it) => it
                Err(msg) => return Err("invalid $lists insert item: " + msg)
              }
              guard item_id(decoded) is Some(new_id) && valid_slot_id(new_id) else {
                return Err("invalid $lists insert item id")
              }
              if find_item_index_by_id(items, new_id) >= 0 {
                return Err("duplicate $lists insert item id: " + new_id)
              }
              items.insert(idx, decoded)
            }
            _ => return Err("unknown $lists op")
          }
        }
        Ok({ ..sec, items, })
      }
      for raw_entry in entries {
        guard raw_entry is Object(entry_obj) else {
          return Err("invalid $lists entry")
        }
        let sheet_id : String? = match entry_obj.get("sheet") {
          None | Some(Null) => None
          Some(String(sid)) if !sid.is_empty() => Some(sid)
          _ => return Err("invalid $lists sheet id")
        }
        guard entry_obj.get("section") is Some(String(sec_id)) &&
          !sec_id.is_empty() else {
          return Err("invalid $lists section id")
        }
        let key = (sheet_id, sec_id)
        if touched.contains(key) {
          return Err("duplicate $lists target section: " + sec_id)
        }
        touched[key] = true
        guard entry_obj.get("ops") is Some(Array(ops)) else {
          return Err("invalid $lists ops array")
        }
        match sheet_id {
          None => {
            let mut found = false
            for i, sec in base_sections {
              if sec.id == sec_id {
                match apply_ops_to_section(sec, ops) {
                  Ok(updated_sec) => {
                    base_sections[i] = updated_sec
                    found = true
                    break
                  }
                  Err(msg) => return Err(msg)
                }
              }
            }
            if !found {
              return Err("unknown $lists section: " + sec_id)
            }
          }
          Some(sid) => {
            let mut found_sheet = false
            for s_i, sheet in base_sheets {
              if sheet.id == sid {
                found_sheet = true
                let sheet_secs = sheet.sections.copy()
                let mut found_sec = false
                for i, sec in sheet_secs {
                  if sec.id == sec_id {
                    match apply_ops_to_section(sec, ops) {
                      Ok(updated_sec) => {
                        sheet_secs[i] = updated_sec
                        found_sec = true
                        break
                      }
                      Err(msg) => return Err(msg)
                    }
                  }
                }
                if !found_sec {
                  return Err("unknown $lists sheet section: " + sec_id)
                }
                base_sheets[s_i] = { ..sheet, sections: sheet_secs, }
                break
              }
            }
            if !found_sheet {
              return Err("unknown $lists sheet: " + sid)
            }
          }
        }
      }
    }
  }
  let sections = match patch_sections(base_sections) {
    Ok(s) => s
    Err(msg) => return Err(msg)
  }
  let sheets : Array[UiSheet] = []
  for sheet in base_sheets {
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
  let remaining : Map[String, Json] = Map([])
  for k, v in values {
    remaining[k] = v
  }
  let selected_row = match remaining.get("$selected_row") {
    None => self.selected_row
    Some(Null) => {
      remaining.remove("$selected_row")
      None
    }
    Some(String(s)) => {
      remaining.remove("$selected_row")
      guard !s.trim().is_empty() && self.row_source is Some(_) else {
        return Err("invalid $selected_row patch")
      }
      Some(s)
    }
    Some(_) => return Err("invalid $selected_row patch")
  }
  let toast = match remaining.get("$toast") {
    None => self.toast
    Some(Null) => {
      remaining.remove("$toast")
      None
    }
    Some(raw) => {
      remaining.remove("$toast")
      match UiToast::from_json_value(raw) {
        Ok(t) => Some(t)
        Err(msg) => return Err("invalid $toast patch: " + msg)
      }
    }
  }
  let focus = match remaining.get("$focus") {
    None => self.focus
    Some(Null) => {
      remaining.remove("$focus")
      None
    }
    Some(raw) => {
      remaining.remove("$focus")
      match UiFocus::from_json_value(raw) {
        Ok(f) => Some(f)
        Err(msg) => return Err("invalid $focus patch: " + msg)
      }
    }
  }
  let scroll_to = match remaining.get("$scroll_to") {
    None => self.scroll_to
    Some(Null) => {
      remaining.remove("$scroll_to")
      None
    }
    Some(raw) => {
      remaining.remove("$scroll_to")
      match UiScrollTarget::from_json_value(raw) {
        Ok(st) => Some(st)
        Err(msg) => return Err("invalid $scroll_to patch: " + msg)
      }
    }
  }
  match self.screen.apply_values_patch(remaining) {
    Ok(screen) => Ok({ ..self, screen, selected_row, toast, focus, scroll_to })
    Err(msg) => Err(msg)
  }
}
