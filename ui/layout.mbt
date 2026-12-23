///|
/// Timing curves use the standard CSS cubic Bézier control points.
#derive(Eq, Debug, FromJson, ToJson)
pub(all) enum UiCurve {
  Linear
  EaseOut
  EaseInOut
}

///|
/// Entry transforms. Rise uses logical units and Scale uses a percentage.
#derive(Eq, Debug)
pub(all) enum UiEffect {
  Fade
  Rise(Int32)
  Scale(Int32)
}

///|
#derive(Eq, Debug, FromJson, ToJson)
pub struct UiMotion {
  ms : Int32
  curve : UiCurve
  fade : Bool
  rise : Int32
  scale : Int32
}

///|
/// Compose simultaneous effects. The last value of each kind wins.
/// Example: `@ui.motion(180, [Fade, Rise(6), Scale(98)], curve=EaseOut)`.
pub fn motion(
  ms : Int32,
  effects : Array[UiEffect],
  curve~ : UiCurve = EaseOut,
) -> UiMotion {
  let mut fade = false
  let mut rise = 0
  let mut scale = 100
  for effect in effects {
    match effect {
      Fade => fade = true
      Rise(amount) => rise = amount.clamp(min=-128, max=128)
      Scale(percent) => scale = percent.clamp(min=50, max=150)
    }
  }
  { ms: ms.clamp(min=0, max=1000), curve, fade, rise, scale, }
}

///|
/// An ordered group of sections. The controls stay in the semantic tree.
pub struct UiGroup {
  priv sections : Array[UiSection]
  priv columns : Int32
  priv minimum : Int32?
  priv motion : UiMotion?
}

///|
/// Create an adaptive group, for example `@ui.grid([summary, settings], columns=2)`.
pub fn grid(
  sections : Array[UiSection],
  columns~ : Int32 = 2,
  min_column? : Int32,
  motion? : UiMotion,
) -> UiGroup {
  {
    sections,
    columns: columns.clamp(min=1, max=12),
    minimum: min_column,
    motion,
  }
}

///|
/// Stack full-width sections, for example `@ui.stack([summary, footer])`.
pub fn stack(sections : Array[UiSection], motion? : UiMotion) -> UiGroup {
  grid(sections, columns=1, motion?)
}

///|
#derive(Eq, FromJson, ToJson)
priv struct GroupSpec {
  count : Int32
  columns : Int32
  min_column : Int32
  motion : UiMotion
}

///|
/// Localized defaults for sheet dismissal, confirmation cancellation
/// and banner retries. Per-control labels take precedence.
#derive(Eq, Debug, FromJson, ToJson)
pub(all) struct UiLabels {
  done : String
  cancel : String
  retry : String
}

#derive(Eq)
priv struct RefreshSpec {
  action : UiAction
  refreshing : Bool
}

///|
/// Layout metadata is parallel to the existing flat screen. Older hosts
/// continue to see the same sections, actions and sheets in source order.
pub struct UiLayout {
  screen : UiScreen
  style : UiStyle
  priv labels : UiLabels?
  priv navigation : NavigationSpec?
  priv floating_bars : FloatingBars?
  priv route : @navigation.Projection?
  priv allows_exit : Bool
  priv motion_theme : @motion.MotionTheme?
  priv presentation : SheetPresentation?
  priv nav_stack : UiNavStack?
  priv popover : UiPopover?
  priv row_source : String?
  priv selected_row : String?
  priv sheet_rows : Map[String, String]
  priv refresh : RefreshSpec?
  priv toast : UiToast?
  priv search : UiSearch?
  priv focus : UiFocus?
  priv scroll_to : UiScrollTarget?
  priv shortcuts : Array[UiShortcut]
  priv groups : Array[GroupSpec]
}

