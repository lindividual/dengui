///| Static verification, i18n key collection, and action lookup helpers for `dengui/ui`.

///|
fn text_is_empty(text : UiText) -> Bool {
  match text {
    Literal(s) => s.trim() == ""
    Key(k, _) => k.trim() == ""
  }
}

///|
fn push_key_from_text(
  text : UiText,
  out : Array[String],
  seen : Map[String, Bool],
) -> Unit {
  match text {
    Key(k, _) =>
      if !seen.contains(k) {
        seen[k] = true
        out.push(k)
      }
    Literal(_) => ()
  }
}

///|
fn collect_keys_opt_text(
  opt : UiText?,
  out : Array[String],
  seen : Map[String, Bool],
) -> Unit {
  if opt is Some(t) {
    push_key_from_text(t, out, seen)
  }
}

///|
fn collect_keys_action(
  action : UiAction,
  out : Array[String],
  seen : Map[String, Bool],
) -> Unit {
  if action.confirm is Some(c) {
    push_key_from_text(c.title, out, seen)
    collect_keys_opt_text(c.body, out, seen)
    push_key_from_text(c.confirm_label, out, seen)
    collect_keys_opt_text(c.cancel_label, out, seen)
  }
}

///|
fn collect_keys_button(
  btn : UiButton,
  out : Array[String],
  seen : Map[String, Bool],
) -> Unit {
  push_key_from_text(btn.label, out, seen)
  collect_keys_action(btn.action, out, seen)
}

///|
fn collect_keys_section(
  sec : UiSection,
  out : Array[String],
  seen : Map[String, Bool],
) -> Unit {
  collect_keys_opt_text(sec.header, out, seen)
  collect_keys_opt_text(sec.footer, out, seen)
  for item in sec.items {
    match item {
      Hero(h) => {
        push_key_from_text(h.title, out, seen)
        collect_keys_opt_text(h.subtitle, out, seen)
        if h.primary_action is Some(b) {
          collect_keys_button(b, out, seen)
        }
        if h.secondary_action is Some(b) {
          collect_keys_button(b, out, seen)
        }
      }
      Row(title~, subtitle~, value~, ..) => {
        push_key_from_text(title, out, seen)
        collect_keys_opt_text(subtitle, out, seen)
        collect_keys_opt_text(value, out, seen)
      }
      ActionRow(title~, subtitle~, value~, accessory~, action~, ..) => {
        push_key_from_text(title, out, seen)
        collect_keys_opt_text(subtitle, out, seen)
        collect_keys_opt_text(value, out, seen)
        if accessory is Badge(btext) {
          push_key_from_text(btext, out, seen)
        }
        collect_keys_action(action, out, seen)
      }
      TextField(title~, placeholder~, ..)
      | TextArea(title~, placeholder~, ..) => {
        push_key_from_text(title, out, seen)
        collect_keys_opt_text(placeholder, out, seen)
      }
      Toggle(title~, subtitle~, action~, ..) => {
        push_key_from_text(title, out, seen)
        collect_keys_opt_text(subtitle, out, seen)
        collect_keys_action(action, out, seen)
      }
      Picker(title~, options~, ..) => {
        push_key_from_text(title, out, seen)
        for opt in options {
          push_key_from_text(opt.label, out, seen)
          collect_keys_action(opt.action, out, seen)
        }
      }
      Banner(b) => {
        push_key_from_text(b.text, out, seen)
        collect_keys_opt_text(b.retry_label, out, seen)
        if b.retry_action is Some(a) {
          collect_keys_action(a, out, seen)
        }
      }
      Graphic(g) => {
        push_key_from_text(g.title, out, seen)
        push_key_from_text(g.summary, out, seen)
        for action in g.actions {
          collect_keys_action(action, out, seen)
        }
      }
      Progress(p) => {
        push_key_from_text(p.title, out, seen)
        push_key_from_text(p.label, out, seen)
      }
      MetricStrip(items~, ..) =>
        for m in items {
          push_key_from_text(m.label, out, seen)
          push_key_from_text(m.value, out, seen)
        }
      Button(b) => collect_keys_button(b, out, seen)
      EmptyState(title~, body~, action~, ..) => {
        push_key_from_text(title, out, seen)
        push_key_from_text(body, out, seen)
        if action is Some(b) {
          collect_keys_button(b, out, seen)
        }
      }
      Divider => ()
    }
  }
}

///|
/// Collect all distinct `UiText::Key` keys referenced anywhere in `screen` (including sheets).
pub fn collect_i18n_keys(screen : UiScreen) -> Array[String] {
  let out : Array[String] = []
  let seen : Map[String, Bool] = Map([])
  push_key_from_text(screen.title, out, seen)
  for sec in screen.sections {
    collect_keys_section(sec, out, seen)
  }
  for sheet in screen.sheets {
    push_key_from_text(sheet.title, out, seen)
    for sec in sheet.sections {
      collect_keys_section(sec, out, seen)
    }
  }
  out
}

///|
fn action_matches_event(action : UiAction, event_type : String) -> Bool {
  match action.event_json {
    Some(Object(m)) =>
      match m.get("type") {
        Some(String(t)) => t == event_type
        _ => false
      }
    _ => false
  }
}

