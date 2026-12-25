///|
pub fn UiItem::to_json_value(self : UiItem) -> Json {
  match self {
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
      let obj : Map[String, Json] = {
        "kind": Json("row"),
        "id": Json(id),
        "title": title.to_json_value(),
        "subtitle": opt_text_to_json(subtitle),
        "value": opt_text_to_json(value),
        "icon": opt_icon_to_json(icon),
        "tone": tone.to_json_value(),
        "accessory": accessory.to_json_value(),
        "disabled": Json(disabled),
        "action": action.map(a => a.to_json_value()).unwrap_or(Json::null()),
        "actions": Json::array(actions.map(b => b.to_json_value())),
      }
      if content is Some(slot) {
        obj["content"] = slot.to_json_value()
      }
      Json::object(obj)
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
      let obj : Map[String, Json] = {
        "kind": Json("text_field"),
        "id": Json(id),
        "title": title.to_json_value(),
        "value": Json(value),
        "placeholder": opt_text_to_json(placeholder),
        "disabled": Json(disabled),
      }
      if secure {
        obj["secure"] = Json(true)
      }
      if keyboard != Default {
        obj["keyboard"] = Json(keyboard.to_wire())
      }
      if submit_label != Default {
        obj["submit_label"] = Json(submit_label.to_wire())
      }
      if on_submit is Some(a) {
        obj["on_submit"] = a.to_json_value()
      }
      if error is Some(e) {
        obj["error"] = e.to_json_value()
      }
      Json::object(obj)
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
      let obj : Map[String, Json] = {
        "kind": Json("text_area"),
        "id": Json(id),
        "title": title.to_json_value(),
        "value": Json(value),
        "placeholder": opt_text_to_json(placeholder),
        "disabled": Json(disabled),
        "min_lines": Json(min_lines.to_double()),
        "max_lines": Json(max_lines.to_double()),
      }
      if error is Some(e) {
        obj["error"] = e.to_json_value()
      }
      Json::object(obj)
    }
    Toggle(id~, title~, subtitle~, checked~, action~) =>
      {
        "kind": "toggle",
        "id": Json(id),
        "title": title.to_json_value(),
        "subtitle": opt_text_to_json(subtitle),
        "checked": Json(checked),
        "action": action.to_json_value(),
      }
    Picker(id~, title~, style~, selected~, options~) =>
      {
        "kind": "picker",
        "id": Json(id),
        "title": title.to_json_value(),
        "style": style.to_json_value(),
        "selected": Json(selected),
        "options": Json::array(options.map(o => o.to_json_value())),
      }
    Slider(id~, title~, value~, min~, max~, step~, label~, disabled~) =>
      {
        "kind": "slider",
        "id": Json(id),
        "title": title.to_json_value(),
        "value": Json(value),
        "min": Json(min),
        "max": Json(max),
        "step": Json(step),
        "label": opt_text_to_json(label),
        "disabled": Json(disabled),
      }
    DatePicker(id~, title~, value~, mode~, min~, max~, disabled~) =>
      {
        "kind": "date_picker",
        "id": Json(id),
        "title": title.to_json_value(),
        "value": Json(value),
        "mode": mode.to_json_value(),
        "min": opt_to_json(min),
        "max": opt_to_json(max),
        "disabled": Json(disabled),
      }
    Menu(id~, title~, icon~, disabled~, actions~, content~) => {
      let obj : Map[String, Json] = {
        "kind": Json("menu"),
        "id": Json(id),
        "title": title.to_json_value(),
        "icon": opt_icon_to_json(icon),
        "disabled": Json(disabled),
        "actions": Json::array(actions.map(b => b.to_json_value())),
      }
      if content is Some(slot) {
        obj["content"] = slot.to_json_value()
      }
      Json::object(obj)
    }
    SearchPicker(
      id~,
      title~,
      selected~,
      options~,
      placeholder~,
      clearable~,
      disabled~,
    ) =>
      {
        "kind": "search_picker",
        "id": Json(id),
        "title": title.to_json_value(),
        "selected": opt_to_json(selected),
        "placeholder": opt_text_to_json(placeholder),
        "clearable": Json(clearable),
        "disabled": Json(disabled),
        "options": Json::array(options.map(c => c.to_json_value())),
      }
    Table(id~, title~, columns~, rows~, sort~, striped~) => {
      let obj : Map[String, Json] = {
        "kind": Json("table"),
        "id": Json(id),
        "title": title.to_json_value(),
        "columns": Json::array(columns.map(c => c.to_json_value())),
        "rows": Json::array(rows.map(r => r.to_json_value())),
      }
      if sort is Some(s) {
        obj["sort"] = s.to_json_value()
      }
      if striped {
        obj["striped"] = Json(true)
      }
      Json::object(obj)
    }
    Banner(b) => { "kind": "banner", "banner": b.to_json_value() }
    Progress(p) => p.to_json_value()
    Graphic(g) => { "kind": "graphic", "graphic": g.to_json_value() }
    Button(b) => { "kind": "button", "button": b.to_json_value() }
    Divider => { "kind": "divider" }
  }
}

