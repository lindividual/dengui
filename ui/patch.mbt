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
pub fn UiScreen::to_json_string(self : UiScreen) -> String {
  self.to_json_value().stringify()
}

///|
pub fn UiLayout::to_json_string(self : UiLayout) -> String {
  self.to_json_value().stringify()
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
  rank : Map[String, Int32],
) -> Map[String, Bool] {
  let anchored : Map[String, Bool] = Map([])
  let n = cur.length()
  if n == 0 {
    return anchored
  }
  let tail_idx : Array[Int32] = []
  let prev_idx : Array[Int32] = Array::make(n, -1)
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
fn index_of_id(arr : Array[String], target : String) -> Int32 {
  for i, id in arr {
    if id == target {
      return i
    }
  }
  -1
}

///|
fn find_item_index_by_id(items : Array[UiItem], target : String) -> Int32 {
  for i, item in items {
    if item_id(item) == Some(target) {
      return i
    }
  }
  -1
}

///|
fn parse_list_index(raw : Json?, max_inclusive : Int32) -> Int32 raise CodecErr {
  match raw {
    Some(Number(n, ..)) if !n.is_nan() &&
      !n.is_inf() &&
      n.floor() == n &&
      n >= 0.0 &&
      n <= max_inclusive.to_double() => n.to_int()
    Some(Number(_)) => raise CodecErr("list op index out of bounds")
    _ => raise CodecErr("invalid list op index")
  }
}

///|
fn entries_to_values_json(entries : Array[(String, Json)]) -> Json {
  let map : Map[String, Json] = Map([])
  for entry in entries {
    map[entry.0] = entry.1
  }
  Json::object({ "$values": Json::object(map) })
}

///|
fn collect_values_diff(
  prev : UiLayout,
  next : UiLayout,
) -> (Bool, Array[(String, Json)]) {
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
    return (false, [])
  }
  let seen : Map[String, Bool] = Map([])
  let json_entries : Array[(String, Json)] = []
  let list_json_entries : Array[Json] = []
  fn push_entry(key : String, json_val : Json) -> Unit {
    json_entries.push((key, json_val))
  }
  fn reserve_id(id : String) -> Bool {
    if !valid_slot_id(id) || seen.contains(id) {
      return false
    }
    seen[id] = true
    true
  }
  fn push_opt_text(n_id : String, key : String, value : UiText?) -> Unit {
    push_entry(n_id + key, compact_opt_text_json(value))
  }
  if next.search is Some(s) && !reserve_id(s.id) {
    return (false, [])
  }
  for sc in next.shortcuts {
    if !reserve_id(sc.id) {
      return (false, [])
    }
  }
  if prev.screen.title != next.screen.title {
    push_entry("$title", compact_text_json(next.screen.title))
  }
  if prev.selected_row != next.selected_row {
    push_entry("$selected_row", opt_to_json(next.selected_row))
  }
  if prev.toast != next.toast {
    push_entry(
      "$toast",
      next.toast.map(t => t.to_json_value()).unwrap_or(Json::null()),
    )
  }
  if prev.focus != next.focus {
    push_entry(
      "$focus",
      next.focus.map(f => f.to_json_value()).unwrap_or(Json::null()),
    )
  }
  if prev.scroll_to != next.scroll_to {
    push_entry(
      "$scroll_to",
      next.scroll_to.map(st => st.to_json_value()).unwrap_or(Json::null()),
    )
  }
  fn diff_single_item(p_item : UiItem, n_item : UiItem) -> Bool {
    match (p_item, n_item) {
      (
        Row(
          id=pid,
          title=pt,
          subtitle=ps,
          value=pv,
          icon=pi,
          tone=ptone,
          accessory=pa,
          disabled=pd,
          action=pact,
          actions=pacts,
          content=pcnt,
        ),
        Row(
          id=nid,
          title=nt,
          subtitle=ns,
          value=nv,
          icon=ni,
          tone=ntone,
          accessory=na,
          disabled=nd,
          action=nact,
          actions=nacts,
          content=ncnt,
        ),
      ) => {
        guard pid == nid &&
          reserve_id(nid) &&
          pi == ni &&
          ptone == ntone &&
          pa == na &&
          pd == nd &&
          pact == nact &&
          pacts == nacts &&
          pcnt == ncnt else {
          return false
        }
        if pt != nt {
          push_entry(nid, compact_text_json(nt))
        }
        if ps != ns {
          push_opt_text(nid, ".$subtitle", ns)
        }
        if pv != nv {
          push_opt_text(nid, ".$value", nv)
        }
      }
      (
        Slider(
          id=pid,
          title=pt,
          value=pv,
          min=pmn,
          max=pmx,
          step=pst,
          label=pl,
          disabled=pd,
        ),
        Slider(
          id=nid,
          title=nt,
          value=nv,
          min=nmn,
          max=nmx,
          step=nst,
          label=nl,
          disabled=nd,
        ),
      ) => {
        guard pid == nid &&
          reserve_id(nid) &&
          pt == nt &&
          pmn == nmn &&
          pmx == nmx &&
          pst == nst &&
          pd == nd else {
          return false
        }
        if pv != nv {
          push_entry(nid, Json::number(nv))
        }
        if pl != nl {
          push_opt_text(nid, ".$label", nl)
        }
      }
      (
        TextField(
          id=pid,
          title=pt,
          value=pv,
          placeholder=pph,
          disabled=pd,
          secure=ps,
          keyboard=pk,
          submit_label=psl,
          on_submit=pos,
          error=pe,
        ),
        TextField(
          id=nid,
          title=nt,
          value=nv,
          placeholder=nph,
          disabled=nd,
          secure=ns,
          keyboard=nk,
          submit_label=nsl,
          on_submit=nos,
          error=ne,
        ),
      ) => {
        guard pid == nid &&
          reserve_id(nid) &&
          pt == nt &&
          pph == nph &&
          pd == nd &&
          ps == ns &&
          pk == nk &&
          psl == nsl &&
          pos == nos else {
          return false
        }
        if pv != nv {
          push_entry(nid, Json::string(nv))
        }
        if pe != ne {
          push_opt_text(nid, ".$error", ne)
        }
      }
      (
        TextArea(
          id=pid,
          title=pt,
          value=pv,
          placeholder=pph,
          disabled=pd,
          min_lines=pmn,
          max_lines=pmx,
          error=pe,
        ),
        TextArea(
          id=nid,
          title=nt,
          value=nv,
          placeholder=nph,
          disabled=nd,
          min_lines=nmn,
          max_lines=nmx,
          error=ne,
        ),
      ) => {
        guard pid == nid &&
          reserve_id(nid) &&
          pt == nt &&
          pph == nph &&
          pd == nd &&
          pmn == nmn &&
          pmx == nmx else {
          return false
        }
        if pv != nv {
          push_entry(nid, Json::string(nv))
        }
        if pe != ne {
          push_opt_text(nid, ".$error", ne)
        }
      }
      (
        SearchPicker(
          id=pid,
          title=pt,
          selected=ps,
          options=po,
          placeholder=pph,
          clearable=pc,
          disabled=pd,
        ),
        SearchPicker(
          id=nid,
          title=nt,
          selected=ns,
          options=no,
          placeholder=nph,
          clearable=nc,
          disabled=nd,
        ),
      ) => {
        guard pid == nid &&
          reserve_id(nid) &&
          pt == nt &&
          pph == nph &&
          pc == nc &&
          pd == nd &&
          po == no else {
          return false
        }
        if ps != ns {
          push_entry(nid, opt_to_json(ns))
        }
      }
      (
        DatePicker(
          id=pid,
          title=pt,
          value=pv,
          mode=pm,
          min=pmn,
          max=pmx,
          disabled=pd,
        ),
        DatePicker(
          id=nid,
          title=nt,
          value=nv,
          mode=nm,
          min=nmn,
          max=nmx,
          disabled=nd,
        ),
      ) => {
        guard pid == nid &&
          reserve_id(nid) &&
          pt == nt &&
          pm == nm &&
          pmn == nmn &&
          pmx == nmx &&
          pd == nd else {
          return false
        }
        if pv != nv {
          push_entry(nid, Json::string(nv))
        }
      }
      (
        Toggle(id=pid, title=pt, subtitle=ps, checked=pc, action=pa),
        Toggle(id=nid, title=nt, subtitle=ns, checked=nc, action=na),
      ) => {
        guard pid == nid && reserve_id(nid) && pt == nt && ps == ns && pa == na else {
          return false
        }
        if pc != nc {
          push_entry(nid, Json::boolean(nc))
        }
      }
      (Progress(p), Progress(n)) => {
        guard p.id == n.id &&
          reserve_id(n.id) &&
          p.title == n.title &&
          p.total == n.total else {
          return false
        }
        if p.completed != n.completed || p.label != n.label {
          push_entry(n.id, {
            "completed": n.completed.map(c => Json(c)).unwrap_or(Json::null()),
            "label": compact_text_json(n.label),
          })
        }
      }
      _ =>
        if !reserve_item_ids(n_item, reserve_id) || p_item != n_item {
          return false
        }
    }
    true
  }
  fn same_order_keys(p : Array[UiItem], n : Array[UiItem]) -> Bool {
    if p.length() != n.length() {
      return false
    }
    for i, item in p {
      if item_id(item) != item_id(n[i]) {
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
    if n_sec.composition is Some(_) {
      return false
    }
    let prev_ids : Array[String] = []
    let prev_map : Map[String, UiItem] = Map([])
    for item in prev_items {
      guard item_id(item) is Some(id) &&
        valid_slot_id(id) &&
        !prev_map.contains(id) else {
        return false
      }
      prev_ids.push(id)
      prev_map[id] = item
    }
    let next_ids : Array[String] = []
    let next_set : Map[String, Bool] = Map([])
    for item in next_items {
      guard item_id(item) is Some(id) &&
        valid_slot_id(id) &&
        !next_set.contains(id) else {
        return false
      }
      next_ids.push(id)
      next_set[id] = true
    }
    let ops_json : Array[Json] = []
    let cur : Array[String] = []
    for id in prev_ids {
      if next_set.contains(id) {
        cur.push(id)
      } else {
        ops_json.push({ "op": "remove", "id": Json(id) })
      }
    }
    if !prev_items.is_empty() &&
      !next_items.is_empty() &&
      cur.is_empty() &&
      prev.screen.sections.length() == 1 &&
      prev.screen.sheets.is_empty() {
      return false
    }
    let target_surviving : Array[String] = []
    let rank : Map[String, Int32] = Map([])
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
        let _ = cur.remove(index_of_id(cur, u))
        let pos = if idx == target_surviving.length() - 1 {
          cur.length()
        } else {
          index_of_id(cur, target_surviving[idx + 1])
        }
        cur.insert(pos, u)
        ops_json.push({ "op": "move", "id": Json(u), "index": Json(pos) })
      }
      idx = idx - 1
    }
    for i, item in next_items {
      if !prev_map.contains(next_ids[i]) {
        if !reserve_item_ids(item, reserve_id) {
          return false
        }
        ops_json.push({
          "op": "insert",
          "index": Json(i),
          "item": item_to_json_with_styles(item, n_sec.button_styles),
        })
      }
    }
    for i, n_item in next_items {
      if prev_map.get(next_ids[i]) is Some(p_item) &&
        !diff_single_item(p_item, n_item) {
        return false
      }
    }
    if !ops_json.is_empty() {
      let entry_map : Map[String, Json] = Map([])
      if sheet_id is Some(sid) {
        entry_map["sheet"] = Json::string(sid)
      }
      entry_map["section"] = Json::string(n_sec.id)
      entry_map["ops"] = Json::array(ops_json)
      list_json_entries.push(Json::object(entry_map))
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
        p_sec.composition != n_sec.composition ||
        (n_sec.reorderable && !reserve_id(n_sec.id)) {
        return false
      }
      if same_order_keys(p_sec.items, n_sec.items) {
        for j, p_item in p_sec.items {
          if !diff_single_item(p_item, n_sec.items[j]) {
            return false
          }
        }
      } else if !diff_keyed_list(sheet_id, n_sec, p_sec.items, n_sec.items) {
        return false
      }
    }
    true
  }
  if !diff_sections(None, prev.screen.sections, next.screen.sections) {
    return (false, [])
  }
  for i, p_sheet in prev.screen.sheets {
    let n_sheet = next.screen.sheets[i]
    if p_sheet.id != n_sheet.id ||
      p_sheet.title != n_sheet.title ||
      !diff_sections(Some(n_sheet.id), p_sheet.sections, n_sheet.sections) {
      return (false, [])
    }
  }
  if !list_json_entries.is_empty() {
    push_entry("$lists", Json::array(list_json_entries))
  }
  (true, json_entries)
}

