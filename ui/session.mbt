///|
/// A host-local interaction session for a single semantic screen. The
/// application owns checked values and selections. The session owns modal
/// presentation and fences commands against stale UI revisions.
pub struct UiSession {
  priv mut layout : UiLayout?
  priv mut styled : Bool
  priv mut screen : UiScreen?
  priv mut sheet : String?
  priv mut pending : PendingConfirmation?
  priv mut revision : Int64
  priv targets : Map[(String, String?), Target]
}

///|
priv struct PendingConfirmation {
  action : UiAction
  row : PendingRow?
}

///|
#derive(ToJson)
priv struct PendingRow {
  key : String
  index : Int32
  generation : Int32
  id : String
}

///|
priv enum InputSpec {
  TextInput(String, multiline~ : Bool, secure~ : Bool)
  SliderInput(value~ : Double, min~ : Double, max~ : Double)
  DateInput(value~ : String, mode~ : UiDateMode, min~ : String?, max~ : String?)
  ChoiceInput(selected~ : String?, values~ : Array[String], clearable~ : Bool)
  ReorderInput(ids~ : Array[String])
  SortInput(columns~ : Array[String])
  DragSourceInput(drag_type~ : String, payload~ : String)
  DropTargetInput(accepts~ : Array[String], on_drop~ : UiAction?)
}

///|
fn item_id(item : UiItem) -> String? {
  match item {
    Row(id~, ..)
    | TextField(id~, ..)
    | TextArea(id~, ..)
    | Toggle(id~, ..)
    | Picker(id~, ..)
    | Slider(id~, ..)
    | DatePicker(id~, ..)
    | Menu(id~, ..)
    | SearchPicker(id~, ..)
    | Table(id~, ..) => Some(id)
    Banner(b) => Some(b.id)
    Progress(p) => Some(p.id)
    Graphic(g) => Some(g.id)
    Button(b) => Some(b.id)
    Divider => None
  }
}

///|
priv enum TargetBinding {
  Trigger(UiAction)
  Input(InputSpec)
}

///|
priv struct Target {
  role : String
  label : UiText
  disabled : Bool
  selected : Bool?
  binding : TargetBinding
}

///|
/// Create an independent session with `let session = @ui.UiSession::new()`.
pub fn UiSession::new() -> UiSession {
  {
    screen: None,
    sheet: None,
    pending: None,
    revision: 0L,
    targets: Map([]),
    layout: None,
    styled: false,
  }
}

///|
/// Fork an independent session copy for read-only exploration.
pub fn UiSession::fork(self : UiSession) -> UiSession {
  {
    layout: self.layout,
    styled: self.styled,
    screen: self.screen,
    sheet: self.sheet,
    pending: self.pending,
    revision: self.revision,
    targets: self.targets.copy(),
  }
}

///|
/// Return the explicit light and dark appearance, when present. Native-only
/// screens leave their colors up to the host even when layout measurements
/// use fallback sizes.
pub fn UiSession::style(self : UiSession) -> UiStyle? {
  guard self.styled && self.layout is Some(page) else { return None }
  Some(page.style)
}

///|
fn UiSession::put_target(
  self : UiSession,
  id : String,
  option : String?,
  target : Target,
) -> Unit {
  self.targets[(id, option)] = target
}

///|
fn UiSession::get_target(
  self : UiSession,
  id : String,
  option : String?,
) -> Target? {
  self.targets.get((id, option))
}

///|
fn UiSession::add_button_target(self : UiSession, button : UiButton) -> Unit {
  self.put_target(button.id, None, {
    role: "button",
    label: button.label,
    disabled: button.disabled,
    selected: None,
    binding: Trigger(button.action),
  })
}