///|
pub fn UiItem::from_json_value(json : Json) -> Result[UiItem, String] {
  run_codec(() => {
    let obj = r_obj(json, "UiItem")
    let kind = r_str(obj, "kind", "UiItem")
    match kind {
      "row" =>
        Row(
          id=r_str(obj, "id", "UiItem"),
          title=r_text(obj, "title", "UiItem.title"),
          subtitle=o_text(obj, "subtitle", "UiItem"),
          value=o_text(obj, "value", "UiItem"),
          icon=o_icon(obj, "icon", "UiItem"),
          tone=o_decoded(obj, "tone", "UiItem", UiTone::from_json_value).unwrap_or(
            Default,
          ),
          accessory=o_decoded(
            obj,
            "accessory",
            "UiItem",
            UiAccessory::from_json_value,
          ).unwrap_or(Empty),
          disabled=o_bool(obj, "disabled", false, "UiItem"),
          action=o_decoded(obj, "action", "UiItem", UiAction::from_json_value),
          actions=r_arr_map(
            obj,
            "actions",
            "UiItem",
            UiButton::from_json_value,
            required=false,
          ),
          content=o_decoded(obj, "content", "UiItem", UiSlot::from_json_value),
        )
      "text_field" | "text_area" => {
        guard json
          is { "id": String(id), "title": raw, "value": String(value), .. } else {
          raise CodecErr("invalid UiItem." + kind)
        }
        let disabled = r_bool(obj, "disabled", "UiItem")
        let title = lift_ctx(UiText::from_json_value(raw), "UiItem.title")
        let placeholder = o_text(obj, "placeholder", "UiItem")
        let error = o_text(obj, "error", "UiItem")
        if kind == "text_area" {
          guard row_number(obj.get("min_lines").unwrap_or(0), 1, 64)
            is Some(min_lines) &&
            row_number(obj.get("max_lines").unwrap_or(0), 2, 64)
            is Some(max_lines) &&
            max_lines >= min_lines &&
            !value.contains("\r") else {
            raise CodecErr("invalid UiItem.text_area")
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
          )
        } else {
          let secure = o_bool(obj, "secure", false, "UiItem")
          let keyboard = o_decoded(obj, "keyboard", "UiItem", raw => {
            wire_enum_from_json(raw, "UiItem.keyboard", UiKeyboard::from_wire)
          }).unwrap_or(Default)
          let submit_label = o_decoded(obj, "submit_label", "UiItem", raw => {
            wire_enum_from_json(
              raw,
              "UiItem.submit_label",
              UiSubmitLabel::from_wire,
            )
          }).unwrap_or(Default)
          let on_submit = o_decoded(
            obj,
            "on_submit",
            "UiItem",
            UiAction::from_json_value,
          )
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
          )
        }
      }
      "toggle" =>
        Toggle(
          id=r_str(obj, "id", "UiItem"),
          title=r_text(obj, "title", "UiItem.title"),
          subtitle=o_text(obj, "subtitle", "UiItem"),
          checked=r_bool(obj, "checked", "UiItem"),
          action=r_decoded(obj, "action", "UiItem", UiAction::from_json_value),
        )
      "picker" =>
        Picker(
          id=r_str(obj, "id", "UiItem"),
          title=r_text(obj, "title", "UiItem.title"),
          style=r_decoded(
            obj,
            "style",
            "UiItem",
            UiPickerStyle::from_json_value,
          ),
          selected=r_str(obj, "selected", "UiItem"),
          options=r_arr_map(obj, "options", "UiItem", UiOption::from_json_value),
        )
      "slider" =>
        Slider(
          id=r_str(obj, "id", "UiItem"),
          title=r_text(obj, "title", "UiItem.title"),
          value=r_num(obj, "value", "UiItem"),
          min=r_num(obj, "min", "UiItem"),
          max=r_num(obj, "max", "UiItem"),
          step=r_num(obj, "step", "UiItem"),
          label=o_text(obj, "label", "UiItem"),
          disabled=o_bool(obj, "disabled", false, "UiItem"),
        )
      "date_picker" =>
        DatePicker(
          id=r_str(obj, "id", "UiItem"),
          title=r_text(obj, "title", "UiItem.title"),
          value=r_str(obj, "value", "UiItem"),
          mode=r_decoded(obj, "mode", "UiItem", UiDateMode::from_json_value),
          min=o_str(obj, "min", "UiItem"),
          max=o_str(obj, "max", "UiItem"),
          disabled=o_bool(obj, "disabled", false, "UiItem"),
        )
      "menu" =>
        Menu(
          id=r_str(obj, "id", "UiItem"),
          title=r_text(obj, "title", "UiItem.title"),
          icon=o_icon(obj, "icon", "UiItem"),
          disabled=o_bool(obj, "disabled", false, "UiItem"),
          actions=r_arr_map(obj, "actions", "UiItem", UiButton::from_json_value),
          content=o_decoded(obj, "content", "UiItem", UiSlot::from_json_value),
        )
      "search_picker" =>
        SearchPicker(
          id=r_str(obj, "id", "UiItem"),
          title=r_text(obj, "title", "UiItem.title"),
          selected=o_str(obj, "selected", "UiItem"),
          placeholder=o_text(obj, "placeholder", "UiItem"),
          clearable=o_bool(obj, "clearable", false, "UiItem"),
          disabled=o_bool(obj, "disabled", false, "UiItem"),
          options=r_arr_map(
            obj,
            "options",
            "UiItem",
            UiChoice::from_json_value,
            max_len=search_picker_max_options,
          ),
        )
      "table" => {
        let id = r_str(obj, "id", "UiItem")
        let title = r_text(obj, "title", "UiItem.title")
        let columns = r_arr_map(
          obj,
          "columns",
          "UiItem",
          UiTableColumn::from_json_value,
          min_len=1,
          max_len=table_max_columns,
        )
        let rows = r_arr_map(
          obj,
          "rows",
          "UiItem",
          UiTableRow::from_json_value,
          max_len=table_max_rows,
        )
        let sort = o_decoded(
          obj,
          "sort",
          "UiItem",
          UiTableSort::from_json_value,
        )
        let striped = o_bool(obj, "striped", false, "UiItem")
        guard id.trim() != "" else { raise CodecErr("empty table identifier") }
        let errors = []
        audit_table_shape(title, columns, rows, sort, "UiItem.table", errors)
        guard errors.is_empty() else { raise CodecErr(errors[0]) }
        Table(id~, title~, columns~, rows~, sort~, striped~)
      }
      "banner" =>
        Banner(r_decoded(obj, "banner", "UiItem", UiBanner::from_json_value))
      "progress" => Progress(lift(UiProgress::read(json)))
      "graphic" => lift(UiGraphic::read(json))
      "button" =>
        Button(r_decoded(obj, "button", "UiItem", UiButton::from_json_value))
      "divider" => Divider
      _ => raise CodecErr("unknown UiItem.kind: " + kind)
    }
  })
}