///|
pub fn UiLayout::diff_values_patch(prev : UiLayout, next : UiLayout) -> Json? {
  let (ok, entries) = collect_values_diff(prev, next)
  if !ok || entries.is_empty() {
    None
  } else {
    Some(entries_to_values_json(entries))
  }
}

///|
fn diff_layout_patch(prev : UiLayout, next : UiLayout) -> @core.SlicePatch {
  let (ok, entries) = collect_values_diff(prev, next)
  if !ok {
    Full(next.to_json_value())
  } else if entries.is_empty() {
    Unchanged
  } else {
    Patch(entries_to_values_json(entries))
  }
}

///|
fn take_raw(remaining : Map[String, Json], key : String) -> Json? {
  match remaining.get(key) {
    Some(v) => {
      remaining.remove(key)
      Some(v)
    }
    None => None
  }
}

///|
fn take_text_val(
  remaining : Map[String, Json],
  key : String,
  fallback : UiText,
  label : String,
) -> UiText raise CodecErr {
  match take_raw(remaining, key) {
    Some(raw) => lift_ctx(decode_compact_text(raw), "invalid " + label)
    None => fallback
  }
}

///|
fn take_opt_text_val(
  remaining : Map[String, Json],
  key : String,
  fallback : UiText?,
  label : String,
) -> UiText? raise CodecErr {
  match take_raw(remaining, key) {
    Some(raw) => lift_ctx(decode_compact_opt_text(raw), "invalid " + label)
    None => fallback
  }
}