///|
fn UiSession::index(self : UiSession) -> Unit {
  self.targets.clear()
  guard self.screen is Some(screen) else { return }
  let mut sections = screen.sections
  if self.sheet is Some(id) {
    match screen.sheets.iter().find_first(fn(s) { s.id == id }) {
      Some(sheet) =>
        sections = if self.is_split() {
          sections + sheet.sections
        } else {
          sheet.sections
        }
      None => self.sheet = None
    }
  } else if self.layout is Some(page) {
    if page.popover is Some(pop) {
      sections = pop.sections
    } else if page.nav_stack is Some(ns) && !ns.entries.is_empty() {
      sections = ns.entries[ns.entries.length() - 1].sections
    }
  }
  let navigation = self.active_navigation()
  for section_index, section in sections {
    if section_index == 0 &&
      self.layout is Some(page) &&
      page.has_floating_toolbar() &&
      page.navigation is Some(nav) &&
      section.id == nav.section &&
      (self.sheet is None || self.is_split()) {
      continue
    }
    if section.reorderable && section.composition is None {
      let ids : Array[String] = []
      for item in section.items {
        if item_id(item) is Some(item_id_val) {
          ids.push(item_id_val)
        }
      }
      if !ids.is_empty() {
        self.put_target(section.id, None, {
          role: "reorder_list",
          label: section.header.unwrap_or(Literal(section.id)),
          disabled: false,
          selected: None,
          binding: Input(ReorderInput(ids~)),
        })
      }
    }
    if section.composition is Some(tree) {
      self.add_composition_modifier_targets(tree)
    }
    for item in section.items {
      match item {
        Button(b) if section_index == 0 &&
          navigation is Some(nav) &&
          nav.includes(b.id) =>
          self.put_target(b.id, None, {
            role: "destination",
            label: b.label,
            disabled: b.disabled,
            selected: Some(b.id == nav.selected),
            binding: Trigger(b.action),
          })
        Button(b) => self.add_button_target(b)
        Row(id~, title~, disabled~, action~, actions~, ..) => {
          if action is Some(a) {
            self.put_target(id, None, {
              role: "row",
              label: title,
              disabled,
              selected: None,
              binding: Trigger(a),
            })
          }
          for b in actions {
            self.put_target(b.id, None, {
              role: "row_action",
              label: b.label,
              disabled: disabled || b.disabled,
              selected: None,
              binding: Trigger(b.action),
            })
          }
        }
        TextField(id~, title~, value~, disabled~, secure~, on_submit~, ..) => {
          self.put_target(id, None, {
            role: "text_field",
            label: title,
            disabled,
            selected: None,
            binding: Input(TextInput(value, multiline=false, secure~)),
          })
          if on_submit is Some(submit) {
            self.put_target(id + ".$submit", None, {
              role: "submit",
              label: title,
              disabled,
              selected: None,
              binding: Trigger(submit),
            })
          }
        }
        TextArea(id~, title~, value~, disabled~, ..) =>
          self.put_target(id, None, {
            role: "text_area",
            label: title,
            disabled,
            selected: None,
            binding: Input(TextInput(value, multiline=true, secure=false)),
          })
        SearchPicker(
          id~,
          title~,
          selected~,
          options~,
          clearable~,
          disabled~,
          ..
        ) =>
          self.put_target(id, None, {
            role: "search_picker",
            label: title,
            disabled,
            selected: None,
            binding: Input(
              ChoiceInput(
                selected~,
                values=options.map(c => c.value),
                clearable~,
              ),
            ),
          })
        Toggle(id~, title~, checked~, action~, ..) =>
          self.put_target(id, None, {
            role: "toggle",
            label: title,
            disabled: false,
            selected: Some(checked),
            binding: Trigger(action),
          })
        Picker(id~, options~, selected~, ..) =>
          for option in options {
            self.put_target(id, Some(option.value), {
              role: "option",
              label: option.label,
              disabled: false,
              selected: Some(option.value == selected),
              binding: Trigger(option.action),
            })
          }
        Slider(id~, title~, value~, min~, max~, disabled~, ..) =>
          self.put_target(id, None, {
            role: "slider",
            label: title,
            disabled,
            selected: None,
            binding: Input(SliderInput(value~, min~, max~)),
          })
        DatePicker(id~, title~, value~, mode~, min~, max~, disabled~) =>
          self.put_target(id, None, {
            role: "date_picker",
            label: title,
            disabled,
            selected: None,
            binding: Input(DateInput(value~, mode~, min~, max~)),
          })
        Menu(id=_, title=_, icon=_, disabled~, actions~, ..) =>
          for b in actions {
            self.put_target(b.id, None, {
              role: "menu_item",
              label: b.label,
              disabled: disabled || b.disabled,
              selected: None,
              binding: Trigger(b.action),
            })
          }
        Table(id~, title~, columns~, rows~, ..) => {
          let sortable : Array[String] = []
          for col in columns {
            if col.sortable {
              sortable.push(col.id)
            }
          }
          if !sortable.is_empty() {
            self.put_target(id, None, {
              role: "table_sort",
              label: title,
              disabled: false,
              selected: None,
              binding: Input(SortInput(columns=sortable)),
            })
          }
          for row in rows {
            if row.action is Some(act) {
              let row_label = if !row.cells.is_empty() {
                row.cells[0]
              } else {
                Literal(row.id)
              }
              self.put_target(row.id, None, {
                role: "table_row",
                label: row_label,
                disabled: false,
                selected: None,
                binding: Trigger(act),
              })
            }
            for _, slot in row.cell_contents {
              self.add_composition_modifier_targets(slot.tree)
            }
          }
        }
        Banner(b) =>
          if b.retry_action is Some(action) {
            self.put_target(b.id, None, {
              role: "retry",
              label: match (b.retry_label, self.layout) {
                (Some(label), _) => label
                (_, Some({ labels: Some(labels), .. })) => Literal(labels.retry)
                _ => UiText::key("app.retry")
              },
              disabled: false,
              selected: None,
              binding: Trigger(action),
            })
          }
        Graphic(g) =>
          if g.chart is Some(chart) {
            for i, action in g.actions {
              self.put_target(g.id, Some(i.to_string()), {
                role: "chart_point",
                label: Literal(chart.tips[i].text),
                disabled: false,
                selected: None,
                binding: Trigger(action),
              })
            }
          }
        Divider | Progress(_) => ()
      }
    }
  }
  if self.sheet is None && self.layout is Some({ refresh: Some(r), .. }) {
    self.put_target("$refresh", None, {
      role: "refresh",
      label: UiText::key("app.refresh"),
      disabled: r.refreshing,
      selected: None,
      binding: Trigger(r.action),
    })
  }
  if self.sheet is None && self.layout is Some({ toast: Some(t), .. }) {
    if t.action is Some(btn) {
      self.put_target(btn.id, None, {
        role: "toast_action",
        label: btn.label,
        disabled: btn.disabled,
        selected: None,
        binding: Trigger(btn.action),
      })
    }
    if t.on_dismiss is Some(dismiss_act) {
      self.put_target("$toast_dismiss", None, {
        role: "toast_dismiss",
        label: UiText::key("app.done"),
        disabled: false,
        selected: None,
        binding: Trigger(dismiss_act),
      })
    }
  }
  if (self.sheet is None || self.is_split()) && self.layout is Some(page) {
    if page.search is Some(s) {
      let search_label = s.placeholder.unwrap_or(UiText::key("app.search"))
      self.put_target(s.id, None, {
        role: "search",
        label: search_label,
        disabled: s.disabled,
        selected: None,
        binding: Input(TextInput(s.value, multiline=false, secure=false)),
      })
      if s.on_submit is Some(submit_act) {
        self.put_target("$search_submit", None, {
          role: "search_submit",
          label: search_label,
          disabled: s.disabled,
          selected: None,
          binding: Trigger(submit_act),
        })
      }
    }
    for sc in page.shortcuts {
      self.put_target(sc.id, None, {
        role: "shortcut",
        label: sc.label.unwrap_or(Literal(sc.key)),
        disabled: false,
        selected: None,
        binding: Trigger(sc.action),
      })
    }
  }
}