///|
pub fn UiSection::to_json_value(self : UiSection) -> Json {
  let obj : Map[String, Json] = {
    "id": Json(self.id),
    "header": opt_text_to_json(self.header),
    "footer": opt_text_to_json(self.footer),
    "items": Json::array(
      self.items.map(i => item_to_json_with_styles(i, self.button_styles)),
    ),
  }
  if self.sticky_header {
    obj["sticky_header"] = Json(true)
  }
  if self.reorderable {
    obj["reorderable"] = Json(true)
  }
  if self.grid is Some(g) {
    obj["grid"] = g.to_json_value()
  }
  if self.composition is Some(tree) {
    obj["composition"] = Json(tree)
  }
  Json::object(obj)
}

///|
pub fn UiGridLayout::to_json_value(self : UiGridLayout) -> Json {
  let obj : Map[String, Json] = { "spacing": Json(self.spacing.to_double()) }
  if self.columns is Some(c) {
    obj["columns"] = Json(c.to_double())
  }
  if self.min_width is Some(w) {
    obj["min_width"] = Json(w.to_double())
  }
  Json::object(obj)
}

///|
pub fn UiGridLayout::from_json_value(
  json : Json,
) -> Result[UiGridLayout, String] {
  run_codec(() => {
    let obj = r_obj(json, "UiGridLayout")
    let columns = o_int_range(obj, "columns", 1, 12, "UiGridLayout")
    let min_width = o_int_range(obj, "min_width", 40, 1200, "UiGridLayout")
    if columns is None && min_width is None {
      raise CodecErr("UiGridLayout requires columns or min_width")
    }
    let spacing = r_int_range(
      obj.get("spacing"),
      0,
      64,
      "UiGridLayout.spacing",
      required=false,
      default=12,
    ).unwrap_or(12)
    { columns, min_width, spacing, }
  })
}