///|
fn apply_list_ops_to_section(
  sec : UiSection,
  ops : Array[Json],
) -> UiSection raise CodecErr {
  guard sec.composition is None else {
    raise CodecErr(
      "cannot apply $lists patch to composition section: " + sec.id,
    )
  }
  guard !ops.is_empty() else {
    raise CodecErr("empty $lists ops for section: " + sec.id)
  }
  let items = sec.items.copy()
  for raw_op in ops {
    guard raw_op is Object(op_obj) else {
      raise CodecErr("invalid $lists op object")
    }
    match op_obj.get("op") {
      Some(String("remove")) => {
        guard op_obj.get("id") is Some(String(id)) && !id.is_empty() else {
          raise CodecErr("invalid $lists remove id")
        }
        let pos = find_item_index_by_id(items, id)
        if pos < 0 {
          raise CodecErr("unknown $lists remove id: " + id)
        }
        let _ = items.remove(pos)
      }
      Some(String("move")) => {
        guard op_obj.get("id") is Some(String(id)) && !id.is_empty() else {
          raise CodecErr("invalid $lists move id")
        }
        let old_pos = find_item_index_by_id(items, id)
        if old_pos < 0 {
          raise CodecErr("unknown $lists move id: " + id)
        }
        let new_pos = parse_list_index(op_obj.get("index"), items.length() - 1)
        let moved = items.remove(old_pos)
        items.insert(new_pos, moved)
      }
      Some(String("insert")) => {
        let idx = parse_list_index(op_obj.get("index"), items.length())
        guard op_obj.get("item") is Some(raw_item) else {
          raise CodecErr("missing $lists insert item")
        }
        let decoded = lift_ctx(
          UiItem::from_json_value(raw_item),
          "invalid $lists insert item",
        )
        guard item_id(decoded) is Some(new_id) && valid_slot_id(new_id) else {
          raise CodecErr("invalid $lists insert item id")
        }
        if find_item_index_by_id(items, new_id) >= 0 {
          raise CodecErr("duplicate $lists insert item id: " + new_id)
        }
        items.insert(idx, decoded)
      }
      _ => raise CodecErr("unknown $lists op")
    }
  }
  { ..sec, items, }
}