///|
/// Validate a replacement before installing it. A new presentation invalidates
/// pending confirmations. A sheet survives when both screen and sheet IDs match.
/// Example: `guard session.present(screen) is Ok(_) else { return }`.
pub fn UiSession::present(
  self : UiSession,
  screen : UiScreen,
) -> Result[Unit, String] {
  self.install_screen(screen, None)
}

///|
fn UiSession::install_screen(
  self : UiSession,
  screen : UiScreen,
  layout : UiLayout?,
  styled~ : Bool = false,
) -> Result[Unit, String] {
  let selection = match layout {
    Some(page) => page.presentation
    None => None
  }
  let split = match selection {
    Some({ id, split: true, .. }) => Some(id)
    _ => None
  }
  let errors = audit_surfaces(screen, split, layout)
  if !errors.is_empty() {
    return Err(errors.join("\n"))
  }
  if selection is Some(p) {
    self.sheet = Some(p.id)
  } else if (self.screen is Some(previous) && previous.id != screen.id) ||
    self.layout is Some({ presentation: Some(_), .. }) {
    self.sheet = None
  }
  self.screen = Some(screen)
  self.layout = layout
  self.styled = styled
  self.pending = None
  self.revision += 1L
  self.index()
  Ok(())
}

///|
/// On slice removal call `session.clear()`. Keep the revision monotonic so
/// commands from a previous mount cannot be reused after the same ID returns.
pub fn UiSession::clear(self : UiSession) -> Unit {
  self.screen = None
  self.layout = None
  self.styled = false
  self.sheet = None
  self.pending = None
  self.targets.clear()
  self.revision += 1L
}

///|
fn UiSession::execute(self : UiSession, action : UiAction) -> Json? {
  let previous = self.sheet
  let mut event = action.event_json
  if action.dismiss_sheet {
    if event is None &&
      self.layout is Some({ presentation: Some(p), .. }) &&
      self.sheet == Some(p.id) {
      event = Some(p.on_dismiss)
    }
    self.sheet = None
  }
  if action.open_sheet is Some(id) {
    self.sheet = Some(id)
  }
  if self.sheet != previous {
    self.index()
  }
  event
}

///|
fn UiSession::is_split(self : UiSession) -> Bool {
  self.layout is Some({ presentation: Some({ split: true, id, .. }), .. }) &&
  self.sheet == Some(id)
}

///|
fn UiSession::active_source(self : UiSession, key? : Json) -> String? {
  guard self.pending is None && self.layout is Some(page) else { return None }
  // An explicit key can address the page only while it remains visible.
  if key is Some(String(k)) && self.is_split() && page.row_source == Some(k) {
    return Some(k)
  }
  match self.sheet {
    Some(id) => page.sheet_rows.get(id)
    None => page.row_source
  }
}

///|
fn UiSession::selected_row(self : UiSession) -> String? {
  guard self.pending is None &&
    (self.sheet is None || self.is_split()) &&
    self.layout is Some(page) else {
    return None
  }
  page.selected_row
}

///|
fn UiSession::row_selection(
  self : UiSession,
  key : String,
  id : String,
) -> Bool? {
  guard self.layout is Some(page) && page.row_source == Some(key) else {
    return None
  }
  self.selected_row().map(selected => selected == id)
}