///|
/// Compose a screen once for all hosts. Empty groups are omitted.
/// Use `rows="entries"` to append an indexed list to the page, or
/// `sheet_rows={ "history": "entries" }` for a sheet. Register each
/// `@rows.source` under its slice key. No list items enter the page JSON.
/// Set `selected_row` to a stable page row ID. The host marks that row
/// when it becomes visible. Changing selection needs no new row generation.
///
/// ```mbt check
/// test {
///   let top = @ui.ui_section("summary", [Divider])
///   let page = @ui.ui_page("home", Literal("Home"), [
///     @ui.stack([top], motion=@ui.motion(180, [Fade, Rise(4)])),
///   ])
///   assert_eq(page.screen.sections, [top])
/// }
/// ```
pub fn ui_page(
  id : String,
  title : UiText,
  groups : Array[UiGroup],
  style~ : UiStyle = UiStyle::default(),
  labels? : UiLabels,
  title_mode~ : UiTitleMode = Large,
  sheets~ : Array[UiSheet] = [],
  navigation? : UiNavigation,
  toolbar? : UiFloatingToolbar,
  route? : @navigation.Projection,
  allows_exit~ : Bool = false,
  motion_theme? : @motion.MotionTheme,
  rows? : String,
  selected_row? : String,
  sheet_rows~ : Map[String, String] = {},
  on_refresh? : UiAction,
  refreshing~ : Bool = false,
  toast? : UiToast,
  search? : UiSearch,
  focus? : UiFocus,
  scroll_to? : UiScrollTarget,
  shortcuts~ : Array[UiShortcut] = [],
) -> UiLayout {
  let sections : Array[UiSection] = []
  let specs : Array[GroupSpec] = []
  let theme = if style.valid() { style } else { UiStyle::default() }
  if navigation is Some(nav) {
    if nav.custom is Some(section) {
      sections.push(section)
    } else {
      sections.push(
        ui_section(
          nav.spec.section,
          nav.buttons.map(b => Button(b)),
          header=Some(nav.title),
        ),
      )
    }
    specs.push({
      count: 1,
      columns: 1,
      min_column: theme.min_column,
      motion: motion(0, []),
    })
  }
  if toolbar is Some(bar) {
    sections.push(bar.section)
    specs.push({
      count: 1,
      columns: 1,
      min_column: theme.min_column,
      motion: motion(0, []),
    })
  }
  for group in groups {
    if group.sections.is_empty() {
      continue
    }
    sections.append(group.sections)
    let effect = group.motion.unwrap_or(motion(theme.motion_ms, [Fade]))
    specs.push({
      count: group.sections.length(),
      columns: group.columns,
      min_column: group.minimum
      .unwrap_or(theme.min_column)
      .clamp(min=120, max=2048),
      motion: if theme.motion_ms == 0 {
        { ..effect, ms: 0, }
      } else {
        effect
      },
    })
  }
  {
    screen: ui_screen(id, title, sections, title_mode~, sheets~),
    style: theme,
    labels,
    navigation: navigation.map(nav => nav.spec),
    floating_bars: floating_bars(navigation, toolbar),
    route,
    allows_exit,
    motion_theme,
    presentation: None,
    nav_stack: None,
    popover: None,
    groups: specs,
    row_source: rows,
    selected_row,
    sheet_rows: sheet_rows.copy(),
    refresh: on_refresh.map(action => { action, refreshing }),
    toast,
    search,
    focus,
    scroll_to,
    shortcuts: shortcuts.copy(),
  }
}

///|
#derive(Eq)
priv struct SheetPresentation {
  id : String
  on_dismiss : Json
  split : Bool
  placement : UiSheetPlacement
}

