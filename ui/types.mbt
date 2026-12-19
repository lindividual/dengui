///|
/// Semantic text node — either already formatted or a localized `L10n` key with arguments.
#derive(Eq, Debug)
pub(all) enum UiText {
  Literal(String)
  Key(String, Map[String, String])
}

///|
/// Create literal text (use only for user-generated content, handles, or numbers).
pub fn UiText::literal(text : String) -> UiText {
  Literal(text)
}

///|
/// Create a localized text node referencing a `strings.json` key.
pub fn UiText::key(
  key : String,
  args~ : Map[String, String] = Map([]),
) -> UiText {
  Key(key, args)
}

///|
/// Semantic emphasis tone mapped onto native platform colors.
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
/// Cross-platform semantic icon set mapped to SF Symbols (Apple) and Material Symbols (Android).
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
/// Render a unified monochrome SVG vector icon (`0 0 24 24` stroke path) across all hosts.
pub fn svg_icon(path : String) -> UiIcon {
  Svg(path)
}

///|
/// Render a unified bundled local image asset icon across all hosts.
pub fn asset_icon(path : String) -> UiIcon {
  Asset(path)
}

///|
/// Navigation bar title display mode.
#derive(Eq, Debug)
pub(all) enum UiTitleMode {
  Large
  Inline
}

///|
/// Trailing accessory indicator for interactive list rows.
#derive(Eq, Debug)
pub(all) enum UiAccessory {
  Empty
  Chevron
  Checkmark
  Badge(UiText)
}

///|
/// Button semantic role mapped to native button styling.
#derive(Eq, Debug)
pub(all) enum UiButtonRole {
  Primary
  Secondary
  Destructive
  Plain
}

///|
/// Picker presentation hint.
#derive(Eq, Debug)
pub(all) enum UiPickerStyle {
  Segmented
  Menu
}

///|
/// Native confirmation dialog specification attached to an action.
#derive(Eq, Debug)
pub(all) struct UiConfirm {
  title : UiText
  body : UiText?
  confirm_label : UiText
  cancel_label : UiText?
  destructive : Bool
}

///|
/// Declarative interaction attached to buttons, rows, toggles, and banners.
#derive(Eq, Debug)
pub(all) struct UiAction {
  event_json : Json?
  open_sheet : String?
  dismiss_sheet : Bool
  confirm : UiConfirm?
}

///|
/// Build an action dispatching a core event JSON payload.
pub fn ui_dispatch(
  event_json : Json,
  confirm~ : UiConfirm? = None,
  dismiss_sheet~ : Bool = false,
) -> UiAction {
  { event_json: Some(event_json), open_sheet: None, dismiss_sheet, confirm, }
}

///|
/// Encode a typed event with its MoonBit ToJson implementation.
/// For an enum deriving ToJson and FromJson, use `@ui.ui_event(Event::Save)`
/// and decode with `@ui.decode_event` in the AppSpec. The envelope keeps
/// array-encoded enum cases distinct from atomic event batches.
pub fn[Event : ToJson] ui_event(
  event : Event,
  confirm? : UiConfirm,
  dismiss_sheet~ : Bool = false,
) -> UiAction {
  ui_dispatch(Json::object({ "event": Json(event) }), confirm~, dismiss_sheet~)
}

///|
/// Invert the envelope produced by `ui_event`.
///
/// ```mbt check
/// test {
///   let action = @ui.ui_event([1, 2])
///   guard action.event_json is Some(input) else { fail("missing event") }
///   let result : Result[Array[Int32], String] = @ui.decode_event(input)
///   assert_eq(result, Ok([1, 2]))
/// }
/// ```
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
/// Build an action that opens an embedded `UiSheet` by id.
pub fn ui_open_sheet(sheet_id : String) -> UiAction {
  {
    event_json: None,
    open_sheet: Some(sheet_id),
    dismiss_sheet: false,
    confirm: None,
  }
}

///|
/// Interactive button element.
#derive(Eq, Debug)
pub(all) struct UiButton {
  id : String
  label : UiText
  icon : UiIcon?
  role : UiButtonRole
  disabled : Bool
  action : UiAction
}

///|
/// Construct a `UiButton` with defaults for optional fields.
pub fn ui_button(
  id : String,
  label : UiText,
  action : UiAction,
  icon~ : UiIcon? = None,
  role~ : UiButtonRole = UiButtonRole::Secondary,
  disabled~ : Bool = false,
) -> UiButton {
  { id, label, icon, role, disabled, action, }
}

///|
/// Status or error banner displayed inside a list/column.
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
/// Selectable option within a `Picker`.
#derive(Eq, Debug)
pub(all) struct UiOption {
  value : String
  label : UiText
  action : UiAction
}

///|
/// Date/time granularity for `DatePicker`.
#derive(Eq, Debug)
pub(all) enum UiDateMode {
  Date
  Time
  DateTime
}

///|
/// Virtual keyboard / input-mode hint for `TextField`.
/// Maps to `UIKeyboardType` (Apple), `KeyboardType` (Compose), and `inputmode` (Web).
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
/// Return-key label for `TextField`.
/// Maps to `.submitLabel` (Apple), `ImeAction` (Compose), and `enterkeyhint` (Web).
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
/// One selectable entry of a `SearchPicker`. Hosts filter choices locally by
/// `label`, `detail`, and `value` without a round trip per keystroke.
#derive(Eq, Debug)
pub(all) struct UiChoice {
  value : String
  label : UiText
  detail : UiText?
  icon : UiIcon?
}

///|
/// Construct a `UiChoice` for `@ui.search_picker`.
pub fn choice(
  value : String,
  label : UiText,
  detail? : UiText,
  icon? : UiIcon,
) -> UiChoice {
  { value, label, detail, icon, }
}