///|
fn UiSession::active_navigation(self : UiSession) -> NavigationSpec? {
  if (self.sheet is None || self.is_split()) &&
    self.layout is Some(page) &&
    !page.has_floating_toolbar() {
    page.navigation
  } else {
    None
  }
}

///|
fn UiSession::state(self : UiSession) -> Map[String, Json] {
  let result : Map[String, Json] = {
    "ok": Json::boolean(true),
    "rev": Json::number(self.revision.to_double()),
    "screen": match self.screen {
      Some(screen) => Json::string(screen.id)
      None => Json::null()
    },
    "sheet": opt_to_json(self.sheet),
    "confirm": match self.pending {
      Some({ action: { confirm: Some(dialog), .. }, .. }) =>
        dialog.to_json_value()
      _ => Json::null()
    },
  }
  if self.pending is Some({ row: Some(address), .. }) {
    result["confirm_row"] = Json(address)
  }
  if self.active_source() is Some(key) {
    result["row_source"] = Json(key)
  }
  if self.selected_row() is Some(id) {
    result["selected_row"] = Json(id)
  }
  if self.pending is None && self.active_navigation() is Some(nav) {
    result["navigation"] = Json(nav)
  }
  if self.pending is None && self.is_split() && self.layout is Some(page) {
    result["split"] = true
    if page.row_source is Some(key) {
      result["page_row_source"] = Json(key)
    }
  }
  if self.pending is None && self.layout is Some(page) {
    if page.presentation is Some(p) && self.sheet == Some(p.id) &&
      p.placement != Modal {
      result["sheet_placement"] = Json::string(p.placement.to_wire())
    }
    if self.sheet is None {
      if page.popover is Some(pop) {
        result["popover"] = Json::string(pop.id)
        result["popover_anchor"] = Json::string(pop.anchor_id)
      }
      if page.nav_stack is Some(ns) && !ns.entries.is_empty() {
        result["nav_depth"] = Json(ns.entries.length())
        result["nav_top"] = Json::string(
          ns.entries[ns.entries.length() - 1].id,
        )
      }
    }
  }
  result
}

///|
fn Target::metadata(self : Target, id : String, option : String?) -> Json {
  Json::object({
    "id": Json::string(id),
    "option": opt_to_json(option),
    "role": Json::string(self.role),
    "label": self.label.to_json_value(),
    "disabled": Json::boolean(self.disabled),
    "selected": match self.selected {
      Some(v) => Json::boolean(v)
      None => Json::null()
    },
    "requires_confirmation": Json::boolean(
      self.binding is Trigger({ confirm: Some(_), .. }),
    ),
  })
}

///|
fn UiSession::lookup(
  self : UiSession,
  obj : Map[String, Json],
  cmd : String,
) -> Result[(String, String?, Target), String] {
  guard obj.get("id") is Some(String(id)) else {
    return Err("missing control id")
  }
  let option = match opt_str(obj, "option", cmd) {
    Ok(value) => value
    Err(msg) => return Err(msg)
  }
  guard self.pending is None && self.get_target(id, option) is Some(target) else {
    return Err("unknown or hidden control: " + id)
  }
  Ok((id, option, target))
}

///|
/// Inspect only currently reachable controls, omitting event payloads.
/// Example: `let snapshot = session.inspect_ui()`.
pub fn UiSession::inspect_ui(self : UiSession) -> Json {
  let out = self.state()
  let controls : Array[Json] = []
  if self.pending is None {
    for key, target in self.targets {
      controls.push(target.metadata(key.0, key.1))
    }
  }
  out["controls"] = Json::array(controls)
  let effects = self.collect_effects()
  if !effects.is_empty() {
    out["effects"] = Json::array(effects)
  }
  let custom_slots = self.collect_custom_slots()
  if !custom_slots.is_empty() {
    out["custom_slots"] = Json::array(custom_slots)
  }
  Json::object(out)
}