///|
pub fn UiSection::from_json_value(json : Json) -> Result[UiSection, String] {
  run_codec(() => {
    let obj = r_obj(json, "UiSection")
    let id = r_str(obj, "id", "UiSection")
    let items : Array[UiItem] = []
    let button_styles = Map([])
    guard obj.get("items") is Some(Array(arr)) else {
      raise CodecErr("expected array for UiSection.items")
    }
    for idx, raw in arr {
      let item = lift_ctx(
        UiItem::from_json_value(raw),
        "UiSection.items[" + idx.to_string() + "]",
      )
      if item is Button(b) &&
        raw is { "button": { "appearance": appearance, .. }, .. } {
        guard read_button_style(appearance) is Some(style) else {
          raise CodecErr("invalid button appearance")
        }
        button_styles[b.id] = style
      }
      items.push(item)
    }
    let composition = match obj.get("composition") {
      None | Some(Null) => None
      Some(raw) => {
        let tree = lift_ctx(read_tree(raw), "UiSection.composition")
        guard tree.valid(items) else {
          raise CodecErr("UiSection.composition: invalid section composition")
        }
        Some(tree)
      }
    }
    {
      id,
      header: o_text(obj, "header", "UiSection"),
      footer: o_text(obj, "footer", "UiSection"),
      items,
      sticky_header: o_bool(obj, "sticky_header", false, "UiSection"),
      reorderable: o_bool(obj, "reorderable", false, "UiSection"),
      grid: o_decoded(obj, "grid", "UiSection", UiGridLayout::from_json_value),
      composition,
      button_styles,
    }
  })
}

///|
pub fn UiSheet::to_json_value(self : UiSheet) -> Json {
  {
    "id": Json(self.id),
    "title": self.title.to_json_value(),
    "sections": Json::array(self.sections.map(s => s.to_json_value())),
  }
}

///|
pub fn UiSheet::from_json_value(json : Json) -> Result[UiSheet, String] {
  run_codec(() => {
    let obj = r_obj(json, "UiSheet")
    {
      id: r_str(obj, "id", "UiSheet"),
      title: r_text(obj, "title", "UiSheet.title"),
      sections: r_arr_map(
        obj,
        "sections",
        "UiSheet",
        UiSection::from_json_value,
      ),
    }
  })
}

///|
pub fn UiScreen::to_json_value(self : UiScreen) -> Json {
  {
    "id": Json(self.id),
    "title": self.title.to_json_value(),
    "title_mode": self.title_mode.to_json_value(),
    "sections": Json::array(self.sections.map(s => s.to_json_value())),
    "sheets": Json::array(self.sheets.map(s => s.to_json_value())),
  }
}

