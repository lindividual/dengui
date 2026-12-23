///|
/// A controlled, single-line plain text field. Return the latest text in
/// your screen slice after each edit. Use distinct IDs for distinct intents.
/// Example: `@ui.text_field("query", Literal("Search"), model.query)`.
///
/// - `secure` masks the text (passwords) and hides its value from driver inspection.
/// - `keyboard` selects the virtual keyboard / input mode.
/// - `submit_label` + `on_submit` configure the return key; pair `on_submit`
///   with `ui_page(..., focus=@ui.ui_focus(next_id, seq))` to advance a form.
/// - `error` shows an inline validation message and marks the field invalid.
pub fn text_field(
  id : String,
  title : UiText,
  value : String,
  placeholder? : UiText,
  disabled~ : Bool = false,
  secure~ : Bool = false,
  keyboard~ : UiKeyboard = Default,
  submit_label~ : UiSubmitLabel = Default,
  on_submit? : UiAction,
  error? : UiText,
) -> UiItem {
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

///|
/// A controlled multiline editor. Bounds limit the visible height in lines.
/// Text beyond the last visible line scrolls. All edits use LF line breaks.
/// Supply `on_input` to `app` to map edits to typed events.
pub fn text_area(
  id : String,
  title : UiText,
  value : String,
  placeholder? : UiText,
  disabled~ : Bool = false,
  min_lines~ : Int32 = 3,
  max_lines~ : Int32 = 8,
  error? : UiText,
) -> UiItem {
  let min_lines = min_lines.clamp(min=1, max=64)
  let max_lines = max_lines.clamp(min=min_lines.max(2), max=64)
  TextArea(
    id~,
    title~,
    value=normalize_lines(value),
    placeholder~,
    disabled~,
    min_lines~,
    max_lines~,
    error~,
  )
}

///|
/// A continuous numeric slider control.
pub fn slider(
  id : String,
  title : UiText,
  value : Double,
  min~ : Double = 0.0,
  max~ : Double = 100.0,
  step~ : Double = 1.0,
  label? : UiText,
  disabled~ : Bool = false,
) -> UiItem {
  Slider(id~, title~, value~, min~, max~, step~, label~, disabled~)
}

///|
/// A controlled date/time picker using ISO-8601 strings (`YYYY-MM-DD`,
/// `HH:MM`, or `YYYY-MM-DDTHH:MM`).
pub fn date_picker(
  id : String,
  title : UiText,
  value : String,
  mode~ : UiDateMode = Date,
  min? : String,
  max? : String,
  disabled~ : Bool = false,
) -> UiItem {
  DatePicker(id~, title~, value~, mode~, min~, max~, disabled~)
}

///|
/// A pure action menu listing one or more `UiButton` actions.
pub fn menu(
  id : String,
  title : UiText,
  actions : Array[UiButton],
  icon? : UiIcon,
  disabled~ : Bool = false,
  content? : UiNode,
) -> UiItem {
  Menu(
    id~,
    title~,
    icon~,
    disabled~,
    actions~,
    content=opt_slot_from_node(content),
  )
}

///|
/// A searchable single-choice picker for long option lists (countries, time
/// zones, members). Hosts present a native searchable list (sheet, bottom
/// sheet, or popover) and filter locally. Selecting a choice emits
/// `$dengui_input` with `kind: "choice"`, decoded as `UiInput::Text(value)`;
/// clearing a `clearable` picker emits `Text("")`.
/// Example: `@ui.search_picker("tz", Literal("Time zone"), zones, selected=model.tz)`.
pub fn search_picker(
  id : String,
  title : UiText,
  options : Array[UiChoice],
  selected? : String,
  placeholder? : UiText,
  clearable~ : Bool = false,
  disabled~ : Bool = false,
) -> UiItem {
  SearchPicker(
    id~,
    title~,
    selected~,
    options=options.copy(),
    placeholder~,
    clearable~,
    disabled~,
  )
}

///|
/// Maximum number of choices accepted by a `SearchPicker`.
let search_picker_max_options : Int32 = 2000

///|
/// Maximum column and row counts accepted by a `DataTable`.
let table_max_columns : Int32 = 24

///|
let table_max_rows : Int32 = 500

///|
let table_min_col_width : Int32 = 40

///|
let table_max_col_width : Int32 = 600

///|
/// A structured data table with aligned columns, optional sorting, horizontal
/// scroll, zebra striping, and tappable rows.
/// Sorting emits `$dengui_input` with `kind: "sort"` and
/// `value: { "column": col_id, "direction": "asc" | "desc" }`,
/// decoded as `UiInput::Sort(col_id, direction)`.
///
/// ```mbt check
/// test {
///   let table = @ui.data_table(
///     "metrics",
///     Literal("Metrics"),
///     [@ui.table_column("ms", Literal("Latency"), align=End, sortable=true)],
///     [@ui.table_row("api", [Literal("18")])],
///     sort=@ui.table_sort("ms", Ascending),
///   )
///   let section = @ui.ui_section(
///     "services",
///     [table],
///     header=Some(Literal("Services")),
///     sticky_header=true,
///   )
///   assert_eq(
///     @ui.UiSection::from_json_value(section.to_json_value()),
///     Ok(section),
///   )
/// }
/// ```
pub fn data_table(
  id : String,
  title : UiText,
  columns : Array[UiTableColumn],
  rows : Array[UiTableRow],
  sort? : UiTableSort,
  striped~ : Bool = false,
) -> UiItem {
  Table(id~, title~, columns=columns.copy(), rows=rows.copy(), sort~, striped~)
}

///|
fn normalize_lines(value : String) -> String {
  guard value.contains("\r") else { return value }
  value.replace_all(old="\r\n", new="\n").replace_all(old="\r", new="\n")
}

///|
fn single_line(value : String) -> Bool {
  !value.contains("\n") && !value.contains("\r")
}

///|
fn parse_digits(s : String, start : Int32, len : Int32) -> Int32? {
  guard start >= 0 && start + len <= s.length() else { return None }
  let mut acc = 0
  for i in start..<(start + len) {
    let ch = s[i]
    guard ch >= '0' && ch <= '9' else { return None }
    acc = acc * 10 + (ch.to_int() - '0'.to_int())
  }
  Some(acc)
}

///|
fn valid_date_part(s : String, start : Int32) -> Bool {
  guard parse_digits(s, start, 4) is Some(year) &&
    s[start + 4] == '-' &&
    parse_digits(s, start + 5, 2) is Some(month) &&
    s[start + 7] == '-' &&
    parse_digits(s, start + 8, 2) is Some(day) else {
    return false
  }
  year >= 1 && month >= 1 && month <= 12 && day >= 1 && day <= 31
}

///|
fn valid_time_part(s : String, start : Int32) -> Bool {
  guard parse_digits(s, start, 2) is Some(hour) &&
    s[start + 2] == ':' &&
    parse_digits(s, start + 3, 2) is Some(minute) else {
    return false
  }
  hour >= 0 && hour <= 23 && minute >= 0 && minute <= 59
}

///|
fn valid_date_value(value : String, mode : UiDateMode) -> Bool {
  match mode {
    Date => value.length() == 10 && valid_date_part(value, 0)
    Time => value.length() == 5 && valid_time_part(value, 0)
    DateTime =>
      value.length() == 16 &&
      valid_date_part(value, 0) &&
      value[10] == 'T' &&
      valid_time_part(value, 11)
  }
}

///|
fn input_envelope(id : String, kind : String, value : Json) -> Json {
  Json::object({
    "$dengui_input": Json::object({
      "id": Json(id),
      "kind": Json(kind),
      "value": value,
    }),
  })
}

///|
/// Decode a form/input event and ordinary typed events in one AppSpec.
/// Check control IDs here and enforce model-dependent permissions in update.
///
/// ```mbt check
/// test {
///   let result : Result[String, String] = @ui.decode_input_event(
///     { "$dengui_input": { "id": "query", "kind": "text", "value": "月" } },
///     (id, input) => {
///       match (id, input) {
///         ("query", Text(text)) => Ok(text)
///         _ => Err("unknown field")
///       }
///     },
///   )
///   assert_eq(result, Ok("月"))
/// }
/// ```
pub fn[Event : FromJson] decode_input_event(
  input : Json,
  on_input : (String, UiInput) -> Result[Event, String],
) -> Result[Event, String] {
  guard input is Object(envelope) &&
    envelope.get("$dengui_input") is Some(payload) else {
    return decode_event(input)
  }
  guard envelope.length() == 1 &&
    payload is Object(edit) &&
    edit.length() == 3 &&
    edit.get("id") is Some(String(id)) &&
    edit.get("kind") is Some(String(kind)) &&
    edit.get("value") is Some(raw_value) &&
    id.trim() != "" else {
    return Err("invalid input event")
  }
  match (kind, raw_value) {
    ("text", String(value)) => {
      guard single_line(value) else { return Err("invalid text edit") }
      on_input(id, Text(value))
    }
    ("text_area", String(value)) => on_input(id, Text(normalize_lines(value)))
    ("slider", Number(value, ..)) if value.is_finite() =>
      on_input(id, Number(value))
    ("date", String(value)) if value.trim() != "" => on_input(id, Date(value))
    ("choice", String(value)) if single_line(value) => on_input(id, Text(value))
    ("reorder", Array(arr)) => {
      guard !arr.is_empty() else { return Err("empty reorder event") }
      let ids : Array[String] = []
      let seen : Map[String, Bool] = Map([])
      for raw in arr {
        guard raw is String(item_id) &&
          item_id.trim() != "" &&
          single_line(item_id) &&
          !seen.contains(item_id) else {
          return Err("invalid reorder event")
        }
        seen[item_id] = true
        ids.push(item_id)
      }
      on_input(id, Reorder(ids))
    }
    ("sort", Object(s)) => {
      guard s.length() == 2 &&
        s.get("column") is Some(String(col)) &&
        col.trim() != "" &&
        single_line(col) &&
        s.get("direction") is Some(String(dir_wire)) &&
        UiSortDirection::from_wire(dir_wire) is Some(direction) else {
        return Err("invalid sort event")
      }
      on_input(id, Sort(col, direction))
    }
    ("drop", Object(d)) => {
      guard d.get("payload") is Some(String(payload)) &&
        d.get("drag_type") is Some(String(drag_type)) &&
        !drag_type.trim().is_empty() &&
        single_line(drag_type) else {
        return Err("invalid drop event")
      }
      let source_id : String? = match d.get("source_id") {
        None | Some(Null) => None
        Some(String(s)) if !s.trim().is_empty() => Some(s)
        _ => return Err("invalid drop source_id")
      }
      on_input(id, Drop(payload~, drag_type~, source_id~))
    }
    _ => Err("invalid input event")
  }
}