///|
fn UiSession::transition(
  self : UiSession,
  cmd : String,
  obj : Map[String, Json],
  read_row : ((String, Int32, Int32) -> Result[Json, String])?,
) -> Result[Json?, String] {
  guard self.screen is Some(_) else { return Err("no screen presented") }
  guard obj.get("rev") == Some(Json::number(self.revision.to_double())) else {
    return Err("stale or missing UI revision")
  }
  if self.pending is Some({ action, row, }) {
    guard cmd == "confirm" || cmd == "cancel" else {
      return Err("confirmation pending")
    }
    if cmd == "confirm" && row is Some(address) {
      guard read_row is Some(load) else { return Err("missing row reader") }
      let before = self.revision
      let raw = match load(address.key, address.index, address.generation) {
        Ok(raw) => raw
        Err(message) => return Err(message)
      }
      guard self.revision == before &&
        checked_row(raw, address.key, address.index, address.generation)
        is Some(Row(id~, disabled=false, action=Some(current), ..)) &&
        id == address.id &&
        current == action else {
        return Err("confirmation target changed")
      }
    }
    self.pending = None
    return Ok(if cmd == "confirm" { self.execute(action) } else { None })
  }
  match cmd {
    "dismiss" => {
      guard self.sheet is Some(_) else { return Err("no sheet presented") }
      Ok(
        self.execute({
          event_json: None,
          open_sheet: None,
          dismiss_sheet: true,
          confirm: None,
        }),
      )
    }
    "dismiss_popover" => {
      guard self.sheet is None && self.layout is Some({ popover: Some(pop), .. }) else {
        return Err("no popover presented")
      }
      if pop.on_dismiss.confirm is Some(_) {
        self.pending = Some({ action: pop.on_dismiss, row: None })
        Ok(None)
      } else {
        Ok(self.execute(pop.on_dismiss))
      }
    }
    "pop" => {
      guard self.sheet is None &&
        self.layout is Some({ popover: None, nav_stack: Some(ns), .. }) &&
        !ns.entries.is_empty() else {
        return Err("navigation stack is empty")
      }
      if ns.on_pop.confirm is Some(_) {
        self.pending = Some({ action: ns.on_pop, row: None })
        Ok(None)
      } else {
        Ok(self.execute(ns.on_pop))
      }
    }
    "drop" => {
      guard obj.get("source_id") is Some(String(source_id)) &&
        obj.get("target_id") is Some(String(target_id)) else {
        return Err("drop requires source_id and target_id")
      }
      guard self.get_target(source_id, None)
        is Some({ binding: Input(DragSourceInput(drag_type~, payload~)), .. }) else {
        return Err("unknown draggable source: " + source_id)
      }
      guard self.get_target(target_id, None)
        is Some({ binding: Input(DropTargetInput(accepts~, on_drop~)), .. }) else {
        return Err("unknown drop target: " + target_id)
      }
      guard accepts.contains(drag_type) else {
        return Err("drop target " + target_id + " does not accept " + drag_type)
      }
      if on_drop is Some(act) {
        if act.confirm is Some(_) {
          self.pending = Some({ action: act, row: None })
          Ok(None)
        } else {
          Ok(self.execute(act))
        }
      } else {
        Ok(
          Some(
            input_envelope(
              target_id,
              "drop",
              Json::object({
                "source_id": Json::string(source_id),
                "drag_type": Json::string(drag_type),
                "payload": Json::string(payload),
              }),
            ),
          ),
        )
      }
    }
    "activate" | "edit" => {
      let (id, _, target) = match self.lookup(obj, cmd) {
        Ok(value) => value
        Err(msg) => return Err(msg)
      }
      if target.unavailable() is Some(reason) {
        return Err(reason + id)
      }
      if cmd == "edit" {
        guard target.binding is Input(spec) else {
          return Err("not an editable control: " + id)
        }
        match spec {
          TextInput(_, multiline~, ..) => {
            guard obj.get("value") is Some(String(value)) else {
              return Err("expected text")
            }
            if !multiline && !single_line(value) {
              return Err("expected single-line text")
            }
            return Ok(
              Some(
                input_envelope(
                  id,
                  if multiline {
                    "text_area"
                  } else {
                    "text"
                  },
                  Json(if multiline { normalize_lines(value) } else { value }),
                ),
              ),
            )
          }
          SliderInput(min~, max~, ..) => {
            guard obj.get("value") is Some(Number(value, ..)) &&
              value.is_finite() else {
              return Err("expected finite slider number")
            }
            guard value >= min && value <= max else {
              return Err("slider value out of bounds: " + id)
            }
            return Ok(Some(input_envelope(id, "slider", Json::number(value))))
          }
          DateInput(mode~, min~, max~, ..) => {
            guard obj.get("value") is Some(String(value)) &&
              valid_date_value(value, mode) else {
              return Err("expected valid date value")
            }
            if (min is Some(lo) && value < lo) ||
              (max is Some(hi) && value > hi) {
              return Err("date value out of bounds: " + id)
            }
            return Ok(Some(input_envelope(id, "date", Json(value))))
          }
          ChoiceInput(values~, clearable~, ..) => {
            guard obj.get("value") is Some(String(value)) else {
              return Err("expected choice value")
            }
            guard (value == "" && clearable) || values.contains(value) else {
              return Err("unknown choice for " + id + ": " + value)
            }
            return Ok(Some(input_envelope(id, "choice", Json(value))))
          }
          ReorderInput(ids~) => {
            guard obj.get("value") is Some(Array(arr)) &&
              arr.length() == ids.length() else {
              return Err("reorder must supply every item id for " + id)
            }
            let remaining : Map[String, Bool] = Map([])
            for item_id in ids {
              remaining[item_id] = true
            }
            for raw in arr {
              guard raw is String(s) && remaining.contains(s) else {
                return Err("invalid reorder permutation for " + id)
              }
              remaining.remove(s)
            }
            return Ok(Some(input_envelope(id, "reorder", Json::array(arr))))
          }
          SortInput(columns~) => {
            guard obj.get("value") is Some(Object(s)) &&
              s.length() == 2 &&
              s.get("column") is Some(String(col)) &&
              columns.contains(col) &&
              s.get("direction") is Some(String(dir_wire)) &&
              UiSortDirection::from_wire(dir_wire) is Some(_) else {
              return Err("invalid sort payload for " + id)
            }
            return Ok(Some(input_envelope(id, "sort", Json::object(s))))
          }
          DragSourceInput(..) =>
            return Err("use drop command to drag source: " + id)
          DropTargetInput(accepts~, on_drop~) => {
            guard obj.get("value") is Some(Object(d)) &&
              d.get("payload") is Some(String(payload)) &&
              d.get("drag_type") is Some(String(drag_type)) &&
              accepts.contains(drag_type) else {
              return Err("invalid or unaccepted drop payload for " + id)
            }
            if on_drop is Some(act) {
              if act.confirm is Some(_) {
                self.pending = Some({ action: act, row: None })
                return Ok(None)
              }
              return Ok(self.execute(act))
            }
            let drop_obj : Map[String, Json] = {
              "payload": Json::string(payload),
              "drag_type": Json::string(drag_type),
            }
            if d.get("source_id") is Some(String(src)) && !src.trim().is_empty() {
              drop_obj["source_id"] = Json::string(src)
            }
            return Ok(Some(input_envelope(id, "drop", Json::object(drop_obj))))
          }
        }
      }
      guard target.binding is Trigger(action) else {
        return Err("use edit for input control: " + id)
      }
      if action.confirm is Some(_) {
        self.pending = Some({ action, row: None, })
        Ok(None)
      } else {
        Ok(self.execute(action))
      }
    }
    "confirm" | "cancel" => Err("no confirmation pending")
    _ => Err("unknown UI command: " + cmd)
  }
}

