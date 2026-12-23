///| JSON serialization and deserialization for `UiItem`, `UiSection`, `UiSheet`, and `UiScreen`.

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
        "kind": Json::string("row"),
        "id": Json::string(id),
        "title": title.to_json_value(),
        "subtitle": opt_text_to_json(subtitle),
        "value": opt_text_to_json(value),
        "icon": opt_icon_to_json(icon),
        "tone": tone.to_json_value(),
        "accessory": accessory.to_json_value(),
        "disabled": Json::boolean(disabled),
        "action": match action {
          Some(a) => a.to_json_value()
          None => Json::null()
        },
        "actions": Json::array(actions.map(fn(b) { b.to_json_value() })),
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
        obj["secure"] = Json::boolean(true)
      }
      if keyboard != Default {
        obj["keyboard"] = Json::string(keyboard.to_wire())
      }
      if submit_label != Default {
        obj["submit_label"] = Json::string(submit_label.to_wire())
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
      Json::object({
        "kind": Json::string("toggle"),
        "id": Json::string(id),
        "title": title.to_json_value(),
        "subtitle": opt_text_to_json(subtitle),
        "checked": Json::boolean(checked),
        "action": action.to_json_value(),
      })
    Picker(id~, title~, style~, selected~, options~) =>
      Json::object({
        "kind": Json::string("picker"),
        "id": Json::string(id),
        "title": title.to_json_value(),
        "style": style.to_json_value(),
        "selected": Json::string(selected),
        "options": Json::array(options.map(fn(o) { o.to_json_value() })),
      })
    Slider(id~, title~, value~, min~, max~, step~, label~, disabled~) =>
      Json::object({
        "kind": Json::string("slider"),
        "id": Json::string(id),
        "title": title.to_json_value(),
        "value": Json::number(value),
        "min": Json::number(min),
        "max": Json::number(max),
        "step": Json::number(step),
        "label": opt_text_to_json(label),
        "disabled": Json::boolean(disabled),
      })
    DatePicker(id~, title~, value~, mode~, min~, max~, disabled~) =>
      Json::object({
        "kind": Json::string("date_picker"),
        "id": Json::string(id),
        "title": title.to_json_value(),
        "value": Json::string(value),
        "mode": mode.to_json_value(),
        "min": opt_to_json(min),
        "max": opt_to_json(max),
        "disabled": Json::boolean(disabled),
      })
    Menu(id~, title~, icon~, disabled~, actions~, content~) => {
      let obj : Map[String, Json] = {
        "kind": Json::string("menu"),
        "id": Json::string(id),
        "title": title.to_json_value(),
        "icon": opt_icon_to_json(icon),
        "disabled": Json::boolean(disabled),
        "actions": Json::array(actions.map(fn(b) { b.to_json_value() })),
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
      Json::object({
        "kind": Json::string("search_picker"),
        "id": Json::string(id),
        "title": title.to_json_value(),
        "selected": opt_to_json(selected),
        "placeholder": opt_text_to_json(placeholder),
        "clearable": Json::boolean(clearable),
        "disabled": Json::boolean(disabled),
        "options": Json::array(options.map(c => c.to_json_value())),
      })
    Table(id~, title~, columns~, rows~, sort~, striped~) => {
      let obj : Map[String, Json] = {
        "kind": Json::string("table"),
        "id": Json::string(id),
        "title": title.to_json_value(),
        "columns": Json::array(columns.map(c => c.to_json_value())),
        "rows": Json::array(rows.map(r => r.to_json_value())),
      }
      if sort is Some(s) {
        obj["sort"] = s.to_json_value()
      }
      if striped {
        obj["striped"] = Json::boolean(true)
      }
      Json::object(obj)
    }
    Banner(b) =>
      Json::object({
        "kind": Json::string("banner"),
        "banner": b.to_json_value(),
      })
    Progress(p) => p.to_json_value()
    Graphic(g) => { "kind": "graphic", "graphic": g.to_json_value() }
    Button(b) =>
      Json::object({
        "kind": Json::string("button"),
        "button": b.to_json_value(),
      })
    Divider => Json::object({ "kind": Json::string("divider") })
  }
}

///|
fn req_finite_number(
  obj : Map[String, Json],
  key : String,
  ctx : String,
) -> Result[Double, String] {
  match obj.get(key) {
    Some(Number(n, ..)) if n.is_finite() => Ok(n)
    Some(_) => Err("expected finite number for " + ctx + "." + key)
    None => Err("missing " + ctx + "." + key)
  }
}

///|
fn read_buttons(
  obj : Map[String, Json],
  key : String,
  ctx : String,
  required~ : Bool,
) -> Result[Array[UiButton], String] {
  let buttons : Array[UiButton] = []
  match obj.get(key) {
    None | Some(Null) if !required => Ok(buttons)
    Some(Array(arr)) => {
      for idx, raw in arr {
        match UiButton::from_json_value(raw) {
          Ok(b) => buttons.push(b)
          Err(e) =>
            return Err(ctx + "." + key + "[" + idx.to_string() + "]: " + e)
        }
      }
      Ok(buttons)
    }
    _ => Err("expected array for " + ctx + "." + key)
  }
}

///|
pub fn UiItem::from_json_value(json : Json) -> Result[UiItem, String] {
  let obj = match req_obj(json, "UiItem") {
    Ok(m) => m
    Err(e) => return Err(e)
  }
  let kind = match req_str(obj, "kind", "UiItem") {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  match kind {
    "row" => {
      let id = match req_str(obj, "id", "UiItem") {
        Ok(s) => s
        Err(e) => return Err(e)
      }
      let title = match obj.get("title") {
        Some(raw) =>
          match UiText::from_json_value(raw) {
            Ok(t) => t
            Err(e) => return Err("UiItem.title: " + e)
          }
        None => return Err("missing UiItem.title")
      }
      let subtitle = match opt_text(obj, "subtitle", "UiItem") {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      let value = match opt_text(obj, "value", "UiItem") {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      let icon = match opt_icon(obj, "icon", "UiItem") {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      let tone = match obj.get("tone") {
        None | Some(Null) => UiTone::Default
        Some(raw) =>
          match UiTone::from_json_value(raw) {
            Ok(t) => t
            Err(e) => return Err("UiItem.tone: " + e)
          }
      }
      let accessory = match obj.get("accessory") {
        None | Some(Null) => UiAccessory::Empty
        Some(raw) =>
          match UiAccessory::from_json_value(raw) {
            Ok(a) => a
            Err(e) => return Err("UiItem.accessory: " + e)
          }
      }
      let disabled = match opt_bool(obj, "disabled", false, "UiItem") {
        Ok(b) => b
        Err(e) => return Err(e)
      }
      let action = match obj.get("action") {
        None | Some(Null) => None
        Some(raw) =>
          match UiAction::from_json_value(raw) {
            Ok(a) => Some(a)
            Err(e) => return Err("UiItem.action: " + e)
          }
      }
      let actions = match
        read_buttons(obj, "actions", "UiItem", required=false) {
        Ok(list) => list
        Err(e) => return Err(e)
      }
      let content = match obj.get("content") {
        None | Some(Null) => None
        Some(raw) =>
          match UiSlot::from_json_value(raw) {
            Ok(slot) => Some(slot)
            Err(e) => return Err("UiItem.content: " + e)
          }
      }
      Ok(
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
        ),
      )
    }
    "text_field" | "text_area" => {
      guard json
        is { "id": String(id), "title": raw, "value": String(value), .. } else {
        return Err("invalid UiItem." + kind)
      }
      let disabled = match req_bool(obj, "disabled", "UiItem") {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      let title = match UiText::from_json_value(raw) {
        Ok(t) => t
        Err(e) => return Err("UiItem.title: " + e)
      }
      let placeholder = match opt_text(obj, "placeholder", "UiItem") {
        Ok(t) => t
        Err(e) => return Err(e)
      }
      let error = match opt_text(obj, "error", "UiItem") {
        Ok(t) => t
        Err(e) => return Err(e)
      }
      if kind == "text_area" {
        guard row_number(obj.get("min_lines").unwrap_or(0), 1, 64)
          is Some(min_lines) &&
          row_number(obj.get("max_lines").unwrap_or(0), 2, 64)
          is Some(max_lines) &&
          max_lines >= min_lines &&
          !value.contains("\r") else {
          return Err("invalid UiItem.text_area")
        }
        Ok(
          TextArea(
            id~,
            title~,
            value~,
            placeholder~,
            disabled~,
            min_lines~,
            max_lines~,
            error~,
          ),
        )
      } else {
        let secure = match opt_bool(obj, "secure", false, "UiItem") {
          Ok(b) => b
          Err(e) => return Err(e)
        }
        let keyboard : UiKeyboard = match obj.get("keyboard") {
          None | Some(Null) => Default
          Some(String(s)) =>
            match UiKeyboard::from_wire(s) {
              Some(k) => k
              None => return Err("unknown UiItem.keyboard: " + s)
            }
          Some(_) => return Err("expected string for UiItem.keyboard")
        }
        let submit_label : UiSubmitLabel = match obj.get("submit_label") {
          None | Some(Null) => Default
          Some(String(s)) =>
            match UiSubmitLabel::from_wire(s) {
              Some(k) => k
              None => return Err("unknown UiItem.submit_label: " + s)
            }
          Some(_) => return Err("expected string for UiItem.submit_label")
        }
        let on_submit = match obj.get("on_submit") {
          None | Some(Null) => None
          Some(raw) =>
            match UiAction::from_json_value(raw) {
              Ok(a) => Some(a)
              Err(e) => return Err("UiItem.on_submit: " + e)
            }
        }
        Ok(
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
          ),
        )
      }
    }
    "toggle" => {
      let id = match req_str(obj, "id", "UiItem") {
        Ok(s) => s
        Err(e) => return Err(e)
      }
      let title = match obj.get("title") {
        Some(raw) =>
          match UiText::from_json_value(raw) {
            Ok(t) => t
            Err(e) => return Err("UiItem.title: " + e)
          }
        None => return Err("missing UiItem.title")
      }
      let subtitle = match opt_text(obj, "subtitle", "UiItem") {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      let checked = match req_bool(obj, "checked", "UiItem") {
        Ok(b) => b
        Err(e) => return Err(e)
      }
      let action = match obj.get("action") {
        Some(raw) =>
          match UiAction::from_json_value(raw) {
            Ok(a) => a
            Err(e) => return Err("UiItem.action: " + e)
          }
        None => return Err("missing UiItem.action")
      }
      Ok(Toggle(id~, title~, subtitle~, checked~, action~))
    }
    "picker" => {
      let id = match req_str(obj, "id", "UiItem") {
        Ok(s) => s
        Err(e) => return Err(e)
      }
      let title = match obj.get("title") {
        Some(raw) =>
          match UiText::from_json_value(raw) {
            Ok(t) => t
            Err(e) => return Err("UiItem.title: " + e)
          }
        None => return Err("missing UiItem.title")
      }
      let style = match obj.get("style") {
        Some(raw) =>
          match UiPickerStyle::from_json_value(raw) {
            Ok(s) => s
            Err(e) => return Err("UiItem.style: " + e)
          }
        None => return Err("missing UiItem.style")
      }
      let selected = match req_str(obj, "selected", "UiItem") {
        Ok(s) => s
        Err(e) => return Err(e)
      }
      let options : Array[UiOption] = []
      match obj.get("options") {
        Some(Array(arr)) =>
          for idx, raw in arr {
            match UiOption::from_json_value(raw) {
              Ok(o) => options.push(o)
              Err(e) =>
                return Err("UiItem.options[" + idx.to_string() + "]: " + e)
            }
          }
        _ => return Err("expected array for UiItem.options")
      }
      Ok(Picker(id~, title~, style~, selected~, options~))
    }
    "slider" => {
      let id = match req_str(obj, "id", "UiItem") {
        Ok(s) => s
        Err(e) => return Err(e)
      }
      let title = match obj.get("title") {
        Some(raw) =>
          match UiText::from_json_value(raw) {
            Ok(t) => t
            Err(e) => return Err("UiItem.title: " + e)
          }
        None => return Err("missing UiItem.title")
      }
      let value = match req_finite_number(obj, "value", "UiItem") {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      let min = match req_finite_number(obj, "min", "UiItem") {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      let max = match req_finite_number(obj, "max", "UiItem") {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      let step = match req_finite_number(obj, "step", "UiItem") {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      let label = match opt_text(obj, "label", "UiItem") {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      let disabled = match opt_bool(obj, "disabled", false, "UiItem") {
        Ok(b) => b
        Err(e) => return Err(e)
      }
      Ok(Slider(id~, title~, value~, min~, max~, step~, label~, disabled~))
    }
    "date_picker" => {
      let id = match req_str(obj, "id", "UiItem") {
        Ok(s) => s
        Err(e) => return Err(e)
      }
      let title = match obj.get("title") {
        Some(raw) =>
          match UiText::from_json_value(raw) {
            Ok(t) => t
            Err(e) => return Err("UiItem.title: " + e)
          }
        None => return Err("missing UiItem.title")
      }
      let value = match req_str(obj, "value", "UiItem") {
        Ok(s) => s
        Err(e) => return Err(e)
      }
      let mode = match obj.get("mode") {
        Some(raw) =>
          match UiDateMode::from_json_value(raw) {
            Ok(m) => m
            Err(e) => return Err("UiItem.mode: " + e)
          }
        None => return Err("missing UiItem.mode")
      }
      let min = match opt_str(obj, "min", "UiItem") {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      let max = match opt_str(obj, "max", "UiItem") {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      let disabled = match opt_bool(obj, "disabled", false, "UiItem") {
        Ok(b) => b
        Err(e) => return Err(e)
      }
      Ok(DatePicker(id~, title~, value~, mode~, min~, max~, disabled~))
    }
    "menu" => {
      let id = match req_str(obj, "id", "UiItem") {
        Ok(s) => s
        Err(e) => return Err(e)
      }
      let title = match obj.get("title") {
        Some(raw) =>
          match UiText::from_json_value(raw) {
            Ok(t) => t
            Err(e) => return Err("UiItem.title: " + e)
          }
        None => return Err("missing UiItem.title")
      }
      let icon = match opt_icon(obj, "icon", "UiItem") {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      let disabled = match opt_bool(obj, "disabled", false, "UiItem") {
        Ok(b) => b
        Err(e) => return Err(e)
      }
      let actions = match
        read_buttons(obj, "actions", "UiItem", required=true) {
        Ok(list) => list
        Err(e) => return Err(e)
      }
      let content = match obj.get("content") {
        None | Some(Null) => None
        Some(raw) =>
          match UiSlot::from_json_value(raw) {
            Ok(slot) => Some(slot)
            Err(e) => return Err("UiItem.content: " + e)
          }
      }
      Ok(Menu(id~, title~, icon~, disabled~, actions~, content~))
    }
    "search_picker" => {
      let id = match req_str(obj, "id", "UiItem") {
        Ok(s) => s
        Err(e) => return Err(e)
      }
      let title = match obj.get("title") {
        Some(raw) =>
          match UiText::from_json_value(raw) {
            Ok(t) => t
            Err(e) => return Err("UiItem.title: " + e)
          }
        None => return Err("missing UiItem.title")
      }
      let selected = match opt_str(obj, "selected", "UiItem") {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      let placeholder = match opt_text(obj, "placeholder", "UiItem") {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      let clearable = match opt_bool(obj, "clearable", false, "UiItem") {
        Ok(b) => b
        Err(e) => return Err(e)
      }
      let disabled = match opt_bool(obj, "disabled", false, "UiItem") {
        Ok(b) => b
        Err(e) => return Err(e)
      }
      let options : Array[UiChoice] = []
      match obj.get("options") {
        Some(Array(arr)) => {
          guard arr.length() <= search_picker_max_options else {
            return Err("too many UiItem.options")
          }
          for idx, raw in arr {
            match UiChoice::from_json_value(raw) {
              Ok(c) => options.push(c)
              Err(e) =>
                return Err("UiItem.options[" + idx.to_string() + "]: " + e)
            }
          }
        }
        _ => return Err("expected array for UiItem.options")
      }
      Ok(
        SearchPicker(
          id~,
          title~,
          selected~,
          options~,
          placeholder~,
          clearable~,
          disabled~,
        ),
      )
    }
    "table" => {
      let id = match req_str(obj, "id", "UiItem") {
        Ok(s) => s
        Err(e) => return Err(e)
      }
      let title = match obj.get("title") {
        Some(raw) =>
          match UiText::from_json_value(raw) {
            Ok(t) => t
            Err(e) => return Err("UiItem.title: " + e)
          }
        None => return Err("missing UiItem.title")
      }
      let columns : Array[UiTableColumn] = []
      match obj.get("columns") {
        Some(Array(arr)) => {
          guard arr.length() >= 1 && arr.length() <= table_max_columns else {
            return Err("invalid UiItem.columns count")
          }
          for idx, raw in arr {
            match UiTableColumn::from_json_value(raw) {
              Ok(c) => columns.push(c)
              Err(e) =>
                return Err("UiItem.columns[" + idx.to_string() + "]: " + e)
            }
          }
        }
        _ => return Err("expected array for UiItem.columns")
      }
      let rows : Array[UiTableRow] = []
      match obj.get("rows") {
        Some(Array(arr)) => {
          guard arr.length() <= table_max_rows else {
            return Err("too many UiItem.rows")
          }
          for idx, raw in arr {
            match UiTableRow::from_json_value(raw) {
              Ok(r) => rows.push(r)
              Err(e) => return Err("UiItem.rows[" + idx.to_string() + "]: " + e)
            }
          }
        }
        _ => return Err("expected array for UiItem.rows")
      }
      let sort = match obj.get("sort") {
        None | Some(Null) => None
        Some(raw) =>
          match UiTableSort::from_json_value(raw) {
            Ok(s) => Some(s)
            Err(e) => return Err("UiItem.sort: " + e)
          }
      }
      let striped = match opt_bool(obj, "striped", false, "UiItem") {
        Ok(b) => b
        Err(e) => return Err(e)
      }
      guard id.trim() != "" else { return Err("empty table identifier") }
      let errors = []
      audit_table_shape(title, columns, rows, sort, "UiItem.table", errors)
      guard errors.is_empty() else { return Err(errors[0]) }
      Ok(Table(id~, title~, columns~, rows~, sort~, striped~))
    }
    "banner" =>
      match obj.get("banner") {
        Some(raw) =>
          match UiBanner::from_json_value(raw) {
            Ok(b) => Ok(Banner(b))
            Err(e) => Err("UiItem.banner: " + e)
          }
        None => Err("missing UiItem.banner")
      }
    "progress" => UiProgress::read(json).map(p => Progress(p))
    "graphic" => UiGraphic::read(json)
    "button" =>
      match obj.get("button") {
        Some(raw) =>
          match UiButton::from_json_value(raw) {
            Ok(b) => Ok(Button(b))
            Err(e) => Err("UiItem.button: " + e)
          }
        None => Err("missing UiItem.button")
      }
    "divider" => Ok(Divider)
    _ => Err("unknown UiItem.kind: " + kind)
  }
}

///|
pub fn UiSection::to_json_value(self : UiSection) -> Json {
  let obj : Map[String, Json] = {
    "id": Json::string(self.id),
    "header": opt_text_to_json(self.header),
    "footer": opt_text_to_json(self.footer),
    "items": Json::array(
      self.items.map(i => {
        let value = i.to_json_value()
        if i is Button(b) &&
          self.button_styles.get(b.id) is Some(style) &&
          value is { "button": Object(button), .. } {
          button["appearance"] = Json(style.looks.variants)
        }
        value
      }),
    ),
  }
  if self.sticky_header {
    obj["sticky_header"] = Json::boolean(true)
  }
  if self.reorderable {
    obj["reorderable"] = Json::boolean(true)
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
  let obj : Map[String, Json] = {
    "spacing": Json::number(self.spacing.to_double()),
  }
  if self.columns is Some(c) {
    obj["columns"] = Json::number(c.to_double())
  }
  if self.min_width is Some(w) {
    obj["min_width"] = Json::number(w.to_double())
  }
  Json::object(obj)
}

///|
pub fn UiGridLayout::from_json_value(
  json : Json,
) -> Result[UiGridLayout, String] {
  let obj = match req_obj(json, "UiGridLayout") {
    Ok(m) => m
    Err(e) => return Err(e)
  }
  let columns : Int? = match obj.get("columns") {
    None | Some(Null) => None
    Some(Number(n, ..)) =>
      if n.is_nan() || n.is_inf() || n.floor() != n {
        return Err("expected integer for UiGridLayout.columns")
      } else {
        let v = n.to_int()
        if v < 1 || v > 12 {
          return Err("UiGridLayout.columns out of range (1..12)")
        }
        Some(v)
      }
    _ => return Err("expected integer for UiGridLayout.columns")
  }
  let min_width : Int? = match obj.get("min_width") {
    None | Some(Null) => None
    Some(Number(n, ..)) =>
      if n.is_nan() || n.is_inf() || n.floor() != n {
        return Err("expected integer for UiGridLayout.min_width")
      } else {
        let v = n.to_int()
        if v < 40 || v > 1200 {
          return Err("UiGridLayout.min_width out of range (40..1200)")
        }
        Some(v)
      }
    _ => return Err("expected integer for UiGridLayout.min_width")
  }
  if columns is None && min_width is None {
    return Err("UiGridLayout requires columns or min_width")
  }
  let spacing = match obj.get("spacing") {
    None | Some(Null) => 12
    Some(Number(n, ..)) =>
      if n.is_nan() || n.is_inf() || n.floor() != n {
        return Err("expected integer for UiGridLayout.spacing")
      } else {
        let v = n.to_int()
        if v < 0 || v > 64 {
          return Err("UiGridLayout.spacing out of range (0..64)")
        }
        v
      }
    _ => return Err("expected integer for UiGridLayout.spacing")
  }
  Ok({ columns, min_width, spacing })
}

///|
pub fn UiSection::from_json_value(json : Json) -> Result[UiSection, String] {
  let obj = match req_obj(json, "UiSection") {
    Ok(m) => m
    Err(e) => return Err(e)
  }
  let id = match req_str(obj, "id", "UiSection") {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let header = match opt_text(obj, "header", "UiSection") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let footer = match opt_text(obj, "footer", "UiSection") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let items : Array[UiItem] = []
  let button_styles = Map([])
  match obj.get("items") {
    Some(Array(arr)) =>
      for idx, raw in arr {
        match UiItem::from_json_value(raw) {
          Ok(item) => {
            if item is Button(b) &&
              raw is { "button": { "appearance": appearance, .. }, .. } {
              guard read_button_style(appearance) is Some(style) else {
                return Err("invalid button appearance")
              }
              button_styles[b.id] = style
            }
            items.push(item)
          }
          Err(e) => return Err("UiSection.items[" + idx.to_string() + "]: " + e)
        }
      }
    _ => return Err("expected array for UiSection.items")
  }
  let composition = match obj.get("composition") {
    None | Some(Null) => None
    Some(raw) => {
      let tree = match read_tree(raw) {
        Ok(t) => t
        Err(e) => return Err("UiSection.composition: " + e)
      }
      guard tree.valid(items) else {
        return Err("UiSection.composition: invalid section composition")
      }
      Some(tree)
    }
  }
  let sticky_header = match opt_bool(obj, "sticky_header", false, "UiSection") {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  let reorderable = match opt_bool(obj, "reorderable", false, "UiSection") {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  let grid = match obj.get("grid") {
    None | Some(Null) => None
    Some(raw) =>
      match UiGridLayout::from_json_value(raw) {
        Ok(g) => Some(g)
        Err(e) => return Err("UiSection.grid: " + e)
      }
  }
  Ok({
    id,
    header,
    footer,
    items,
    sticky_header,
    reorderable,
    grid,
    composition,
    button_styles,
  })
}

///|
pub fn UiSheet::to_json_value(self : UiSheet) -> Json {
  Json::object({
    "id": Json::string(self.id),
    "title": self.title.to_json_value(),
    "sections": Json::array(self.sections.map(fn(s) { s.to_json_value() })),
  })
}

///|
pub fn UiSheet::from_json_value(json : Json) -> Result[UiSheet, String] {
  let obj = match req_obj(json, "UiSheet") {
    Ok(m) => m
    Err(e) => return Err(e)
  }
  let id = match req_str(obj, "id", "UiSheet") {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let title = match obj.get("title") {
    Some(raw) =>
      match UiText::from_json_value(raw) {
        Ok(t) => t
        Err(e) => return Err("UiSheet.title: " + e)
      }
    None => return Err("missing UiSheet.title")
  }
  let sections : Array[UiSection] = []
  match obj.get("sections") {
    Some(Array(arr)) =>
      for idx, raw in arr {
        match UiSection::from_json_value(raw) {
          Ok(sec) => sections.push(sec)
          Err(e) =>
            return Err("UiSheet.sections[" + idx.to_string() + "]: " + e)
        }
      }
    _ => return Err("expected array for UiSheet.sections")
  }
  Ok({ id, title, sections, })
}

///|
pub fn UiScreen::to_json_value(self : UiScreen) -> Json {
  Json::object({
    "id": Json::string(self.id),
    "title": self.title.to_json_value(),
    "title_mode": self.title_mode.to_json_value(),
    "sections": Json::array(self.sections.map(fn(s) { s.to_json_value() })),
    "sheets": Json::array(self.sheets.map(fn(s) { s.to_json_value() })),
  })
}

///|
pub fn UiScreen::from_json_value(json : Json) -> Result[UiScreen, String] {
  let obj = match req_obj(json, "UiScreen") {
    Ok(m) => m
    Err(e) => return Err(e)
  }
  let id = match req_str(obj, "id", "UiScreen") {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let title = match obj.get("title") {
    Some(raw) =>
      match UiText::from_json_value(raw) {
        Ok(t) => t
        Err(e) => return Err("UiScreen.title: " + e)
      }
    None => return Err("missing UiScreen.title")
  }
  let title_mode = match obj.get("title_mode") {
    None | Some(Null) => UiTitleMode::Large
    Some(raw) =>
      match UiTitleMode::from_json_value(raw) {
        Ok(m) => m
        Err(e) => return Err("UiScreen.title_mode: " + e)
      }
  }
  let sections : Array[UiSection] = []
  match obj.get("sections") {
    Some(Array(arr)) =>
      for idx, raw in arr {
        match UiSection::from_json_value(raw) {
          Ok(sec) => sections.push(sec)
          Err(e) =>
            return Err("UiScreen.sections[" + idx.to_string() + "]: " + e)
        }
      }
    _ => return Err("expected array for UiScreen.sections")
  }
  let sheets : Array[UiSheet] = []
  match obj.get("sheets") {
    None | Some(Null) => ()
    Some(Array(arr)) =>
      for idx, raw in arr {
        match UiSheet::from_json_value(raw) {
          Ok(sh) => sheets.push(sh)
          Err(e) => return Err("UiScreen.sheets[" + idx.to_string() + "]: " + e)
        }
      }
    Some(_) => return Err("expected array for UiScreen.sheets")
  }
  Ok({ id, title, title_mode, sections, sheets, })
}

///|
pub fn UiToast::to_json_value(self : UiToast) -> Json {
  Json::object({
    "id": Json::string(self.id),
    "message": self.message.to_json_value(),
    "tone": self.tone.to_json_value(),
    "duration_ms": Json::number(self.duration_ms.to_double()),
    "action": match self.action {
      Some(btn) => btn.to_json_value()
      None => Json::null()
    },
    "on_dismiss": match self.on_dismiss {
      Some(act) => act.to_json_value()
      None => Json::null()
    },
  })
}

///|
pub fn UiToast::from_json_value(json : Json) -> Result[UiToast, String] {
  let obj = match req_obj(json, "UiToast") {
    Ok(m) => m
    Err(e) => return Err(e)
  }
  let id = match req_str(obj, "id", "UiToast") {
    Ok(s) => {
      guard !s.is_empty() else { return Err("UiToast.id cannot be empty") }
      s
    }
    Err(e) => return Err(e)
  }
  let message = match obj.get("message") {
    Some(raw) =>
      match UiText::from_json_value(raw) {
        Ok(t) => t
        Err(e) => return Err("UiToast.message: " + e)
      }
    None => return Err("missing UiToast.message")
  }
  let tone = match obj.get("tone") {
    None | Some(Null) => UiTone::Default
    Some(raw) =>
      match UiTone::from_json_value(raw) {
        Ok(t) => t
        Err(e) => return Err("UiToast.tone: " + e)
      }
  }
  let duration_ms : Int32 = match obj.get("duration_ms") {
    None | Some(Null) => 3000
    Some(Number(n, ..)) if n >= 0.0 &&
      n <= 15000.0 &&
      n.to_int().to_double() == n => n.to_int()
    Some(_) => return Err("invalid UiToast.duration_ms")
  }
  let action = match obj.get("action") {
    None | Some(Null) => None
    Some(raw) =>
      match UiButton::from_json_value(raw) {
        Ok(btn) => Some(btn)
        Err(e) => return Err("UiToast.action: " + e)
      }
  }
  let on_dismiss = match obj.get("on_dismiss") {
    None | Some(Null) => None
    Some(raw) =>
      match UiAction::from_json_value(raw) {
        Ok(act) => Some(act)
        Err(e) => return Err("UiToast.on_dismiss: " + e)
      }
  }
  Ok({ id, message, tone, duration_ms, action, on_dismiss, })
}

///|
pub fn UiSearch::to_json_value(self : UiSearch) -> Json {
  Json::object({
    "id": Json::string(self.id),
    "value": Json::string(self.value),
    "placeholder": opt_text_to_json(self.placeholder),
    "disabled": Json::boolean(self.disabled),
    "on_submit": match self.on_submit {
      Some(act) => act.to_json_value()
      None => Json::null()
    },
  })
}

///|
pub fn UiSearch::from_json_value(json : Json) -> Result[UiSearch, String] {
  let obj = match req_obj(json, "UiSearch") {
    Ok(m) => m
    Err(e) => return Err(e)
  }
  let id = match req_str(obj, "id", "UiSearch") {
    Ok(s) => {
      guard !s.is_empty() && !s.has_prefix("$") && !s.contains(".$") else {
        return Err("invalid UiSearch.id")
      }
      s
    }
    Err(e) => return Err(e)
  }
  let value = match req_str(obj, "value", "UiSearch") {
    Ok(s) => {
      guard single_line(s) else {
        return Err("UiSearch.value must be single-line")
      }
      s
    }
    Err(e) => return Err(e)
  }
  let placeholder = match opt_text(obj, "placeholder", "UiSearch") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let disabled = match opt_bool(obj, "disabled", false, "UiSearch") {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  let on_submit = match obj.get("on_submit") {
    None | Some(Null) => None
    Some(raw) =>
      match UiAction::from_json_value(raw) {
        Ok(act) => Some(act)
        Err(e) => return Err("UiSearch.on_submit: " + e)
      }
  }
  Ok({ id, value, placeholder, disabled, on_submit, })
}

///|
pub fn UiFocus::to_json_value(self : UiFocus) -> Json {
  Json::object({
    "id": Json::string(self.id),
    "seq": Json::number(self.seq.to_double()),
  })
}

///|
pub fn UiFocus::from_json_value(json : Json) -> Result[UiFocus, String] {
  let obj = match req_obj(json, "UiFocus") {
    Ok(m) => m
    Err(e) => return Err(e)
  }
  let id = match req_str(obj, "id", "UiFocus") {
    Ok(s) => {
      guard !s.is_empty() && !s.has_prefix("$") && !s.contains(".$") else {
        return Err("invalid UiFocus.id")
      }
      s
    }
    Err(e) => return Err(e)
  }
  let seq : Int32 = match obj.get("seq") {
    Some(Number(n, ..)) if n >= 1.0 &&
      n <= 2147483647.0 &&
      n.to_int().to_double() == n => n.to_int()
    Some(_) => return Err("invalid UiFocus.seq")
    None => return Err("missing UiFocus.seq")
  }
  Ok({ id, seq, })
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
pub fn UiScrollAnchor::from_wire_string(s : String) -> Result[UiScrollAnchor, String] {
  match s {
    "start" => Ok(Start)
    "center" => Ok(Center)
    "end" => Ok(End)
    _ => Err("Unknown UiScrollAnchor: \{s}")
  }
}

///|
pub fn UiScrollTarget::to_json_value(self : UiScrollTarget) -> Json {
  Json::object({
    "id": Json::string(self.id),
    "anchor": Json::string(self.anchor.to_wire_string()),
    "animated": Json::boolean(self.animated),
    "seq": Json::number(self.seq.to_double()),
  })
}

///|
pub fn UiScrollTarget::from_json_value(json : Json) -> Result[UiScrollTarget, String] {
  let obj = match req_obj(json, "UiScrollTarget") {
    Ok(m) => m
    Err(e) => return Err(e)
  }
  let id = match req_str(obj, "id", "UiScrollTarget") {
    Ok(s) => {
      guard !s.is_empty() && !s.has_prefix("$") && !s.contains(".$") else {
        return Err("invalid UiScrollTarget.id")
      }
      s
    }
    Err(e) => return Err(e)
  }
  let anchor = match obj.get("anchor") {
    None | Some(Null) => UiScrollAnchor::Start
    Some(String(s)) =>
      match UiScrollAnchor::from_wire_string(s) {
        Ok(a) => a
        Err(e) => return Err(e)
      }
    Some(_) => return Err("invalid UiScrollTarget.anchor")
  }
  let animated = match obj.get("animated") {
    None | Some(Null) => true
    Some(True) => true
    Some(False) => false
    Some(_) => return Err("invalid UiScrollTarget.animated")
  }
  let seq : Int32 = match obj.get("seq") {
    Some(Number(n, ..)) if n >= 1.0 &&
      n <= 2147483647.0 &&
      n.to_int().to_double() == n => n.to_int()
    Some(_) => return Err("invalid UiScrollTarget.seq")
    None => return Err("missing UiScrollTarget.seq")
  }
  Ok({ id, anchor, animated, seq })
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
  match json {
    String(s) =>
      match UiKeyModifier::from_wire(s) {
        Some(v) => Ok(v)
        None => Err("invalid shortcut modifier: " + s)
      }
    _ => Err("expected string for UiKeyModifier")
  }
}

///|
fn valid_shortcut_key(k : String) -> Bool {
  if k.length() == 1 {
    let ch = k[0]
    return (ch >= 'a' && ch <= 'z') || (ch >= '0' && ch <= '9')
  }
  k == "enter" ||
  k == "escape" ||
  k == "slash" ||
  k == "backspace" ||
  k == "tab"
}

///|
pub fn UiShortcut::to_json_value(self : UiShortcut) -> Json {
  Json::object({
    "id": Json::string(self.id),
    "key": Json::string(self.key),
    "modifiers": Json::array(self.modifiers.map(m => m.to_json_value())),
    "label": opt_text_to_json(self.label),
    "action": self.action.to_json_value(),
    "allow_in_input": Json::boolean(self.allow_in_input),
  })
}

///|
pub fn UiShortcut::from_json_value(json : Json) -> Result[UiShortcut, String] {
  let obj = match req_obj(json, "UiShortcut") {
    Ok(m) => m
    Err(e) => return Err(e)
  }
  let id = match req_str(obj, "id", "UiShortcut") {
    Ok(s) => {
      guard !s.is_empty() && !s.has_prefix("$") && !s.contains(".$") else {
        return Err("invalid UiShortcut.id")
      }
      s
    }
    Err(e) => return Err(e)
  }
  let key = match req_str(obj, "key", "UiShortcut") {
    Ok(s) => {
      guard valid_shortcut_key(s) else { return Err("invalid UiShortcut.key") }
      s
    }
    Err(e) => return Err(e)
  }
  let modifiers : Array[UiKeyModifier] = []
  let seen_mods : Map[String, Bool] = Map([])
  match obj.get("modifiers") {
    None | Some(Null) => ()
    Some(Array(arr)) =>
      for idx, raw in arr {
        match UiKeyModifier::from_json_value(raw) {
          Ok(m) => {
            let wire = m.to_wire()
            guard !seen_mods.contains(wire) else {
              return Err("duplicate UiShortcut.modifiers: " + wire)
            }
            seen_mods[wire] = true
            modifiers.push(m)
          }
          Err(e) =>
            return Err("UiShortcut.modifiers[" + idx.to_string() + "]: " + e)
        }
      }
    Some(_) => return Err("expected array for UiShortcut.modifiers")
  }
  let label = match opt_text(obj, "label", "UiShortcut") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let action = match obj.get("action") {
    Some(raw) =>
      match UiAction::from_json_value(raw) {
        Ok(act) => act
        Err(e) => return Err("UiShortcut.action: " + e)
      }
    None => return Err("missing UiShortcut.action")
  }
  let allow_in_input = match
    opt_bool(obj, "allow_in_input", false, "UiShortcut") {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  Ok({ id, key, modifiers, label, action, allow_in_input, })
}

///|
fn decode_shortcuts(raw : Json) -> Result[Array[UiShortcut], String] {
  guard raw is Array(arr) else {
    return Err("expected array for page shortcuts")
  }
  guard arr.length() <= 32 else { return Err("too many page shortcuts") }
  let out : Array[UiShortcut] = []
  let seen : Map[String, Bool] = Map([])
  for idx, item in arr {
    match UiShortcut::from_json_value(item) {
      Ok(sc) => {
        guard !seen.contains(sc.id) else {
          return Err("duplicate shortcut id: " + sc.id)
        }
        seen[sc.id] = true
        out.push(sc)
      }
      Err(e) => return Err("shortcuts[" + idx.to_string() + "]: " + e)
    }
  }
  Ok(out)
}