///|
/// Show a sheet while the model has a selection. A native dismissal
/// dispatches the typed event. Clear the selection in the reducer.
/// Give each distinct detail its own ID. An action that dispatches its
/// own event and closes the sheet sends only that action's event.
///
/// `page.present_sheet(detail, on_dismiss=Close(id))` works with ordinary
/// controls, deep links and paged actions. Pass `rows="lines"` to give
/// the detail its own indexed source. Pass `placement=Fullscreen` or `Bottom`
/// to control native presentation style.
pub fn[Event : ToJson] UiLayout::present_sheet(
  self : UiLayout,
  sheet : UiSheet,
  on_dismiss~ : Event,
  rows? : String,
  placement~ : UiSheetPlacement = Modal,
) -> UiLayout {
  self.presented(sheet, Json(on_dismiss), rows, split=false, placement~)
}

///|
/// Show a full-screen modal cover (`.fullScreenCover` on iOS, full-screen
/// `Dialog` on Android, fullscreen modal on Web).
pub fn[Event : ToJson] UiLayout::present_fullscreen(
  self : UiLayout,
  sheet : UiSheet,
  on_dismiss~ : Event,
  rows? : String,
) -> UiLayout {
  self.presented(sheet, Json(on_dismiss), rows, split=false, placement=Fullscreen)
}

///|
/// Attach a declarative multi-level navigation stack (`NavigationStack` on
/// Apple, top-of-stack + predictive back on Android, view stack on Web).
pub fn UiLayout::nav_stack(self : UiLayout, stack : UiNavStack) -> UiLayout {
  if stack.entries.is_empty() {
    { ..self, nav_stack: None }
  } else {
    { ..self, nav_stack: Some(stack) }
  }
}

///|
/// Present an anchored popover attached to `popover.anchor_id`.
pub fn UiLayout::present_popover(
  self : UiLayout,
  popover : UiPopover,
) -> UiLayout {
  { ..self, popover: Some(popover) }
}

///|
/// Show one selection as a sheet or as an adjacent detail pane. Pass the
/// environment supplied to the view. Each pane needs its own insets and at
/// least `min_column` logical units of content at normal text size. The
/// same reducer handles closing either presentation. Resizing never closes
/// the selection. Use distinct control IDs across the two visible panes.
///
/// `page.present_detail(detail, env~, on_dismiss=Close(id), rows="lines")`
pub fn[Event : ToJson] UiLayout::present_detail(
  self : UiLayout,
  detail : UiSheet,
  env~ : @core.Environment,
  on_dismiss~ : Event,
  rows? : String,
  min_column? : Int32,
) -> UiLayout {
  let s = self.style
  let content = min_column.unwrap_or(s.min_column).clamp(min=120, max=2048)
  let pane = content.to_double() * env.font_scale.max(1.0) +
    2.0 * s.inset.to_double()
  let rail = self.navigation
    .map(nav => nav.width(env.safe_width(), env.font_scale))
    .unwrap_or(0)
  let split = env.safe_width() - rail.to_double() >=
    2.0 * pane + s.gap.to_double() &&
    pane <= s.max_width.to_double()
  self.presented(detail, Json(on_dismiss), rows, split~, placement=Modal)
}

///|
fn UiLayout::presented(
  self : UiLayout,
  sheet : UiSheet,
  event : Json,
  rows : String?,
  split~ : Bool,
  placement~ : UiSheetPlacement,
) -> UiLayout {
  let sheets = self.screen.sheets.copy()
  sheets.push(sheet)
  let sheet_rows = self.sheet_rows.copy()
  if rows is Some(source) {
    sheet_rows[sheet.id] = source
  }
  {
    ..self,
    screen: { ..self.screen, sheets, },
    sheet_rows,
    presentation: Some({
      id: sheet.id,
      on_dismiss: Json::object({ "event": event }),
      split,
      placement,
    }),
  }
}