///|
pub fn UiScreen::from_json_value(json : Json) -> Result[UiScreen, String] {
  run_codec(() => {
    let obj = r_obj(json, "UiScreen")
    {
      id: r_str(obj, "id", "UiScreen"),
      title: r_text(obj, "title", "UiScreen.title"),
      title_mode: o_decoded(
        obj,
        "title_mode",
        "UiScreen",
        UiTitleMode::from_json_value,
      ).unwrap_or(Large),
      sections: r_arr_map(
        obj,
        "sections",
        "UiScreen",
        UiSection::from_json_value,
      ),
      sheets: r_arr_map(
        obj,
        "sheets",
        "UiScreen",
        UiSheet::from_json_value,
        required=false,
      ),
    }
  })
}

///|
pub fn UiToast::to_json_value(self : UiToast) -> Json {
  {
    "id": Json(self.id),
    "message": self.message.to_json_value(),
    "tone": self.tone.to_json_value(),
    "duration_ms": Json(self.duration_ms.to_double()),
    "action": self.action.map(b => b.to_json_value()).unwrap_or(Json::null()),
    "on_dismiss": self.on_dismiss
    .map(a => a.to_json_value())
    .unwrap_or(Json::null()),
  }
}

///|
pub fn UiToast::from_json_value(json : Json) -> Result[UiToast, String] {
  run_codec(() => {
    let obj = r_obj(json, "UiToast")
    let id = r_str(obj, "id", "UiToast")
    guard !id.is_empty() else { raise CodecErr("UiToast.id cannot be empty") }
    {
      id,
      message: r_text(obj, "message", "UiToast.message"),
      tone: o_decoded(obj, "tone", "UiToast", UiTone::from_json_value).unwrap_or(
        Default,
      ),
      duration_ms: r_int_range(
        obj.get("duration_ms"),
        0,
        15000,
        "UiToast.duration_ms",
        required=false,
        default=3000,
      ).unwrap_or(3000),
      action: o_decoded(obj, "action", "UiToast", UiButton::from_json_value),
      on_dismiss: o_decoded(
        obj,
        "on_dismiss",
        "UiToast",
        UiAction::from_json_value,
      ),
    }
  })
}

///|
pub fn UiSearch::to_json_value(self : UiSearch) -> Json {
  {
    "id": Json(self.id),
    "value": Json(self.value),
    "placeholder": opt_text_to_json(self.placeholder),
    "disabled": Json(self.disabled),
    "on_submit": self.on_submit
    .map(a => a.to_json_value())
    .unwrap_or(Json::null()),
  }
}

///|
pub fn UiSearch::from_json_value(json : Json) -> Result[UiSearch, String] {
  run_codec(() => {
    let obj = r_obj(json, "UiSearch")
    let id = r_slot_id(obj, "id", "UiSearch")
    let value = r_str(obj, "value", "UiSearch")
    guard single_line(value) else {
      raise CodecErr("UiSearch.value must be single-line")
    }
    {
      id,
      value,
      placeholder: o_text(obj, "placeholder", "UiSearch"),
      disabled: o_bool(obj, "disabled", false, "UiSearch"),
      on_submit: o_decoded(
        obj,
        "on_submit",
        "UiSearch",
        UiAction::from_json_value,
      ),
    }
  })
}

///|
pub fn UiFocus::to_json_value(self : UiFocus) -> Json {
  { "id": Json(self.id), "seq": Json(self.seq.to_double()) }
}

///|
pub fn UiFocus::from_json_value(json : Json) -> Result[UiFocus, String] {
  run_codec(() => {
    let obj = r_obj(json, "UiFocus")
    {
      id: r_slot_id(obj, "id", "UiFocus"),
      seq: r_int_range(
        obj.get("seq"),
        1,
        2147483647,
        "UiFocus.seq",
        required=true,
      ).unwrap_or(1),
    }
  })
}

///|
pub fn UiScrollAnchor::to_wire_string(self : UiScrollAnchor) -> String {
  match self {
    Start => "start"
    Center => "center"
    End => "end"
  }
}

///|
pub fn UiScrollAnchor::from_wire_string(
  s : String,
) -> Result[UiScrollAnchor, String] {
  match s {
    "start" => Ok(Start)
    "center" => Ok(Center)
    "end" => Ok(End)
    _ => Err("Unknown UiScrollAnchor: \{s}")
  }
}

