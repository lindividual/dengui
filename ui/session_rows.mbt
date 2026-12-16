///|
/// Check a paged action before projecting its event as a row reference.
/// Destructive rows require an explicit destructive confirmation.
///
/// ```mbt check
/// test {
///   let action = @ui.ui_event(1)
///   assert_true(action.paged_event(Default) is Ok(_))
///   assert_true(action.paged_event(Destructive) is Err(_))
/// }
/// ```
pub fn UiAction::paged_event(
  self : UiAction,
  tone : UiTone,
) -> Result[Json, String] {
  guard self.open_sheet is None &&
    !self.dismiss_sheet &&
    self.event_json is Some(event) &&
    event != Json::null() else {
    return Err("paged action needs an event without navigation")
  }
  if tone == Destructive && !(self.confirm is Some({ destructive: true, .. })) {
    return Err("destructive row needs destructive confirmation")
  }
  if self.confirm is Some(c) &&
    (text_is_empty(c.title) || text_is_empty(c.confirm_label)) {
    return Err("confirmation needs a title and an explicit label")
  }
  Ok(event)
}

///|
// A batch query and a single activation must agree on the exact row
// reference. Never pass the source's raw JSON to an inspecting agent.
fn checked_row(
  raw : Json,
  key : String,
  index : Int32,
  generation : Int32,
) -> UiItem? {
  guard UiItem::from_json_value(raw) is Ok(item) else { return None }
  match item {
    Row(id~, action=None, actions=[], ..) if id != "" => Some(item)
    Row(id~, action=Some(action), actions=[], tone~, ..) if id != "" &&
      action.paged_event(tone) ==
      Ok(
        Json::object({
          "$dengui_row": Json::object({
            "key": Json(key),
            "index": Json(index),
            "generation": Json(generation),
            "id": Json(id),
          }),
        }),
      ) => Some(item)
    _ => None
  }
}

///|
fn row_number(raw : Json, min : Int32, max : Int32) -> Int32? {
  guard raw is Number(n, ..) &&
    n >= min.to_double() &&
    n <= max.to_double() &&
    n.to_int().to_double() == n else {
    return None
  }
  Some(n.to_int())
}

///|
fn UiSession::row_page(
  self : UiSession,
  input : Map[String, Json],
  read : ((String, Int32, Int32, Int32?) -> Result[Json, String])?,
  actions~ : Bool = false,
) -> Result[Json, String] {
  guard self.active_source(key?=input.get("key")) is Some(key) &&
    read is Some(load) else {
    return Err("no active row source")
  }
  let before = self.revision
  if (input.get("key") is Some(k) && k != Json(key)) ||
    (input.get("rev") is Some(r) && r != Json(before.to_double())) {
    return Err("stale row source or UI revision")
  }
  guard row_number(input.get("offset").unwrap_or(0), 0, 2147483647)
    is Some(offset) &&
    row_number(input.get("limit").unwrap_or(20), 1, 100) is Some(limit) else {
    return Err("invalid row range")
  }
  let expected = match input.get("generation") {
    None => None
    Some(v) => {
      guard row_number(v, 1, 2147483647) is Some(g) else {
        return Err("invalid row generation")
      }
      Some(g)
    }
  }
  let raw = match load(key, offset, limit, expected) {
    Ok(data) => data
    Err(message) => return Err(message)
  }
  guard self.revision == before else {
    return Err("UI changed during row read")
  }
  guard raw
    is {
      "ok": true,
      "offset": start,
      "generation": version,
      "total": size,
      "items": Array(items),
      ..
    } &&
    start == Json(offset) &&
    row_number(size, 0, 2147483647) is Some(total) &&
    row_number(version, 1, 2147483647) is Some(generation) &&
    expected.unwrap_or(generation) == generation &&
    items.length() == (total - offset).max(0).min(limit) else {
    return Err("stale or malformed row page")
  }
  let result : Array[Json] = Array(capacity=items.length())
  for i, value in items {
    let index = offset + i
    let item = match checked_row(value, key, index, generation) {
      Some(item) => item
      None => return Err("invalid row at index " + index.to_string())
    }
    match item {
      Row(id~, title~, subtitle~, value~, disabled~, accessory~, action~, ..) => {
        if actions {
          if !disabled && action is Some(act) {
            result.push(
              action_entry(
                "row",
                Some(title),
                {
                  "cmd": "activate_row",
                  "key": Json(key),
                  "id": Json(id),
                  "index": Json(index),
                  "generation": Json(generation),
                  "rev": Json(before.to_double()),
                },
                selected?=self.row_selection(key, id),
                confirm?=act.confirm,
              ),
            )
          }
          continue
        }
        let meta : Map[String, Json] = {
          "index": Json(index),
          "id": Json(id),
          "label": title.to_json_value(),
          "subtitle": opt_text_to_json(subtitle),
          "value": opt_text_to_json(value),
        }
        if self.row_selection(key, id) is Some(selected) {
          meta["selected"] = Json(selected)
        }
        meta["role"] = "row"
        if action is Some(act) {
          meta["disabled"] = Json(disabled)
          meta["requires_confirmation"] = Json(act.confirm is Some(_))
          meta["accessory"] = accessory.to_json_value()
        }
        result.push(Json::object(meta))
      }
      _ => return Err("expected a row")
    }
  }
  let out = self.state()
  if actions || self.is_split() {
    out["key"] = Json(key)
  }
  out["offset"] = Json(offset)
  out["total"] = Json(total)
  out["generation"] = Json(generation)
  out["items"] = Json::array(result)
  let end = offset + items.length()
  out["next_offset"] = if end < total { Json(end) } else { Json::null() }
  Ok(Json::object(out))
}
