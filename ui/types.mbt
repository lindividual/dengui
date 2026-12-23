///|
/// Styled inline text segment inside `UiText::Rich`.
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
/// Construct an inline rich-text span.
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
  { text, bold, italic, code, strikethrough, underline, tone, link }
}

///|
/// Multi-span rich text payload with optional line clamping and text selection.
#derive(Eq, Debug)
pub struct UiRichText {
  spans : Array[UiTextSpan]
  line_limit : Int32?
  selectable : Bool
}

///|
/// Semantic text node — literal, localized `L10n` key with arguments, or rich inline spans.
#derive(Eq, Debug)
pub(all) enum UiText {
  Literal(String)
  Key(String, Map[String, String])
  Rich(UiRichText)
}

///|
/// Create rich inline text with optional `line_limit` (>= 1) and `selectable` flag.
pub fn ui_rich(
  spans : Array[UiTextSpan],
  line_limit? : Int32,
  selectable~ : Bool = false,
) -> UiText {
  let clamped_limit = match line_limit {
    Some(n) if n >= 1 => Some(n)
    _ => None
  }
  Rich({ spans, line_limit: clamped_limit, selectable })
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
  content : UiSlot?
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
  content? : UiNode,
) -> UiButton {
  { id, label, icon, role, disabled, action, content: opt_slot_from_node(content) }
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
  cell_contents : Map[Int, UiSlot]
}

///|
/// Construct a `UiTableRow`.
pub fn table_row(
  id : String,
  cells : Array[UiText],
  action? : UiAction,
  cell_contents~ : Map[Int, UiNode] = {},
) -> UiTableRow {
  let slots : Map[Int, UiSlot] = Map([])
  for col_index, node in cell_contents {
    if col_index >= 0 {
      if ui_slot(node) is Some(slot) {
        slots[col_index] = slot
      }
    }
  }
  { id, cells: cells.copy(), action, cell_contents: slots }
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
  Drop(payload~ : String, drag_type~ : String, source_id~ : String?)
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
/// Grid layout configuration for a lazy 2D section (`LazyVGrid` on Apple,
/// chunked `LazyColumn` rows on Android, CSS Grid on Web).
/// Either `columns` (fixed column count 1..12) or `min_width` (adaptive minimum
/// item width 40..1200) must be set.
#derive(Eq, Debug)
pub(all) struct UiGridLayout {
  columns : Int?
  min_width : Int?
  spacing : Int
}

///|
/// Fixed-column lazy grid layout (`columns` clamped to `1..12`, `spacing` to `0..64`).
pub fn ui_grid_fixed(columns : Int, spacing~ : Int = 12) -> UiGridLayout {
  let cols = if columns < 1 { 1 } else if columns > 12 { 12 } else { columns }
  let gap = if spacing < 0 { 0 } else if spacing > 64 { 64 } else { spacing }
  { columns: Some(cols), min_width: None, spacing: gap }
}

///|
/// Adaptive-column lazy grid layout (`min_width` clamped to `40..1200`, `spacing` to `0..64`).
pub fn ui_grid_adaptive(min_width : Int, spacing~ : Int = 12) -> UiGridLayout {
  let w = if min_width < 40 { 40 } else if min_width > 1200 { 1200 } else { min_width }
  let gap = if spacing < 0 { 0 } else if spacing > 64 { 64 } else { spacing }
  { columns: None, min_width: Some(w), spacing: gap }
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
  grid : UiGridLayout?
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
/// Construct a 2D lazy grid `UiSection` (fixed `columns` or adaptive `min_width`).
/// When `min_width` is provided, uses adaptive columns; otherwise uses fixed `columns` (default 2).
pub fn ui_lazy_grid(
  id : String,
  items : Array[UiItem],
  columns? : Int,
  min_width? : Int,
  spacing~ : Int = 12,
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
/// Target viewport alignment for programmatic scroll requests.
#derive(Eq, Debug)
pub(all) enum UiScrollAnchor {
  Start
  Center
  End
}

///|
/// Programmatic scroll target identified by item/row `id` and monotonic `seq` token.
#derive(Eq, Debug)
pub struct UiScrollTarget {
  id : String
  anchor : UiScrollAnchor
  animated : Bool
  seq : Int32
}

///|
/// Construct a programmatic scroll request (`seq >= 1`).
pub fn ui_scroll_to(
  id : String,
  seq : Int32,
  anchor~ : UiScrollAnchor = Start,
  animated~ : Bool = true,
) -> UiScrollTarget {
  { id, anchor, animated, seq: if seq < 1 { 1 } else { seq } }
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