///|
/// Apply a `$values` delta map onto a `UiScreen` while enforcing control invariants.
pub fn UiScreen::apply_values_patch(
  self : UiScreen,
  values : Map[String, Json],
) -> Result[UiScreen, String] {
  run_codec(() => {
    let remaining = values.copy()
    let title = take_text_val(remaining, "$title", self.title, "$title patch")
    fn patch_items(items : Array[UiItem]) -> Array[UiItem] raise CodecErr {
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
          ) =>
            UiItem::Row(
              id~,
              title=take_text_val(remaining, id, title, "row title patch"),
              subtitle=take_opt_text_val(
                remaining,
                id + ".$subtitle",
                subtitle,
                "row subtitle patch",
              ),
              value=take_opt_text_val(
                remaining,
                id + ".$value",
                value,
                "row value patch",
              ),
              icon~,
              tone~,
              accessory~,
              disabled~,
              action~,
              actions~,
              content~,
            )
          Slider(id~, title~, value~, min~, max~, step~, label~, disabled~) => {
            let next_val = match take_raw(remaining, id) {
              Some(Number(n, ..)) => {
                guard !n.is_nan() && !n.is_inf() && n >= min && n <= max else {
                  raise CodecErr("slider patch value out of range for " + id)
                }
                n
              }
              Some(_) => raise CodecErr("invalid slider patch value for " + id)
              None => value
            }
            Slider(
              id~,
              title~,
              value=next_val,
              min~,
              max~,
              step~,
              label=take_opt_text_val(
                remaining,
                id + ".$label",
                label,
                "slider label patch",
              ),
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
            let next_val = match take_raw(remaining, id) {
              Some(String(s)) => {
                guard !s.contains("\r") && !s.contains("\n") else {
                  raise CodecErr("invalid single-line text patch for " + id)
                }
                s
              }
              Some(_) =>
                raise CodecErr("invalid text_field patch value for " + id)
              None => value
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
              error=take_opt_text_val(
                remaining,
                id + ".$error",
                error,
                "field error patch",
              ),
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
            let next_val = match take_raw(remaining, id) {
              Some(String(s)) => {
                guard !s.contains("\r") else {
                  raise CodecErr("invalid text_area patch for " + id)
                }
                s
              }
              Some(_) =>
                raise CodecErr("invalid text_area patch value for " + id)
              None => value
            }
            TextArea(
              id~,
              title~,
              value=next_val,
              placeholder~,
              disabled~,
              min_lines~,
              max_lines~,
              error=take_opt_text_val(
                remaining,
                id + ".$error",
                error,
                "field error patch",
              ),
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
            let next_sel = match take_raw(remaining, id) {
              Some(Null) => None
              Some(String(s)) => {
                guard options.iter().any(c => c.value == s) else {
                  raise CodecErr("unknown search_picker patch choice for " + id)
                }
                Some(s)
              }
              Some(_) =>
                raise CodecErr("invalid search_picker patch value for " + id)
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
            match take_raw(remaining, id) {
              Some(String(s)) => {
                guard valid_date_value(s, mode) else {
                  raise CodecErr("invalid date patch value for " + id)
                }
                DatePicker(id~, title~, value=s, mode~, min~, max~, disabled~)
              }
              Some(_) =>
                raise CodecErr("invalid date_picker patch value for " + id)
              None =>
                DatePicker(id~, title~, value~, mode~, min~, max~, disabled~)
            }
          Toggle(id~, title~, subtitle~, checked~, action~) =>
            match take_raw(remaining, id) {
              Some(True) =>
                Toggle(id~, title~, subtitle~, checked=true, action~)
              Some(False) =>
                Toggle(id~, title~, subtitle~, checked=false, action~)
              Some(_) => raise CodecErr("invalid toggle patch value for " + id)
              None => Toggle(id~, title~, subtitle~, checked~, action~)
            }
          Progress(p) =>
            match take_raw(remaining, p.id) {
              Some(Object(obj)) => {
                let completed = match obj.get("completed") {
                  Some(Null) => None
                  Some(Number(n, ..)) if positive_or_zero_int32(n) => {
                    let c = n.to_int()
                    guard c <= p.total else {
                      raise CodecErr(
                        "progress completed out of range for " + p.id,
                      )
                    }
                    Some(c)
                  }
                  _ =>
                    raise CodecErr(
                      "invalid progress completed patch for " + p.id,
                    )
                }
                let label = match obj.get("label") {
                  Some(raw) =>
                    lift_ctx(
                      decode_compact_text(raw),
                      "invalid progress label patch",
                    )
                  None => p.label
                }
                Progress({ ..p, completed, label, })
              }
              Some(_) => raise CodecErr("invalid progress patch for " + p.id)
              None => Progress(p)
            }
          other => other
        }
        out.push(updated)
      }
      out
    }
    fn patch_sections(
      secs : Array[UiSection],
    ) -> Array[UiSection] raise CodecErr {
      let out : Array[UiSection] = []
      for sec in secs {
        out.push({ ..sec, items: patch_items(sec.items), })
      }
      out
    }
    let base_sections = self.sections.copy()
    let base_sheets = self.sheets.copy()
    if take_raw(remaining, "$lists") is Some(raw_lists) {
      guard raw_lists is Array(entries) && !entries.is_empty() else {
        raise CodecErr("invalid $lists patch")
      }
      let touched : Map[(String?, String), Bool] = Map([])
      for raw_entry in entries {
        guard raw_entry is Object(entry_obj) else {
          raise CodecErr("invalid $lists entry")
        }
        let sheet_id : String? = match entry_obj.get("sheet") {
          None | Some(Null) => None
          Some(String(sid)) if !sid.is_empty() => Some(sid)
          _ => raise CodecErr("invalid $lists sheet id")
        }
        guard entry_obj.get("section") is Some(String(sec_id)) &&
          !sec_id.is_empty() else {
          raise CodecErr("invalid $lists section id")
        }
        let key = (sheet_id, sec_id)
        if touched.contains(key) {
          raise CodecErr("duplicate $lists target section: " + sec_id)
        }
        touched[key] = true
        guard entry_obj.get("ops") is Some(Array(ops)) else {
          raise CodecErr("invalid $lists ops array")
        }
        fn apply_into(
          secs : Array[UiSection],
          err_label : String,
        ) -> Unit raise CodecErr {
          for i, sec in secs {
            if sec.id == sec_id {
              secs[i] = apply_list_ops_to_section(sec, ops)
              return
            }
          }
          raise CodecErr("unknown " + err_label + ": " + sec_id)
        }
        match sheet_id {
          None => apply_into(base_sections, "$lists section")
          Some(sid) => {
            let mut found = false
            for s_i, sheet in base_sheets {
              if sheet.id == sid {
                let sheet_secs = sheet.sections.copy()
                apply_into(sheet_secs, "$lists sheet section")
                base_sheets[s_i] = { ..sheet, sections: sheet_secs, }
                found = true
                break
              }
            }
            if !found {
              raise CodecErr("unknown $lists sheet: " + sid)
            }
          }
        }
      }
    }
    let sections = patch_sections(base_sections)
    let sheets : Array[UiSheet] = []
    for sheet in base_sheets {
      sheets.push({ ..sheet, sections: patch_sections(sheet.sections), })
    }
    for key, _ in remaining {
      raise CodecErr("unknown $values slot key: " + key)
    }
    { ..self, title, sections, sheets, }
  })
}

///|
fn positive_or_zero_int32(n : Double) -> Bool {
  !n.is_nan() && !n.is_inf() && n >= 0.0 && n <= 2147483647.0 && n.floor() == n
}

///|
fn[T] take_opt_decoded(
  remaining : Map[String, Json],
  key : String,
  fallback : T?,
  decode : (Json) -> Result[T, String],
) -> T? raise CodecErr {
  match take_raw(remaining, key) {
    None => fallback
    Some(Null) => None
    Some(raw) => Some(lift_ctx(decode(raw), "invalid " + key + " patch"))
  }
}

///|
pub fn UiLayout::apply_values_patch(
  self : UiLayout,
  values : Map[String, Json],
) -> Result[UiLayout, String] {
  run_codec(() => {
    let remaining = values.copy()
    let selected_row = match take_raw(remaining, "$selected_row") {
      None => self.selected_row
      Some(Null) => None
      Some(String(s)) => {
        guard !s.trim().is_empty() && self.row_source is Some(_) else {
          raise CodecErr("invalid $selected_row patch")
        }
        Some(s)
      }
      Some(_) => raise CodecErr("invalid $selected_row patch")
    }
    let toast = take_opt_decoded(
      remaining,
      "$toast",
      self.toast,
      UiToast::from_json_value,
    )
    let focus = take_opt_decoded(
      remaining,
      "$focus",
      self.focus,
      UiFocus::from_json_value,
    )
    let scroll_to = take_opt_decoded(
      remaining,
      "$scroll_to",
      self.scroll_to,
      UiScrollTarget::from_json_value,
    )
    let screen = lift(self.screen.apply_values_patch(remaining))
    { ..self, screen, selected_row, toast, focus, scroll_to, }
  })
}
