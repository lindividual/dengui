///|
#derive(Eq, Debug)
pub struct UiTextSpan {
  text : String
  bold : Bool
  italic : Bool
  code : Bool
  strikethrough : Bool
  underline : Bool
  tone : UiTone?
  link : String?
}

///|
pub fn ui_span(
  text : String,
  bold~ : Bool = false,
  italic~ : Bool = false,
  code~ : Bool = false,
  strikethrough~ : Bool = false,
  underline~ : Bool = false,
  tone? : UiTone,
  link? : String,
) -> UiTextSpan {
  { text, bold, italic, code, strikethrough, underline, tone, link, }
}

///|
#derive(Eq, Debug)
pub struct UiRichText {
  spans : Array[UiTextSpan]
  line_limit : Int32?
  selectable : Bool
}

///|
#derive(Eq, Debug)
pub(all) enum UiText {
  Literal(String)
  Key(String, Map[String, String])
  Rich(UiRichText)
}

///|
pub fn ui_rich(
  spans : Array[UiTextSpan],
  line_limit? : Int32,
  selectable~ : Bool = false,
) -> UiText {
  let clamped_limit = match line_limit {
    Some(n) if n >= 1 => Some(n)
    _ => None
  }
  Rich({ spans, line_limit: clamped_limit, selectable, })
}

///|
pub fn UiText::literal(text : String) -> UiText {
  Literal(text)
}

///|
pub fn UiText::key(
  key : String,
  args~ : Map[String, String] = Map([]),
) -> UiText {
  Key(key, args)
}

///|
#derive(Eq, Debug)
pub(all) enum UiTone {
  Default
  Secondary
  Accent
  Destructive
  Positive
  Warning
}

///|
#derive(Eq, Debug)
pub(all) enum UiIcon {
  Sparkles
  Person
  Globe
  Buildings
  Chat
  Wrench
  SignOut
  Search
  Check
  Refresh
  Info
  Warning
  Shield
  Clock
  Home
  Bookmark
  Settings
  Heart
  Plus
  Trash
  Calendar
  Mail
  Svg(String)
  Asset(String)
}

///|
pub fn svg_icon(path : String) -> UiIcon {
  Svg(path)
}

///|
pub fn asset_icon(path : String) -> UiIcon {
  Asset(path)
}

///|
#derive(Eq, Debug)
pub(all) enum UiTitleMode {
  Large
  Inline
}

///|
#derive(Eq, Debug)
pub(all) enum UiAccessory {
  Empty
  Chevron
  Checkmark
  Badge(UiText)
}

///|
#derive(Eq, Debug)
pub(all) enum UiButtonRole {
  Primary
  Secondary
  Destructive
  Plain
}

///|
#derive(Eq, Debug)
pub(all) enum UiPickerStyle {
  Segmented
  Menu
}

///|
#derive(Eq, Debug)
pub(all) struct UiConfirm {
  title : UiText
  body : UiText?
  confirm_label : UiText
  cancel_label : UiText?
  destructive : Bool
}

///|
#derive(Eq, Debug)
pub(all) struct UiAction {
  event_json : Json?
  open_sheet : String?
  dismiss_sheet : Bool
  confirm : UiConfirm?
}

///|
pub fn ui_dispatch(
  event_json : Json,
  confirm~ : UiConfirm? = None,
  dismiss_sheet~ : Bool = false,
) -> UiAction {
  { event_json: Some(event_json), open_sheet: None, dismiss_sheet, confirm, }
}

///|
pub fn[Event : ToJson] ui_event(
  event : Event,
  confirm? : UiConfirm,
  dismiss_sheet~ : Bool = false,
) -> UiAction {
  ui_dispatch(Json::object({ "event": Json(event) }), confirm~, dismiss_sheet~)
}

///|
pub fn[Event : FromJson] decode_event(input : Json) -> Result[Event, String] {
  guard input is { "event": value, .. } else {
    return Err("expected UI event envelope")
  }
  let event : Event = @json.from_json(value) catch {
    err => return Err("invalid UI event: \{err}")
  }
  Ok(event)
}

///|
pub fn ui_open_sheet(sheet_id : String) -> UiAction {
  {
    event_json: None,
    open_sheet: Some(sheet_id),
    dismiss_sheet: false,
    confirm: None,
  }
}