///|
fn UiSession::row_control(
  self : UiSession,
  input : Json,
  activate : Bool,
  read : ((String, Int32, Int32) -> Result[Json, String])?,
) -> Result[Json, String] {
  let requested = match input {
    { "key": key, .. } => Some(key)
    _ => None
  }
  guard self.active_source(key?=requested) is Some(source) && read is Some(load) else {
    return Err("no active row source")
  }
  guard input is { "key": String(key), "index": n, "generation": g, .. } &&
    key == source &&
    row_number(n, 0, 2147483647) is Some(index) &&
    row_number(g, 1, 2147483647) is Some(generation) else {
    return Err("invalid row address")
  }
  if activate {
    guard input is { "rev": rev, "id": String(_), .. } &&
      rev == Json::number(self.revision.to_double()) else {
      return Err("stale or missing row target")
    }
  }
  let before = self.revision
  let row = match load(key, index, generation) {
    Ok(json) => json
    Err(message) => return Err(message)
  }
  guard self.revision == before else {
    return Err("UI changed during row read")
  }
  guard checked_row(row, key, index, generation)
    is Some(Row(id~, title~, disabled~, action=Some(action), ..)) &&
    action.event_json is Some(event) else {
    return Err("not an interactive row")
  }
  if activate {
    guard !disabled && input is { "id": String(expected), .. } && expected == id else {
      return Err("row changed or disabled")
    }
    if action.confirm is Some(_) {
      self.pending = Some({
        action,
        row: Some({ key, index, generation, id, }),
      })
    }
    self.revision += 1L
    let out = self.state()
    if self.pending is None {
      out["event_json"] = event
    }
    return Ok(Json::object(out))
  }
  let target : Target = {
    role: "row",
    label: title,
    disabled,
    selected: self.row_selection(key, id),
    binding: Trigger(action),
  }
  let out = self.state()
  out["control"] = target.metadata(id, None)
  out["index"] = Json(index)
  out["generation"] = Json(generation)
  Ok(Json::object(out))
}