///|
/// Emit `page.to_json_value()` as a named slice.
pub fn UiLayout::to_json_value(self : UiLayout) -> Json {
  let json = self.screen.styled(self.style)
  if json is Object(obj) {
    obj["layout"] = Json(self.groups)
    if self.labels is Some(labels) {
      obj["labels"] = Json(labels)
    }
    if self.navigation is Some(nav) {
      obj["navigation"] = Json(nav)
    }
    if self.floating_bars is Some(bars) {
      obj["floating_bars"] = Json(bars)
    }
    if self.route is Some(route) && route.valid() {
      obj["route"] = Json(route)
      if self.allows_exit {
        obj["allows_exit"] = true
      }
    }
    if self.motion_theme is Some(theme) && theme.valid() {
      obj["motion_theme"] = Json(theme)
    }
    if self.presentation is Some(p) {
      let presentation : Map[String, Json] = {
        "id": Json(p.id),
        "on_dismiss": p.on_dismiss,
      }
      if p.split {
        presentation["split"] = true
      }
      if p.placement != Modal {
        presentation["placement"] = Json::string(p.placement.to_wire())
      }
      obj["presentation"] = Json::object(presentation)
    }
    if self.nav_stack is Some(ns) && !ns.entries.is_empty() {
      obj["nav_stack"] = ns.to_json_value()
    }
    if self.popover is Some(pop) {
      obj["popover"] = pop.to_json_value()
    }
    if self.row_source is Some(key) {
      obj["row_source"] = Json(key)
    }
    if self.selected_row is Some(id) {
      obj["selected_row"] = Json(id)
    }
    if !self.sheet_rows.is_empty() {
      obj["sheet_rows"] = Json(self.sheet_rows)
    }
    if self.refresh is Some(r) {
      obj["refresh"] = Json::object({
        "action": r.action.to_json_value(),
        "refreshing": Json(r.refreshing),
      })
    }
    if self.toast is Some(t) {
      obj["toast"] = t.to_json_value()
    }
    if self.search is Some(s) {
      obj["search"] = s.to_json_value()
    }
    if self.focus is Some(f) {
      obj["focus"] = f.to_json_value()
    }
    if self.scroll_to is Some(st) {
      obj["scroll_to"] = st.to_json_value()
    }
    if !self.shortcuts.is_empty() {
      obj["shortcuts"] = Json::array(self.shortcuts.map(sc => sc.to_json_value()))
    }
  }
  json
}

///|
fn read_groups(
  value : Json,
  screen : UiScreen,
  style : UiStyle?,
) -> Result[Array[GroupSpec], String] {
  guard value is { "layout": raw, .. } else {
    if screen.sections.is_empty() {
      return Ok([])
    }
    return Ok([
      {
        count: screen.sections.length(),
        columns: if style is Some(_) {
          2
        } else {
          1
        },
        min_column: style.map(s => s.min_column).unwrap_or(360),
        motion: motion(style.map(s => s.motion_ms).unwrap_or(0), [Fade]),
      },
    ])
  }
  guard style is Some(theme) else { return Err("layout requires style") }
  let groups : Array[GroupSpec] = @json.from_json(raw) catch {
    _ => return Err("invalid layout")
  }
  let mut remaining = screen.sections.length()
  for i, g in groups {
    let m = g.motion
    if g.count < 1 ||
      g.count > remaining ||
      g.columns < 1 ||
      g.columns > 12 ||
      g.min_column < 120 ||
      g.min_column > 2048 ||
      m.ms < 0 ||
      m.ms > 1000 ||
      (theme.motion_ms == 0 && m.ms != 0) ||
      m.rise < -128 ||
      m.rise > 128 ||
      m.scale < 50 ||
      m.scale > 150 {
      return Err("invalid layout group " + i.to_string())
    }
    remaining -= g.count
  }
  if remaining != 0 {
    return Err("layout does not cover every section")
  }
  Ok(groups)
}