///|
#derive(Eq, Debug)
pub(all) struct UiButton {
  id : String
  label : UiText
  icon : UiIcon?
  role : UiButtonRole
  disabled : Bool
  action : UiAction
  content : UiSlot?
}

///|
pub fn ui_button(
  id : String,
  label : UiText,
  action : UiAction,
  icon~ : UiIcon? = None,
  role~ : UiButtonRole = UiButtonRole::Secondary,
  disabled~ : Bool = false,
  content? : UiNode,
) -> UiButton {
  {
    id,
    label,
    icon,
    role,
    disabled,
    action,
    content: opt_slot_from_node(content),
  }
}

///|
#derive(Eq, Debug)
pub(all) struct UiBanner {
  id : String
  text : UiText
  tone : UiTone
  icon : UiIcon?
  retry_action : UiAction?
  retry_label : UiText?
}

///|
#derive(Eq, Debug)
pub(all) struct UiOption {
  value : String
  label : UiText
  action : UiAction
}

///|
#derive(Eq, Debug)
pub(all) enum UiDateMode {
  Date
  Time
  DateTime
}

///|
#derive(Eq, Debug)
pub(all) enum UiKeyboard {
  Default
  Email
  Number
  Decimal
  Phone
  Url
}

///|
#derive(Eq, Debug)
pub(all) enum UiSubmitLabel {
  Default
  Done
  Next
  Go
  Search
  Send
}

///|
#derive(Eq, Debug)
pub(all) struct UiChoice {
  value : String
  label : UiText
  detail : UiText?
  icon : UiIcon?
}

///|
pub fn choice(
  value : String,
  label : UiText,
  detail? : UiText,
  icon? : UiIcon,
) -> UiChoice {
  { value, label, detail, icon, }
}

///|
#derive(Eq, Debug)
pub(all) enum UiScrollAxis {
  Horizontal
  Vertical
}

///|
#derive(Eq, Debug)
pub(all) enum UiColumnAlign {
  Start
  Center
  End
}

///|
#derive(Eq, Debug)
pub(all) enum UiSortDirection {
  Ascending
  Descending
}

///|
#derive(Eq, Debug)
pub(all) struct UiTableColumn {
  id : String
  title : UiText
  align : UiColumnAlign
  sortable : Bool
  width : Int32?
}

///|
pub fn table_column(
  id : String,
  title : UiText,
  align~ : UiColumnAlign = Start,
  sortable~ : Bool = false,
  width? : Int32,
) -> UiTableColumn {
  { id, title, align, sortable, width, }
}

///|
#derive(Eq, Debug)
pub(all) struct UiTableRow {
  id : String
  cells : Array[UiText]
  action : UiAction?
  cell_contents : Map[Int32, UiSlot]
}

///|
pub fn table_row(
  id : String,
  cells : Array[UiText],
  action? : UiAction,
  cell_contents~ : Map[Int32, UiNode] = {},
) -> UiTableRow {
  let slots : Map[Int32, UiSlot] = Map([])
  for col_index, node in cell_contents {
    if col_index >= 0 {
      if ui_slot(node) is Some(slot) {
        slots[col_index] = slot
      }
    }
  }
  { id, cells: cells.copy(), action, cell_contents: slots, }
}

///|
#derive(Eq, Debug)
pub(all) struct UiTableSort {
  column : String
  direction : UiSortDirection
}

///|
pub fn table_sort(column : String, direction : UiSortDirection) -> UiTableSort {
  { column, direction, }
}

///|
#derive(Eq, Debug)
pub(all) enum UiInput {
  Text(String)
  Number(Double)
  Date(String)
  Reorder(Array[String])
  Sort(String, UiSortDirection)
  Drop(payload~ : String, drag_type~ : String, source_id~ : String?)
}

///|
#derive(Eq, Debug)
pub(all) struct UiMetric {
  label : UiText
  value : UiText
}