///|
/// Submit a revision-checked command. Dispatch the returned event_json only
/// when present. Errors leave modal state and revision intact.
/// For paged lists use `@rows.command` to supply the row and page readers.
///
/// ```mbt check
/// test {
///   let session = @ui.UiSession::new()
///   let button = @ui.ui_button(
///     "refresh",
///     Literal("Refresh"),
///     @ui.ui_dispatch({ "type": "refresh" }),
///   )
///   let screen = @ui.ui_screen("home", Literal("Home"), [
///     @ui.ui_section("main", [Button(button)]),
///   ])
///   assert_eq(session.present(screen), Ok(()))
///   let result = session.command({ "cmd": "activate", "id": "refresh", "rev": 1 })
///   assert_true(result is { "event_json": { "type": "refresh", .. }, .. })
/// }
/// ```
pub fn UiSession::command(
  self : UiSession,
  input : Json,
  read_row? : (String, Int32, Int32) -> Result[Json, String],
  read_page? : (String, Int32, Int32, Int32?) -> Result[Json, String],
) -> Json {
  let result = match input {
    Object(obj) =>
      match obj.get("cmd") {
        Some(String("inspect")) => return self.inspect_ui()
        Some(String("state")) => return Json::object(self.state())
        Some(String("actions")) =>
          match self.actions(obj, read_page) {
            Ok(result) => return result
            Err(message) => Err(message)
          }
        Some(String("content")) =>
          match self.content(obj) {
            Ok(result) => return result
            Err(message) => Err(message)
          }
        Some(String("rows")) =>
          match self.row_page(obj, read_page) {
            Ok(result) => return result
            Err(message) => Err(message)
          }
        Some(String("row_control" | "activate_row" as cmd)) =>
          match self.row_control(input, cmd == "activate_row", read_row) {
            Ok(result) => return result
            Err(message) => Err(message)
          }
        Some(String("layout")) =>
          match self.resolve_layout(input) {
            Ok(result) => return result
            Err(msg) => Err(msg)
          }
        Some(String("simulate_host_var")) =>
          match self.simulate_host_var(obj) {
            Ok(result) => return result
            Err(msg) => Err(msg)
          }
        Some(String("control")) =>
          match self.lookup(obj, "control") {
            Err(msg) => Err(msg)
            Ok((id, option, target)) => {
              let out = self.state()
              out["control"] = target.metadata(id, option)
              if target.binding is Input(spec) {
                match spec {
                  TextInput(_, secure=true, ..) => out["secure"] = true
                  TextInput(value, ..) | DateInput(value~, ..) =>
                    out["value"] = Json(value)
                  SliderInput(value~, ..) => out["value"] = Json::number(value)
                  ChoiceInput(selected~, ..) =>
                    out["value"] = opt_to_json(selected)
                  ReorderInput(ids~) =>
                    out["value"] = Json::array(ids.map(s => Json::string(s)))
                  SortInput(columns~) =>
                    out["value"] = Json::array(
                      columns.map(s => Json::string(s)),
                    )
                  DragSourceInput(drag_type~, payload~) =>
                    out["value"] = Json::object({
                      "drag_type": Json::string(drag_type),
                      "payload": Json::string(payload),
                    })
                  DropTargetInput(accepts~, ..) =>
                    out["value"] = Json::array(
                      accepts.map(s => Json::string(s)),
                    )
                }
              }
              return Json::object(out)
            }
          }
        Some(String(cmd)) => self.transition(cmd, obj, read_row)
        _ => Err("missing UI command")
      }
    _ => Err("expected UI command object")
  }
  match result {
    Err(error) =>
      Json::object({
        "ok": Json::boolean(false),
        "rev": Json::number(self.revision.to_double()),
        "error": Json::string(error),
      })
    Ok(event) => {
      self.revision += 1L
      let out = self.state()
      if event is Some(payload) {
        out["event_json"] = payload
      }
      Json::object(out)
    }
  }
}

///|
fn UiSession::add_composition_modifier_targets(
  self : UiSession,
  node : NodeSpec,
) -> Unit {
  if node.modifiers is Some(mods) {
    let mut a11y_label : UiText? = None
    for m in mods {
      if m.kind == "accessibility" && m.label is Some(raw) {
        if UiText::from_json_value(raw) is Ok(lbl) {
          a11y_label = Some(lbl)
        }
      }
    }
    for m in mods {
      match m.kind {
        "on_tap" =>
          if (m.id, m.action) is (Some(id), Some(act_json)) {
            if UiAction::from_json_value(act_json) is Ok(act) {
              self.put_target(id, None, {
                role: "tap",
                label: a11y_label.unwrap_or(Literal(id)),
                disabled: false,
                selected: None,
                binding: Trigger(act),
              })
            }
          }
        "context_menu" =>
          if m.actions is Some(arr) {
            for raw in arr {
              if UiButton::from_json_value(raw) is Ok(btn) {
                self.put_target(btn.id, None, {
                  role: "context_menu_item",
                  label: btn.label,
                  disabled: btn.disabled,
                  selected: None,
                  binding: Trigger(btn.action),
                })
              }
            }
          }
        "swipe_actions" => {
          for side in [m.leading_actions, m.trailing_actions] {
            if side is Some(arr) {
              for raw in arr {
                if UiButton::from_json_value(raw) is Ok(btn) {
                  self.put_target(btn.id, None, {
                    role: "swipe_action",
                    label: btn.label,
                    disabled: btn.disabled,
                    selected: None,
                    binding: Trigger(btn.action),
                  })
                }
              }
            }
          }
        }
        "draggable" =>
          if (m.id, m.drag_type, m.payload) is (Some(id), Some(drag_type), Some(payload)) {
            self.put_target(id, None, {
              role: "draggable",
              label: a11y_label.unwrap_or(Literal(id)),
              disabled: false,
              selected: None,
              binding: Input(DragSourceInput(drag_type~, payload~)),
            })
          }
        "drop_target" =>
          if (m.id, m.accepts) is (Some(id), Some(accepts)) {
            let on_drop : UiAction? = match m.action {
              Some(raw_act) =>
                match UiAction::from_json_value(raw_act) {
                  Ok(act) => Some(act)
                  Err(_) => None
                }
              None => None
            }
            self.put_target(id, None, {
              role: "drop_target",
              label: a11y_label.unwrap_or(Literal(id)),
              disabled: false,
              selected: None,
              binding: Input(DropTargetInput(accepts~, on_drop~)),
            })
          }
        _ => ()
      }
    }
  }
  for child in node.children {
    self.add_composition_modifier_targets(child)
  }
}