///|
/// Validate the complete wire payload before replacing the current session.
/// Example: `let result = session.present_json(step.slices["journal"])`.
pub fn UiSession::present_json(
  self : UiSession,
  value : Json,
) -> Result[Unit, String] {
  if value is Object(obj) &&
    obj.length() == 1 &&
    obj.get("$values") is Some(raw_values) {
    guard raw_values is Object(values) else {
      return Err("invalid $values patch")
    }
    return match self.layout {
      Some(layout) =>
        match layout.apply_values_patch(values) {
          Ok(next_layout) => {
            self.screen = Some(next_layout.screen)
            self.layout = Some(next_layout)
            self.pending = None
            self.revision += 1L
            self.index()
            Ok(())
          }
          Err(msg) => Err(msg)
        }
      None =>
        match self.screen {
          Some(screen) =>
            match screen.apply_values_patch(values) {
              Ok(next_screen) => {
                self.screen = Some(next_screen)
                self.pending = None
                self.revision += 1L
                self.index()
                Ok(())
              }
              Err(msg) => Err(msg)
            }
          None => Err("cannot apply $values patch without an active screen")
        }
    }
  }
  let screen = match UiScreen::from_json_value(value) {
    Err(msg) => return Err(msg)
    Ok(screen) => screen
  }
  let style = match UiStyle::read(value) {
    Err(msg) => return Err(msg)
    Ok(style) => style
  }
  let groups = match read_groups(value, screen, style) {
    Err(msg) => return Err(msg)
    Ok(groups) => groups
  }
  let labels : UiLabels? = match value {
    { "labels": raw, .. } => {
      let labels : UiLabels = @json.from_json(raw) catch {
        _ => return Err("invalid page labels")
      }
      Some(labels)
    }
    _ => None
  }
  let navigation : NavigationSpec? = match value {
    { "navigation": raw, "layout": _, .. } => {
      let spec : NavigationSpec = @json.from_json(raw) catch {
        _ => return Err("invalid navigation")
      }
      Some(spec)
    }
    { "navigation": _, .. } => return Err("navigation requires layout")
    _ => None
  }
  let floating_bars : FloatingBars? = match value {
    { "floating_bars": raw, "layout": _, .. } => {
      let bars : FloatingBars = @json.from_json(raw) catch {
        _ => return Err("invalid floating bars")
      }
      Some(bars)
    }
    { "floating_bars": _, .. } => return Err("floating bars require layout")
    _ => None
  }
  let route : @navigation.Projection? = match
    @navigation.Projection::read(value) {
    Err(msg) => return Err(msg)
    Ok(Some(proj)) => {
      guard value is { "layout": _, .. } else {
        return Err("route requires layout")
      }
      Some(proj)
    }
    Ok(None) => None
  }
  let allows_exit = match value {
    { "allows_exit": True, .. } => {
      guard route is Some(_) else { return Err("allows_exit requires route") }
      true
    }
    { "allows_exit": False, .. } => false
    { "allows_exit": _, .. } => return Err("invalid allows_exit")
    _ => false
  }
  let motion_theme = match @motion.MotionTheme::read(value) {
    Err(msg) => return Err(msg)
    Ok(theme) => theme
  }
  let row_source = match value {
    { "row_source": String(key), .. } => Some(key)
    { "row_source": _, .. } => return Err("invalid page row source")
    _ => None
  }
  let selected_row = match value {
    { "selected_row": String(id), .. } => Some(id)
    { "selected_row": _, .. } => return Err("invalid selected row")
    _ => None
  }
  let presentation : SheetPresentation? = match value {
    {
      "presentation": {
        "id": String(id),
        "on_dismiss": on_dismiss,
        "split"? : value,
        "placement"? : raw_placement,
        ..
      },
      ..
    } => {
      let split = match value {
        Some(True) => true
        None | Some(False) => false
        _ => return Err("invalid split presentation")
      }
      let placement = match raw_placement {
        None | Some(Null) => UiSheetPlacement::Modal
        Some(String(s)) =>
          match UiSheetPlacement::from_wire(s) {
            Some(pl) => pl
            None => return Err("invalid sheet placement: " + s)
          }
        _ => return Err("invalid sheet placement")
      }
      Some({ id, on_dismiss, split, placement, })
    }
    { "presentation": _, .. } => return Err("invalid sheet presentation")
    _ => None
  }
  let nav_stack : UiNavStack? = match value {
    { "nav_stack": Null, .. } => None
    { "nav_stack": raw_ns, .. } =>
      match UiNavStack::from_json_value(raw_ns) {
        Ok(ns) => if ns.entries.is_empty() { None } else { Some(ns) }
        Err(msg) => return Err("invalid page nav_stack: " + msg)
      }
    _ => None
  }
  let popover : UiPopover? = match value {
    { "popover": Null, .. } => None
    { "popover": raw_pop, .. } =>
      match UiPopover::from_json_value(raw_pop) {
        Ok(pop) => Some(pop)
        Err(msg) => return Err("invalid page popover: " + msg)
      }
    _ => None
  }
  let sheet_rows : Map[String, String] = if value is { "sheet_rows": raw, .. } {
    @json.from_json(raw) catch {
      _ => return Err("invalid sheet row sources")
    }
  } else {
    Map([])
  }
  let refresh : RefreshSpec? = match value {
    { "refresh": { "action": raw_action, "refreshing": True, .. }, .. } => {
      let action = match UiAction::from_json_value(raw_action) {
        Ok(a) => a
        Err(msg) => return Err("invalid page refresh action: " + msg)
      }
      Some({ action, refreshing: true })
    }
    { "refresh": { "action": raw_action, "refreshing": False, .. }, .. } => {
      let action = match UiAction::from_json_value(raw_action) {
        Ok(a) => a
        Err(msg) => return Err("invalid page refresh action: " + msg)
      }
      Some({ action, refreshing: false })
    }
    { "refresh": _, .. } => return Err("invalid page refresh")
    _ => None
  }
  let toast : UiToast? = match value {
    { "toast": Null, .. } => None
    { "toast": raw_toast, .. } =>
      match UiToast::from_json_value(raw_toast) {
        Ok(t) => Some(t)
        Err(msg) => return Err("invalid page toast: " + msg)
      }
    _ => None
  }
  let search : UiSearch? = match value {
    { "search": Null, .. } => None
    { "search": raw_search, .. } =>
      match UiSearch::from_json_value(raw_search) {
        Ok(s) => Some(s)
        Err(msg) => return Err("invalid page search: " + msg)
      }
    _ => None
  }
  let focus : UiFocus? = match value {
    { "focus": Null, .. } => None
    { "focus": raw_focus, .. } =>
      match UiFocus::from_json_value(raw_focus) {
        Ok(f) => Some(f)
        Err(msg) => return Err("invalid page focus: " + msg)
      }
    _ => None
  }
  let scroll_to : UiScrollTarget? = match value {
    { "scroll_to": Null, .. } => None
    { "scroll_to": raw_scroll_to, .. } =>
      match UiScrollTarget::from_json_value(raw_scroll_to) {
        Ok(st) => Some(st)
        Err(msg) => return Err("invalid page scroll_to: " + msg)
      }
    _ => None
  }
  let shortcuts : Array[UiShortcut] = match value {
    { "shortcuts": Null, .. } => []
    { "shortcuts": raw_shortcuts, .. } =>
      match decode_shortcuts(raw_shortcuts) {
        Ok(list) => list
        Err(msg) => return Err("invalid page shortcuts: " + msg)
      }
    _ => []
  }
  self.install_layout(
    {
      screen,
      labels,
      navigation,
      floating_bars,
      route,
      allows_exit,
      motion_theme,
      presentation,
      nav_stack,
      popover,
      row_source,
      selected_row,
      sheet_rows,
      refresh,
      toast,
      search,
      focus,
      scroll_to,
      shortcuts,
      style: style.unwrap_or(UiStyle::default()),
      groups,
    },
    styled=style is Some(_),
  )
}