///|
#derive(Eq, Debug)
pub(all) enum UiItem {
  Row(
    id~ : String,
    title~ : UiText,
    subtitle~ : UiText?,
    value~ : UiText?,
    icon~ : UiIcon?,
    tone~ : UiTone,
    accessory~ : UiAccessory,
    disabled~ : Bool,
    action~ : UiAction?,
    actions~ : Array[UiButton],
    content~ : UiSlot?,
  )
  TextField(
    id~ : String,
    title~ : UiText,
    value~ : String,
    placeholder~ : UiText?,
    disabled~ : Bool,
    secure~ : Bool,
    keyboard~ : UiKeyboard,
    submit_label~ : UiSubmitLabel,
    on_submit~ : UiAction?,
    error~ : UiText?,
  )
  TextArea(
    id~ : String,
    title~ : UiText,
    value~ : String,
    placeholder~ : UiText?,
    disabled~ : Bool,
    min_lines~ : Int32,
    max_lines~ : Int32,
    error~ : UiText?,
  )
  Toggle(
    id~ : String,
    title~ : UiText,
    subtitle~ : UiText?,
    checked~ : Bool,
    action~ : UiAction,
  )
  Picker(
    id~ : String,
    title~ : UiText,
    style~ : UiPickerStyle,
    selected~ : String,
    options~ : Array[UiOption],
  )
  Slider(
    id~ : String,
    title~ : UiText,
    value~ : Double,
    min~ : Double,
    max~ : Double,
    step~ : Double,
    label~ : UiText?,
    disabled~ : Bool,
  )
  DatePicker(
    id~ : String,
    title~ : UiText,
    value~ : String,
    mode~ : UiDateMode,
    min~ : String?,
    max~ : String?,
    disabled~ : Bool,
  )
  Menu(
    id~ : String,
    title~ : UiText,
    icon~ : UiIcon?,
    disabled~ : Bool,
    actions~ : Array[UiButton],
    content~ : UiSlot?,
  )
  SearchPicker(
    id~ : String,
    title~ : UiText,
    selected~ : String?,
    options~ : Array[UiChoice],
    placeholder~ : UiText?,
    clearable~ : Bool,
    disabled~ : Bool,
  )
  Table(
    id~ : String,
    title~ : UiText,
    columns~ : Array[UiTableColumn],
    rows~ : Array[UiTableRow],
    sort~ : UiTableSort?,
    striped~ : Bool,
  )
  Banner(UiBanner)
  Progress(UiProgress)
  Graphic(UiGraphic)
  Button(UiButton)
  Divider
}

///|
pub fn ui_row(
  id : String,
  title : UiText,
  subtitle? : UiText,
  value? : UiText,
  icon? : UiIcon,
  tone~ : UiTone = Default,
  accessory~ : UiAccessory = Empty,
  disabled~ : Bool = false,
  action? : UiAction,
  actions~ : Array[UiButton] = [],
  content? : UiNode,
) -> UiItem {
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
    content=opt_slot_from_node(content),
  )
}

///|
#derive(Eq, Debug)
pub(all) struct UiGridLayout {
  columns : Int32?
  min_width : Int32?
  spacing : Int32
}

///|
pub fn ui_grid_fixed(columns : Int32, spacing~ : Int32 = 12) -> UiGridLayout {
  let cols = if columns < 1 { 1 } else if columns > 12 { 12 } else { columns }
  let gap = if spacing < 0 { 0 } else if spacing > 64 { 64 } else { spacing }
  { columns: Some(cols), min_width: None, spacing: gap, }
}

///|
pub fn ui_grid_adaptive(
  min_width : Int32,
  spacing~ : Int32 = 12,
) -> UiGridLayout {
  let w = if min_width < 40 {
    40
  } else if min_width > 1200 {
    1200
  } else {
    min_width
  }
  let gap = if spacing < 0 { 0 } else if spacing > 64 { 64 } else { spacing }
  { columns: None, min_width: Some(w), spacing: gap, }
}

///|
#derive(Eq, Debug)
pub struct UiSection {
  id : String
  header : UiText?
  footer : UiText?
  items : Array[UiItem]
  sticky_header : Bool
  reorderable : Bool
  grid : UiGridLayout?
  priv composition : NodeSpec?
  priv button_styles : Map[String, UiButtonStyle]
}