///|
fn UiSession::active_sections(self : UiSession) -> Array[UiSection] {
  guard self.screen is Some(screen) else { return [] }
  if self.sheet is Some(id) {
    match screen.sheets.iter().find_first(fn(s) { s.id == id }) {
      Some(sheet) =>
        if self.is_split() {
          screen.sections + sheet.sections
        } else {
          sheet.sections
        }
      None => screen.sections
    }
  } else if self.layout is Some(page) {
    if page.popover is Some(pop) {
      pop.sections
    } else if page.nav_stack is Some(ns) && !ns.entries.is_empty() {
      ns.entries[ns.entries.length() - 1].sections
    } else {
      screen.sections
    }
  } else {
    screen.sections
  }
}

///|
fn collect_node_effects(node : NodeSpec, out : Array[Json]) -> Unit {
  if node.modifiers is Some(mods) {
    for m in mods {
      if m.kind == "effect" && m.id is Some(id) {
        let uniforms : Array[Json] = match m.uniforms {
          Some(us) => us.map(u => Json(u))
          None => []
        }
        let bindings_count = match m.bindings {
          Some(bs) => bs.length()
          None => 0
        }
        out.push(
          Json::object({
            "id": Json::string(id),
            "uniforms": Json::array(uniforms),
            "bindings_count": Json::number(bindings_count.to_double()),
          }),
        )
      }
    }
  }
  for child in node.children {
    collect_node_effects(child, out)
  }
}

///|
fn UiSession::collect_effects(self : UiSession) -> Array[Json] {
  let out : Array[Json] = []
  for section in self.active_sections() {
    if section.composition is Some(tree) {
      collect_node_effects(tree, out)
    }
  }
  out
}

///|
fn collect_node_custom_slots(
  node : NodeSpec,
  items : Array[UiItem],
  out : Array[Json],
) -> Unit {
  if node.kind == "custom" && node.custom is Some(spec) {
    let fallback_text : String? = if node.slot >= 0 && node.slot < items.length() {
      match items[node.slot] {
        Row(title~, ..) => {
          let text = match title {
            Literal(s) => s
            Key(k, _) => k
            Rich(rich) => rich.spans.map(sp => sp.text).join("")
          }
          if text == "" { None } else { Some(text) }
        }
        _ => None
      }
    } else {
      None
    }
    let entry : Map[String, Json] = {
      "id": Json::string(spec.id),
      "slice": Json::string(spec.slice),
      "ratio": Json::number(spec.ratio),
      "has_fallback": Json(fallback_text is Some(_)),
    }
    if fallback_text is Some(t) {
      entry["fallback"] = Json::string(t)
    }
    out.push(Json::object(entry))
  }
  for child in node.children {
    collect_node_custom_slots(child, items, out)
  }
}

///|
fn UiSession::collect_custom_slots(self : UiSession) -> Array[Json] {
  let out : Array[Json] = []
  for section in self.active_sections() {
    if section.composition is Some(tree) {
      collect_node_custom_slots(tree, section.items, out)
    }
  }
  out
}

///|
fn eval_node_host_bindings(
  node : NodeSpec,
  vars : Map[String, Double],
  out : Array[Json],
) -> Unit {
  if node.modifiers is Some(mods) {
    for m in mods {
      match m.kind {
        "host_bind" =>
          if m.bindings is Some(bs) {
            for b in bs {
              let key = b.source.key()
              let input = vars.get(key).unwrap_or(0.0)
              let value = b.expr.eval(input)
              out.push(
                Json::object({
                  "source": Json::string(key),
                  "input": Json::number(input),
                  "target": Json::string(b.target),
                  "value": Json::number(value),
                }),
              )
            }
          }
        "effect" =>
          if m.bindings is Some(bs) {
            let effect_id = m.id.unwrap_or("")
            for b in bs {
              let key = b.source.key()
              let input = vars.get(key).unwrap_or(0.0)
              let value = b.expr.eval(input)
              out.push(
                Json::object({
                  "source": Json::string(key),
                  "input": Json::number(input),
                  "target": Json::string(b.target),
                  "value": Json::number(value),
                  "effect_id": Json::string(effect_id),
                }),
              )
            }
          }
        _ => ()
      }
    }
  }
  for child in node.children {
    eval_node_host_bindings(child, vars, out)
  }
}

///|
fn UiSession::simulate_host_var(
  self : UiSession,
  obj : Map[String, Json],
) -> Result[Json, String] {
  guard self.screen is Some(_) else { return Err("no screen presented") }
  let vars : Map[String, Double] = Map([])
  match obj.get("vars") {
    None | Some(Null) => ()
    Some(Object(map)) =>
      for k, v in map {
        match v {
          Number(n, ..) if n.is_finite() => vars[k] = n
          _ => return Err("expected finite number for vars." + k)
        }
      }
    Some(_) => return Err("expected object for vars")
  }
  let targets : Array[Json] = []
  for section in self.active_sections() {
    if section.composition is Some(tree) {
      eval_node_host_bindings(tree, vars, targets)
    }
  }
  let out = self.state()
  out["targets"] = Json::array(targets)
  Ok(Json::object(out))
}