///|
fn find_action_in_sections(
  sections : Array[UiSection],
  event_type : String,
) -> UiAction? {
  for sec in sections {
    for item in sec.items {
      match item {
        Hero(h) => {
          if h.primary_action is Some(b) &&
            action_matches_event(b.action, event_type) {
            return Some(b.action)
          }
          if h.secondary_action is Some(b) &&
            action_matches_event(b.action, event_type) {
            return Some(b.action)
          }
        }
        ActionRow(action~, ..) =>
          if action_matches_event(action, event_type) {
            return Some(action)
          }
        Toggle(action~, ..) =>
          if action_matches_event(action, event_type) {
            return Some(action)
          }
        Graphic(g) =>
          for action in g.actions {
            if action_matches_event(action, event_type) {
              return Some(action)
            }
          }
        Picker(options~, ..) =>
          for opt in options {
            if action_matches_event(opt.action, event_type) {
              return Some(opt.action)
            }
          }
        Banner(b) =>
          if b.retry_action is Some(a) && action_matches_event(a, event_type) {
            return Some(a)
          }
        Button(b) =>
          if action_matches_event(b.action, event_type) {
            return Some(b.action)
          }
        EmptyState(action=Some(b), ..) =>
          if action_matches_event(b.action, event_type) {
            return Some(b.action)
          }
        _ => ()
      }
    }
  }
  None
}

///|
/// Find the first `UiAction` in `screen` (or its sheets) dispatching `{"type": event_type}`.
pub fn find_action(screen : UiScreen, event_type : String) -> UiAction? {
  if find_action_in_sections(screen.sections, event_type) is Some(a) {
    return Some(a)
  }
  for sheet in screen.sheets {
    if find_action_in_sections(sheet.sections, event_type) is Some(a) {
      return Some(a)
    }
  }
  None
}

///|
/// Defer path formatting until a validation failure needs it.
#inline
fn audit_action_valid(
  action : UiAction,
  sheet_ids : Map[String, Bool],
  ctx : () -> String,
  errors : Array[String],
) -> Unit {
  if (action.event_json is None || action.event_json is Some(Null)) &&
    action.open_sheet is None &&
    !action.dismiss_sheet {
    errors.push(
      ctx() + ": action must dispatch an event or open/dismiss a sheet",
    )
  }
  if action.open_sheet is Some(sid) && !sheet_ids.contains(sid) {
    errors.push(ctx() + ": open_sheet references unknown sheet '" + sid + "'")
  }
  if action.confirm is Some(c) &&
    (text_is_empty(c.title) || text_is_empty(c.confirm_label)) {
    errors.push(ctx() + ": confirmation needs a title and an explicit label")
  }
}

///|
fn audit_id(
  id : String,
  seen : Map[String, Bool],
  ctx : String,
  errors : Array[String],
) -> Unit {
  if id.trim() == "" {
    errors.push(ctx + ": empty identifier")
  } else if seen.contains(id) {
    errors.push(ctx + ": duplicate identifier '" + id + "'")
  }
  seen[id] = true
}

///|
#inline
fn audit_icon(icon : UiIcon?, ctx : String, errors : Array[String]) -> Unit {
  if icon is Some(ic) && !ic.valid() {
    errors.push(ctx + ": invalid icon specification")
  }
}

///|
fn audit_button(
  btn : UiButton,
  sheet_ids : Map[String, Bool],
  ctx : String,
  errors : Array[String],
) -> Unit {
  audit_icon(btn.icon, ctx + ".button(" + btn.id + ")", errors)
  if btn.role is Destructive && btn.action.confirm is None {
    errors.push(
      ctx + ".button(" + btn.id + "): destructive button missing confirm dialog",
    )
  }
  audit_action_valid(
    btn.action,
    sheet_ids,
    () => ctx + ".button(" + btn.id + ")",
    errors,
  )
}