///|
pub fn UiScrollTarget::to_json_value(self : UiScrollTarget) -> Json {
  {
    "id": Json(self.id),
    "anchor": Json(self.anchor.to_wire_string()),
    "animated": Json(self.animated),
    "seq": Json(self.seq.to_double()),
  }
}

///|
pub fn UiScrollTarget::from_json_value(
  json : Json,
) -> Result[UiScrollTarget, String] {
  run_codec(() => {
    let obj = r_obj(json, "UiScrollTarget")
    let anchor = match obj.get("anchor") {
      None | Some(Null) => UiScrollAnchor::Start
      Some(String(s)) => lift(UiScrollAnchor::from_wire_string(s))
      Some(_) => raise CodecErr("invalid UiScrollTarget.anchor")
    }
    {
      id: r_slot_id(obj, "id", "UiScrollTarget"),
      anchor,
      animated: o_bool(obj, "animated", true, "UiScrollTarget"),
      seq: r_int_range(
        obj.get("seq"),
        1,
        2147483647,
        "UiScrollTarget.seq",
        required=true,
      ).unwrap_or(1),
    }
  })
}

///|
pub fn UiKeyModifier::to_wire(self : UiKeyModifier) -> String {
  match self {
    Primary => "primary"
    Shift => "shift"
    Alt => "alt"
  }
}

///|
pub fn UiKeyModifier::from_wire(s : String) -> UiKeyModifier? {
  match s {
    "primary" => Some(Primary)
    "shift" => Some(Shift)
    "alt" => Some(Alt)
    _ => None
  }
}

///|
pub fn UiKeyModifier::to_json_value(self : UiKeyModifier) -> Json {
  Json::string(self.to_wire())
}

///|
pub fn UiKeyModifier::from_json_value(
  json : Json,
) -> Result[UiKeyModifier, String] {
  wire_enum_from_json(json, "UiKeyModifier", UiKeyModifier::from_wire)
}

///|
fn valid_shortcut_key(k : String) -> Bool {
  if k.length() == 1 {
    let ch = k[0]
    return (ch >= 'a' && ch <= 'z') || (ch >= '0' && ch <= '9')
  }
  k is ("enter" | "escape" | "slash" | "backspace" | "tab")
}

///|
pub fn UiShortcut::to_json_value(self : UiShortcut) -> Json {
  {
    "id": Json(self.id),
    "key": Json(self.key),
    "modifiers": Json::array(self.modifiers.map(m => m.to_json_value())),
    "label": opt_text_to_json(self.label),
    "action": self.action.to_json_value(),
    "allow_in_input": Json(self.allow_in_input),
  }
}

///|
pub fn UiShortcut::from_json_value(json : Json) -> Result[UiShortcut, String] {
  run_codec(() => {
    let obj = r_obj(json, "UiShortcut")
    let id = r_slot_id(obj, "id", "UiShortcut")
    let key = r_str(obj, "key", "UiShortcut")
    guard valid_shortcut_key(key) else {
      raise CodecErr("invalid UiShortcut.key")
    }
    let modifiers = r_arr_map(
      obj,
      "modifiers",
      "UiShortcut",
      UiKeyModifier::from_json_value,
      required=false,
    )
    let seen : Map[String, Bool] = Map([])
    for m in modifiers {
      let wire = m.to_wire()
      guard !seen.contains(wire) else {
        raise CodecErr("duplicate UiShortcut.modifiers: " + wire)
      }
      seen[wire] = true
    }
    {
      id,
      key,
      modifiers,
      label: o_text(obj, "label", "UiShortcut"),
      action: r_decoded(obj, "action", "UiShortcut", UiAction::from_json_value),
      allow_in_input: o_bool(obj, "allow_in_input", false, "UiShortcut"),
    }
  })
}

///|
fn decode_shortcuts(raw : Json) -> Result[Array[UiShortcut], String] {
  run_codec(() => {
    let out = r_arr_map(
      { "shortcuts": raw },
      "shortcuts",
      "page",
      UiShortcut::from_json_value,
      max_len=32,
    )
    let seen : Map[String, Bool] = Map([])
    for sc in out {
      guard !seen.contains(sc.id) else {
        raise CodecErr("duplicate shortcut id: " + sc.id)
      }
      seen[sc.id] = true
    }
    out
  })
}