///|
fn UiLayout::covers_sections(self : UiLayout) -> Bool {
  self.groups.fold(init=0, (n, g) => n + g.count) ==
  self.screen.sections.length()
}

///|
/// Install a typed page directly in a headless session, without a JSON round trip.
/// Example: `let result = session.present_layout(layout(model))`.
pub fn UiSession::present_layout(
  self : UiSession,
  page : UiLayout,
) -> Result[Unit, String] {
  // The screen exposes a mutable section array. Snapshot its order before
  // retaining group offsets so future edits cannot invalidate a layout query.
  guard page.covers_sections() else {
    return Err("layout does not cover every section")
  }
  let sections = page.screen.sections.copy()
  self.install_layout({ ..page, screen: { ..page.screen, sections, }, })
}

///|
fn UiSession::install_layout(
  self : UiSession,
  page : UiLayout,
  styled~ : Bool = true,
) -> Result[Unit, String] {
  for section in page.screen.sections {
    if section.composition is Some(tree) && !tree.valid(section.items) {
      return Err("invalid section composition")
    }
  }
  for sheet in page.screen.sheets {
    for section in sheet.sections {
      if section.composition is Some(tree) && !tree.valid(section.items) {
        return Err("invalid section composition")
      }
    }
  }
  if page.nav_stack is Some(ns) {
    let seen_entries : Map[String, Bool] = Map([])
    for entry in ns.entries {
      guard !entry.id.trim().is_empty() && !seen_entries.contains(entry.id) else {
        return Err("invalid or duplicate nav_stack entry id: " + entry.id)
      }
      seen_entries[entry.id] = true
      for section in entry.sections {
        if section.composition is Some(tree) && !tree.valid(section.items) {
          return Err("invalid nav_stack section composition")
        }
      }
    }
  }
  if page.popover is Some(pop) {
    guard !pop.id.trim().is_empty() && !pop.anchor_id.trim().is_empty() else {
      return Err("invalid popover id or anchor_id")
    }
    for section in pop.sections {
      if section.composition is Some(tree) && !tree.valid(section.items) {
        return Err("invalid popover section composition")
      }
    }
  }
  if page.refresh is Some(r) {
    guard r.action.event_json is Some(Object(_)) &&
      r.action.open_sheet is None &&
      !r.action.dismiss_sheet else {
      return Err("refresh action requires an event without navigation")
    }
  }
  if page.search is Some(s) {
    guard !s.id.is_empty() && !s.id.has_prefix("$") && !s.id.contains(".$") else {
      return Err("invalid page search id")
    }
    guard single_line(s.value) else {
      return Err("page search value must be single-line")
    }
  }
  if page.focus is Some(f) {
    guard !f.id.is_empty() && !f.id.has_prefix("$") && !f.id.contains(".$") else {
      return Err("invalid page focus id")
    }
    guard f.seq >= 1 else { return Err("page focus seq must be >= 1") }
  }
  if page.scroll_to is Some(st) {
    guard !st.id.is_empty() && !st.id.has_prefix("$") && !st.id.contains(".$") else {
      return Err("invalid page scroll_to id")
    }
    guard st.seq >= 1 else { return Err("page scroll_to seq must be >= 1") }
  }
  if page.shortcuts.length() > 32 {
    return Err("too many page shortcuts")
  }
  for sc in page.shortcuts {
    guard !sc.id.is_empty() && !sc.id.has_prefix("$") && !sc.id.contains(".$") else {
      return Err("invalid page shortcut id")
    }
    guard valid_shortcut_key(sc.key) else {
      return Err("invalid page shortcut key: " + sc.key)
    }
    let seen_mods : Map[String, Bool] = Map([])
    for m in sc.modifiers {
      let wire = m.to_wire()
      guard !seen_mods.contains(wire) else {
        return Err("duplicate page shortcut modifier: " + wire)
      }
      seen_mods[wire] = true
    }
  }
  if page.check_navigation() is Err(error) {
    return Err(error)
  }
  if page.check_floating_bars() is Err(error) {
    return Err(error)
  }
  if page.route is Some(r) && !r.valid() {
    return Err("invalid route projection")
  }
  if page.allows_exit && page.route is None {
    return Err("allows_exit requires route")
  }
  if page.motion_theme is Some(t) && !t.valid() {
    return Err("invalid motion theme")
  }
  if page.labels is Some(labels) &&
    (
      labels.done.trim() == "" ||
      labels.cancel.trim() == "" ||
      labels.retry.trim() == ""
    ) {
    return Err("expected nonempty page labels")
  }
  if page.row_source == Some("") {
    return Err("invalid page row source")
  }
  if page.selected_row is Some(id) &&
    (id.trim() == "" || page.row_source is None) {
    return Err("selected row requires an ID and a page row source")
  }
  if page.presentation is Some(p) {
    guard p.id != "" &&
      page.screen.sheets.iter().any(s => s.id == p.id) &&
      p.on_dismiss is Object(payload) &&
      payload.length() == 1 &&
      payload.contains("event") else {
      return Err("invalid presented sheet or dismissal event")
    }
  }
  for id, key in page.sheet_rows {
    guard key != "" && page.screen.sheets.iter().any(s => s.id == id) else {
      return Err("invalid row source for sheet " + id)
    }
  }
  self.install_screen(page.screen, Some(page), styled~)
}