///|
/// Scroll direction for `@ui.scroll`.
#derive(Eq, Debug)
pub(all) enum UiScrollAxis {
  Horizontal
  Vertical
}

///|
/// Cell alignment for a column inside `DataTable`.
#derive(Eq, Debug)
pub(all) enum UiColumnAlign {
  Start
  Center
  End
}

///|
/// Sort direction for `DataTable`.
#derive(Eq, Debug)
pub(all) enum UiSortDirection {
  Ascending
  Descending
}

///|
/// Column definition for `@ui.data_table`.
#derive(Eq, Debug)
pub(all) struct UiTableColumn {
  id : String
  title : UiText
  align : UiColumnAlign
  sortable : Bool
  width : Int32?
}

///|
/// Construct a `UiTableColumn`.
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
/// Row entry for `@ui.data_table`. `cells.length()` must match `columns.length()`.
#derive(Eq, Debug)
pub(all) struct UiTableRow {
  id : String
  cells : Array[UiText]
  action : UiAction?
}

///|
/// Construct a `UiTableRow`.
pub fn table_row(
  id : String,
  cells : Array[UiText],
  action? : UiAction,
) -> UiTableRow {
  { id, cells: cells.copy(), action, }
}

///|
/// Active sort state for `@ui.data_table`.
#derive(Eq, Debug)
pub(all) struct UiTableSort {
  column : String
  direction : UiSortDirection
}

///|
/// Construct a `UiTableSort`.
pub fn table_sort(column : String, direction : UiSortDirection) -> UiTableSort {
  { column, direction, }
}

///|
/// Unified value payload emitted by interactive input controls (`TextField`,
/// `TextArea`, `Slider`, `DatePicker`, `SearchPicker`, reorderable `UiSection`,
/// and sortable `DataTable`).
#derive(Eq, Debug)
pub(all) enum UiInput {
  Text(String)
  Number(Double)
  Date(String)
  Reorder(Array[String])
  Sort(String, UiSortDirection)
}

///|
/// Labeled metric pair passed to `@ui.metric_strip`.
#derive(Eq, Debug)
pub(all) struct UiMetric {
  label : UiText
  value : UiText
}

///|
/// Semantic UI item restricted to the intersection of SwiftUI Lists/Controls and Compose M3.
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
/// A row for either a section or a paged source.
/// Supply `action` for a tappable row, and `actions` for swipe/context actions.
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
  )
}

///|
/// Grouped section rendered as `Section` on iOS and an M3 card/group on Android.
#derive(Eq, Debug)
pub struct UiSection {
  id : String
  header : UiText?
  footer : UiText?
  items : Array[UiItem]
  sticky_header : Bool
  reorderable : Bool
  priv composition : NodeSpec?
  priv button_styles : Map[String, UiButtonStyle]
}

///|
/// Construct a `UiSection`.
/// A sticky section needs a header. A reorderable section needs stable item
/// IDs and a section ID distinct from the control IDs on the same surface.
pub fn ui_section(
  id : String,
  items : Array[UiItem],
  header~ : UiText? = None,
  footer~ : UiText? = None,
  sticky_header~ : Bool = false,
  reorderable~ : Bool = false,
) -> UiSection {
  {
    id,
    header,
    footer,
    items,
    sticky_header,
    reorderable,
    composition: None,
    button_styles: {},
  }
}

///|
/// Modal sheet declaratively hosted by a `UiScreen`.
#derive(Eq, Debug)
pub(all) struct UiSheet {
  id : String
  title : UiText
  sections : Array[UiSection]
}

///|
/// Transient feedback banner/toast overlay anchored above the bottom bar.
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
/// Construct a `UiToast`. Set `duration_ms=0` for a persistent toast until dismissed.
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
/// Page-level search bar rendered above sections and cards.
/// Edits emit `$dengui_input` (`kind: "text"`) under `id`, plus optional `on_submit`.
#derive(Eq, Debug)
pub struct UiSearch {
  id : String
  value : String
  placeholder : UiText?
  disabled : Bool
  on_submit : UiAction?
}

///|
/// Construct a page-level search bar (`@ui.ui_search`).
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
/// Programmatic focus target identified by control `id` and monotonic `seq` token.
#derive(Eq, Debug)
pub struct UiFocus {
  id : String
  seq : Int32
}

///|
/// Construct a programmatic focus request (`seq >= 1`).
pub fn ui_focus(id : String, seq : Int32) -> UiFocus {
  { id, seq: if seq < 1 { 1 } else { seq }, }
}

///|
/// Platform-normalized keyboard shortcut modifier.
/// `Primary` maps to Command (`⌘`) on Apple hosts and Ctrl (or Cmd in macOS browsers) elsewhere.
#derive(Eq, Debug)
pub(all) enum UiKeyModifier {
  Primary
  Shift
  Alt
}

///|
/// Page-level declarative keyboard shortcut bound to a typed `UiAction`.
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
/// Construct a page-level keyboard shortcut (`@ui.ui_shortcut`).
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
/// Top-level semantic screen definition serialized inside `view_slices`.
#derive(Eq, Debug)
pub(all) struct UiScreen {
  id : String
  title : UiText
  title_mode : UiTitleMode
  sections : Array[UiSection]
  sheets : Array[UiSheet]
}

///|
/// Construct a `UiScreen`.
pub fn ui_screen(
  id : String,
  title : UiText,
  sections : Array[UiSection],
  title_mode~ : UiTitleMode = UiTitleMode::Large,
  sheets~ : Array[UiSheet] = [],
) -> UiScreen {
  { id, title, title_mode, sections, sheets, }
}