///|
pub fn ui_section(
  id : String,
  items : Array[UiItem],
  header~ : UiText? = None,
  footer~ : UiText? = None,
  sticky_header~ : Bool = false,
  reorderable~ : Bool = false,
  grid? : UiGridLayout,
) -> UiSection {
  {
    id,
    header,
    footer,
    items,
    sticky_header,
    reorderable,
    grid,
    composition: None,
    button_styles: {},
  }
}

///|
pub fn ui_lazy_grid(
  id : String,
  items : Array[UiItem],
  columns? : Int32,
  min_width? : Int32,
  spacing~ : Int32 = 12,
  header~ : UiText? = None,
  footer~ : UiText? = None,
  sticky_header~ : Bool = false,
) -> UiSection {
  let grid = match min_width {
    Some(w) => ui_grid_adaptive(w, spacing~)
    None => ui_grid_fixed(columns.unwrap_or(2), spacing~)
  }
  ui_section(id, items, header~, footer~, sticky_header~, grid~)
}

///|
#derive(Eq, Debug)
pub(all) struct UiSheet {
  id : String
  title : UiText
  sections : Array[UiSection]
}

///|
#derive(Eq, Debug)
pub struct UiToast {
  id : String
  message : UiText
  tone : UiTone
  duration_ms : Int32
  action : UiButton?
  on_dismiss : UiAction?
}

///|
pub fn ui_toast(
  id : String,
  message : UiText,
  tone~ : UiTone = Default,
  duration_ms~ : Int32 = 3000,
  action? : UiButton,
  on_dismiss? : UiAction,
) -> UiToast {
  {
    id,
    message,
    tone,
    duration_ms: duration_ms.clamp(min=0, max=15000),
    action,
    on_dismiss,
  }
}

///|
#derive(Eq, Debug)
pub struct UiSearch {
  id : String
  value : String
  placeholder : UiText?
  disabled : Bool
  on_submit : UiAction?
}

///|
pub fn ui_search(
  id : String,
  value : String,
  placeholder? : UiText,
  disabled~ : Bool = false,
  on_submit? : UiAction,
) -> UiSearch {
  { id, value, placeholder, disabled, on_submit, }
}

///|
#derive(Eq, Debug)
pub struct UiFocus {
  id : String
  seq : Int32
}

///|
pub fn ui_focus(id : String, seq : Int32) -> UiFocus {
  { id, seq: if seq < 1 { 1 } else { seq }, }
}

///|
#derive(Eq, Debug)
pub(all) enum UiScrollAnchor {
  Start
  Center
  End
}

///|
#derive(Eq, Debug)
pub struct UiScrollTarget {
  id : String
  anchor : UiScrollAnchor
  animated : Bool
  seq : Int32
}

///|
pub fn ui_scroll_to(
  id : String,
  seq : Int32,
  anchor~ : UiScrollAnchor = Start,
  animated~ : Bool = true,
) -> UiScrollTarget {
  { id, anchor, animated, seq: if seq < 1 { 1 } else { seq }, }
}

///|
#derive(Eq, Debug)
pub(all) enum UiKeyModifier {
  Primary
  Shift
  Alt
}

///|
#derive(Eq, Debug)
pub struct UiShortcut {
  id : String
  key : String
  modifiers : Array[UiKeyModifier]
  label : UiText?
  action : UiAction
  allow_in_input : Bool
}

///|
pub fn ui_shortcut(
  id : String,
  key : String,
  action : UiAction,
  modifiers~ : Array[UiKeyModifier] = [Primary],
  label? : UiText,
  allow_in_input~ : Bool = false,
) -> UiShortcut {
  let normalized = key.trim().to_owned().to_lower()
  {
    id,
    key: if normalized == "/" {
      "slash"
    } else {
      normalized
    },
    modifiers: modifiers.copy(),
    label,
    action,
    allow_in_input,
  }
}

///|
#derive(Eq, Debug)
pub(all) struct UiScreen {
  id : String
  title : UiText
  title_mode : UiTitleMode
  sections : Array[UiSection]
  sheets : Array[UiSheet]
}

///|
pub fn ui_screen(
  id : String,
  title : UiText,
  sections : Array[UiSection],
  title_mode~ : UiTitleMode = UiTitleMode::Large,
  sheets~ : Array[UiSheet] = [],
) -> UiScreen {
  { id, title, title_mode, sections, sheets, }
}