///|
fn audit_sections(
  sections : Array[UiSection],
  sheet_ids : Map[String, Bool],
  scope : String,
  errors : Array[String],
  ids : Map[String, Bool],
) -> Unit {
  let section_ids : Map[String, Bool] = Map([])
  for sec in sections {
    let sctx = scope + ".section(" + sec.id + ")"
    audit_id(sec.id, section_ids, scope + ".sections", errors)
    if sec.items.is_empty() {
      errors.push(sctx + ": empty section is disallowed")
    }
    for item in sec.items {
      match item {
        Row(id~, icon~, ..) => {
          audit_id(id, ids, sctx, errors)
          audit_icon(icon, sctx + ".row(" + id + ")", errors)
        }
        MetricStrip(id~, ..) => audit_id(id, ids, sctx, errors)
        ActionRow(id~, icon~, tone~, action~, ..) => {
          audit_id(id, ids, sctx, errors)
          audit_icon(icon, sctx + ".action_row(" + id + ")", errors)
          if tone is Destructive && action.confirm is None {
            errors.push(
              sctx +
              ".action_row(" +
              id +
              "): destructive action_row missing confirm dialog",
            )
          }
          audit_action_valid(
            action,
            sheet_ids,
            () => sctx + ".action_row(" + id + ")",
            errors,
          )
        }
        Toggle(id~, action~, ..) => {
          audit_id(id, ids, sctx, errors)
          audit_action_valid(
            action,
            sheet_ids,
            () => sctx + ".toggle(" + id + ")",
            errors,
          )
        }
        TextField(id~, title~, value~, ..) => {
          audit_id(id, ids, sctx, errors)
          if text_is_empty(title) {
            errors.push(
              sctx + ".text_field(" + id + "): missing accessible label",
            )
          }
          if !single_line(value) {
            errors.push(
              sctx + ".text_field(" + id + "): expected a single line",
            )
          }
        }
        TextArea(id~, title~, value~, min_lines~, max_lines~, ..) => {
          audit_id(id, ids, sctx, errors)
          if text_is_empty(title) {
            errors.push(
              sctx + ".text_area(" + id + "): missing accessible label",
            )
          }
          if min_lines < 1 ||
            max_lines < 2 ||
            min_lines > max_lines ||
            max_lines > 64 {
            errors.push(sctx + ".text_area(" + id + "): invalid line bounds")
          }
          if value.contains("\r") {
            errors.push(sctx + ".text_area(" + id + "): use LF line breaks")
          }
        }
        Picker(id~, selected~, options~, ..) => {
          audit_id(id, ids, sctx, errors)
          let pctx = sctx + ".picker(" + id + ")"
          if options.length() < 2 {
            errors.push(pctx + ": picker must have at least 2 options")
          }
          let mut found = false
          let values : Map[String, Bool] = Map([])
          for opt in options {
            audit_id(opt.value, values, pctx, errors)
            if opt.value == selected {
              found = true
            }
            audit_action_valid(
              opt.action,
              sheet_ids,
              () => pctx + ".option(" + opt.value + ")",
              errors,
            )
          }
          if !found {
            errors.push(
              pctx + ": selected value '" + selected + "' not found in options",
            )
          }
        }
        EmptyState(id~, icon~, action~, ..) => {
          audit_id(id, ids, sctx, errors)
          audit_icon(icon, sctx + ".empty_state(" + id + ")", errors)
          if action is Some(button) {
            audit_id(button.id, ids, sctx, errors)
            audit_button(button, sheet_ids, sctx + ".empty_state", errors)
          }
        }
        Hero(h) => {
          audit_id(h.id, ids, sctx, errors)
          let hctx = sctx + ".hero(" + h.id + ")"
          audit_icon(h.icon, hctx, errors)
          if h.primary_action is Some(button) {
            audit_id(button.id, ids, sctx, errors)
            audit_button(button, sheet_ids, hctx, errors)
          }
          if h.secondary_action is Some(button) {
            audit_id(button.id, ids, sctx, errors)
            audit_button(button, sheet_ids, hctx, errors)
          }
        }
        Progress(p) => audit_id(p.id, ids, sctx, errors)
        Graphic(g) => {
          audit_id(g.id, ids, sctx, errors)
          for action in g.actions {
            audit_action_valid(
              action,
              sheet_ids,
              () => sctx + ".chart(" + g.id + ")",
              errors,
            )
          }
        }
        Banner(b) => {
          audit_id(b.id, ids, sctx, errors)
          audit_icon(b.icon, sctx + ".banner(" + b.id + ")", errors)
          if b.retry_action is Some(a) {
            audit_action_valid(
              a,
              sheet_ids,
              () => sctx + ".banner(" + b.id + ")",
              errors,
            )
          }
        }
        Button(b) => {
          audit_id(b.id, ids, sctx, errors)
          audit_button(b, sheet_ids, sctx, errors)
        }
        Divider => ()
      }
    }
  }
}

///|
/// Verify structural and UX safety invariants on a `UiScreen`.
/// Returns an empty array when valid, or human-readable violation strings.
pub fn audit_safety(screen : UiScreen) -> Array[String] {
  audit_surfaces(screen, None)
}

///|
// Only controls visible at the same time share an address space.
fn audit_surfaces(screen : UiScreen, split : String?) -> Array[String] {
  let errors : Array[String] = []
  if screen.id.trim() == "" {
    errors.push("screen: empty identifier")
  }
  if text_is_empty(screen.title) {
    errors.push("screen(" + screen.id + "): empty title")
  }
  let sheet_ids : Map[String, Bool] = Map([])
  for sheet in screen.sheets {
    audit_id(sheet.id, sheet_ids, "screen(" + screen.id + ").sheets", errors)
  }
  let page_ids = Map([])
  audit_sections(
    screen.sections,
    sheet_ids,
    "screen(" + screen.id + ")",
    errors,
    page_ids,
  )
  for sheet in screen.sheets {
    if text_is_empty(sheet.title) {
      errors.push("sheet(" + sheet.id + "): empty title")
    }
    let ids = if split == Some(sheet.id) { page_ids } else { Map([]) }
    audit_sections(
      sheet.sections,
      sheet_ids,
      "sheet(" + sheet.id + ")",
      errors,
      ids,
    )
  }
  errors
}