///|
fn UiSession::resolve_layout(
  self : UiSession,
  input : Json,
) -> Result[Json, String] {
  guard self.layout is Some(page) else {
    return Err("present a screen slice first")
  }
  let split = self.is_split()
  guard (self.sheet is None || split) && self.pending is None else {
    return Err("root hidden by modal")
  }
  guard input
    is {
      "width": Number(width, ..),
      "font_scale"? : scale,
      "reduce_motion"? : reduce,
      "elapsed_ms"? : elapsed,
      "since_previous_ms"? : previous,
      ..
    } &&
    width > 0.0 &&
    !width.is_inf() else {
    return Err("expected positive width")
  }
  let factor = match scale {
    None => 1.0
    Some(Number(v, ..)) if v > 0.0 && !v.is_inf() => v.max(1.0)
    _ => return Err("expected positive font_scale")
  }
  let reduced = match reduce {
    None => false
    Some(True) => true
    Some(False) => false
    _ => return Err("expected boolean reduce_motion")
  }
  let elapsed = match elapsed {
    None => None
    Some(Number(ms, ..)) if ms >= 0.0 && ms.is_finite() => Some(ms)
    _ => return Err("expected nonnegative elapsed_ms")
  }
  let since_previous_ms = match previous {
    None => None
    Some(Number(ms, ..)) if elapsed is Some(_) && ms >= 0.0 && ms.is_finite() =>
      Some(ms)
    _ => return Err("expected elapsed_ms and nonnegative since_previous_ms")
  }
  let metrics = page.measure_content(width, factor, reduced, split)
  let out = self.state()
  if page.navigation is Some(nav) {
    out["navigation"] = Json({ ..nav, rail_width: metrics.rail_width, })
  }
  if page.floating_bars is Some(bars) {
    out["floating_bars"] = Json(bars)
  }
  if page.route is Some(route) {
    out["route"] = Json(route)
    out["allows_exit"] = Json(page.allows_exit)
  }
  if page.motion_theme is Some(theme) {
    out["motion_theme"] = Json(theme)
  }
  if split {
    out["pane_width"] = Json(metrics.pane_width)
  }
  out["content_leading"] = Json(metrics.content_leading)
  out["content_width"] = Json(metrics.content_width)
  out["gap"] = Json(metrics.gap)
  let result : Array[Json] = []
  for group in metrics.groups {
    let item = Json(group)
    if elapsed is Some(ms) && item is Object(fields) {
      fields["frame"] = Json(group.motion.sample(ms, since_previous_ms?))
    }
    result.push(item)
  }
  out["groups"] = Json::array(result)
  Ok(Json::object(out))
}
