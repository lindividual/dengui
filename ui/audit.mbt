///|
fn text_is_empty(text : UiText) -> Bool {
  match text {
    Literal(s) => s.trim() == ""
    Key(k, _) => k.trim() == ""
    Rich(r) => r.spans.iter().all(fn(sp) { sp.text.trim() == "" })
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
    Literal(_) | Rich(_) => ()
  }
}

///|
fn visit_action_texts(action : UiAction, f : (UiText) -> Unit) -> Unit {
  if action.confirm is Some(c) {
    f(c.title)
    if c.body is Some(b) {
      f(b)
    }
    f(c.confirm_label)
    if c.cancel_label is Some(cl) {
      f(cl)
    }
  }
}

///|
fn visit_button_texts(btn : UiButton, f : (UiText) -> Unit) -> Unit {
  f(btn.label)
  visit_action_texts(btn.action, f)
}

///|
fn visit_opt_text(opt : UiText?, f : (UiText) -> Unit) -> Unit {
  if opt is Some(t) {
    f(t)
  }
}

///|
fn visit_opt_action(opt : UiAction?, f : (UiAction) -> Unit) -> Unit {
  if opt is Some(a) {
    f(a)
  }
}

///|
fn visit_item_actions(item : UiItem, f : (UiAction) -> Unit) -> Unit {
  match item {
    Row(action~, actions~, ..) => {
      visit_opt_action(action, f)
      for b in actions {
        f(b.action)
      }
    }
    Toggle(action~, ..) => f(action)
    TextField(on_submit~, ..) => visit_opt_action(on_submit, f)
    Graphic(g) =>
      for a in g.actions {
        f(a)
      }
    Picker(options~, ..) =>
      for opt in options {
        f(opt.action)
      }
    Menu(actions~, ..) =>
      for b in actions {
        f(b.action)
      }
    Table(rows~, ..) =>
      for row in rows {
        visit_opt_action(row.action, f)
      }
    Banner(b) => visit_opt_action(b.retry_action, f)
    Button(b) => f(b.action)
    TextArea(..)
    | SearchPicker(..)
    | Slider(..)
    | DatePicker(..)
    | Progress(_)
    | Divider => ()
  }
}

///|
fn visit_section_texts(sec : UiSection, f : (UiText) -> Unit) -> Unit {
  visit_opt_text(sec.header, f)
  visit_opt_text(sec.footer, f)
  for item in sec.items {
    match item {
      Row(title~, subtitle~, value~, accessory~, ..) => {
        f(title)
        visit_opt_text(subtitle, f)
        visit_opt_text(value, f)
        if accessory is Badge(bt) {
          f(bt)
        }
      }
      TextField(title~, placeholder~, error~, ..)
      | TextArea(title~, placeholder~, error~, ..) => {
        f(title)
        visit_opt_text(placeholder, f)
        visit_opt_text(error, f)
      }
      SearchPicker(title~, placeholder~, options~, ..) => {
        f(title)
        visit_opt_text(placeholder, f)
        for c in options {
          f(c.label)
          visit_opt_text(c.detail, f)
        }
      }
      Toggle(title~, subtitle~, ..) => {
        f(title)
        visit_opt_text(subtitle, f)
      }
      Picker(title~, options~, ..) => {
        f(title)
        for opt in options {
          f(opt.label)
        }
      }
      Slider(title~, label~, ..) => {
        f(title)
        visit_opt_text(label, f)
      }
      DatePicker(title~, ..) => f(title)
      Menu(title~, actions~, ..) => {
        f(title)
        for b in actions {
          f(b.label)
        }
      }
      Table(title~, columns~, rows~, ..) => {
        f(title)
        for col in columns {
          f(col.title)
        }
        for row in rows {
          for cell in row.cells {
            f(cell)
          }
        }
      }
      Banner(b) => {
        f(b.text)
        visit_opt_text(b.retry_label, f)
      }
      Graphic(g) => {
        f(g.title)
        f(g.summary)
      }
      Progress(p) => {
        f(p.title)
        f(p.label)
      }
      Button(b) => visit_button_texts(b, f)
      Divider => ()
    }
    match item {
      Button(_) => ()
      _ => visit_item_actions(item, a => visit_action_texts(a, f))
    }
  }
}

///|
pub fn collect_i18n_keys(screen : UiScreen) -> Array[String] {
  let out : Array[String] = []
  let seen : Map[String, Bool] = Map([])
  let push = (text : UiText) => push_key_from_text(text, out, seen)
  push(screen.title)
  for sec in screen.sections {
    visit_section_texts(sec, push)
  }
  for sheet in screen.sheets {
    push(sheet.title)
    for sec in sheet.sections {
      visit_section_texts(sec, push)
    }
  }
  out
}

///|
fn action_matches_event(action : UiAction, event_type : String) -> Bool {
  action.event_json is Some(Object({ "type": String(t), .. })) &&
  t == event_type
}

///|
fn find_action_in_sections(
  sections : Array[UiSection],
  event_type : String,
) -> UiAction? {
  let mut found : UiAction? = None
  for sec in sections {
    for item in sec.items {
      visit_item_actions(item, a => {
        if found is None && action_matches_event(a, event_type) {
          found = Some(a)
        }
      })
      if found is Some(_) {
        return found
      }
    }
  }
  found
}

///|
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
fn audit_table_shape(
  title : UiText,
  columns : Array[UiTableColumn],
  rows : Array[UiTableRow],
  sort : UiTableSort?,
  tctx : String,
  errors : Array[String],
) -> Unit {
  if text_is_empty(title) {
    errors.push(tctx + ": missing accessible label")
  }
  if columns.is_empty() || columns.length() > table_max_columns {
    errors.push(tctx + ": invalid column count")
  }
  let col_ids : Map[String, Bool] = Map([])
  let sortable_cols : Map[String, Bool] = Map([])
  for col in columns {
    audit_id(col.id, col_ids, tctx + ".columns", errors)
    if col.sortable {
      if !single_line(col.id) {
        errors.push(tctx + ": sortable column IDs must be single-line")
      }
      sortable_cols[col.id] = true
    }
    if col.width is Some(w) &&
      (w < table_min_col_width || w > table_max_col_width) {
      errors.push(tctx + ".column(" + col.id + "): invalid width")
    }
  }
  if rows.length() > table_max_rows {
    errors.push(tctx + ": too many rows")
  }
  let row_ids : Map[String, Bool] = Map([])
  for row in rows {
    audit_id(row.id, row_ids, tctx + ".rows", errors)
    if row.cells.length() != columns.length() {
      errors.push(
        tctx + ".row(" + row.id + "): cell count does not match column count",
      )
    }
  }
  if sort is Some(s) && !sortable_cols.contains(s.column) {
    errors.push(
      tctx + ": sort column '" + s.column + "' is missing or not sortable",
    )
  }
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
    if sec.sticky_header && sec.header is None {
      errors.push(sctx + ": sticky header requires a header")
    }
    if sec.reorderable {
      audit_id(sec.id, ids, sctx, errors)
      if sec.composition is Some(_) {
        errors.push(sctx + ": reorderable section cannot use composition")
      }
      for item in sec.items {
        match item_id(item) {
          None =>
            errors.push(sctx + ": reorderable section items must have IDs")
          Some(id) =>
            if !single_line(id) {
              errors.push(sctx + ": reorderable item IDs must be single-line")
            }
        }
      }
    }
    if sec.grid is Some(g) {
      if sec.composition is Some(_) {
        errors.push(sctx + ": grid section cannot use composition")
      }
      if sec.reorderable {
        errors.push(sctx + ": grid section cannot be reorderable")
      }
      if g.columns is None && g.min_width is None {
        errors.push(sctx + ": grid requires columns or min_width")
      }
      if g.columns is Some(c) && (c < 1 || c > 12) {
        errors.push(sctx + ": grid columns must be in 1..12")
      }
      if g.min_width is Some(w) && (w < 40 || w > 1200) {
        errors.push(sctx + ": grid min_width must be in 40..1200")
      }
      if g.spacing < 0 || g.spacing > 64 {
        errors.push(sctx + ": grid spacing must be in 0..64")
      }
    }
    for item in sec.items {
      match item {
        Row(id~, icon~, tone~, action~, actions~, ..) => {
          audit_id(id, ids, sctx, errors)
          audit_icon(icon, sctx + ".row(" + id + ")", errors)
          if action is Some(a) {
            if tone is Destructive && a.confirm is None {
              errors.push(
                sctx +
                ".row(" +
                id +
                "): destructive row missing confirm dialog",
              )
            }
            audit_action_valid(
              a,
              sheet_ids,
              () => sctx + ".row(" + id + ")",
              errors,
            )
          }
          for b in actions {
            audit_id(b.id, ids, sctx + ".row(" + id + ").actions", errors)
            audit_button(b, sheet_ids, sctx + ".row(" + id + ")", errors)
          }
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
        TextField(id~, title~, value~, on_submit~, ..) => {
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
          if on_submit is Some(a) {
            audit_id(id + ".$submit", ids, sctx, errors)
            audit_action_valid(
              a,
              sheet_ids,
              () => sctx + ".text_field(" + id + ").on_submit",
              errors,
            )
          }
        }
        SearchPicker(id~, title~, selected~, options~, ..) => {
          audit_id(id, ids, sctx, errors)
          let spctx = sctx + ".search_picker(" + id + ")"
          if text_is_empty(title) {
            errors.push(spctx + ": missing accessible label")
          }
          if options.is_empty() {
            errors.push(spctx + ": search picker must have at least 1 choice")
          }
          if options.length() > search_picker_max_options {
            errors.push(
              spctx +
              ": too many choices (max " +
              search_picker_max_options.to_string() +
              ")",
            )
          }
          let values : Map[String, Bool] = Map([])
          for c in options {
            if c.value == "" || !single_line(c.value) {
              errors.push(
                spctx + ": choice values must be non-empty single lines",
              )
            } else {
              audit_id(c.value, values, spctx, errors)
            }
            if text_is_empty(c.label) {
              errors.push(spctx + ".choice(" + c.value + "): missing label")
            }
            audit_icon(c.icon, spctx + ".choice(" + c.value + ")", errors)
          }
          if selected is Some(sel) && !values.contains(sel) {
            errors.push(
              spctx + ": selected value '" + sel + "' not found in choices",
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
        Slider(id~, title~, value~, min~, max~, step~, ..) => {
          audit_id(id, ids, sctx, errors)
          let slctx = sctx + ".slider(" + id + ")"
          if text_is_empty(title) {
            errors.push(slctx + ": missing accessible label")
          }
          if !value.is_finite() ||
            !min.is_finite() ||
            !max.is_finite() ||
            !step.is_finite() ||
            max <= min ||
            step < 0.0 ||
            step > max - min ||
            value < min ||
            value > max {
            errors.push(slctx + ": invalid slider bounds")
          }
        }
        DatePicker(id~, title~, value~, mode~, min~, max~, ..) => {
          audit_id(id, ids, sctx, errors)
          let dctx = sctx + ".date_picker(" + id + ")"
          if text_is_empty(title) {
            errors.push(dctx + ": missing accessible label")
          }
          if !valid_date_value(value, mode) {
            errors.push(dctx + ": invalid date value")
          }
          if min is Some(lo) && !valid_date_value(lo, mode) {
            errors.push(dctx + ": invalid min date")
          }
          if max is Some(hi) && !valid_date_value(hi, mode) {
            errors.push(dctx + ": invalid max date")
          }
          if min is Some(lo) && max is Some(hi) && lo > hi {
            errors.push(dctx + ": min date exceeds max date")
          }
          if valid_date_value(value, mode) &&
            (
              (min is Some(lo) && valid_date_value(lo, mode) && value < lo) ||
              (max is Some(hi) && valid_date_value(hi, mode) && value > hi)
            ) {
            errors.push(dctx + ": value outside min/max bounds")
          }
        }
        Menu(id~, title~, icon~, actions~, ..) => {
          audit_id(id, ids, sctx, errors)
          let mctx = sctx + ".menu(" + id + ")"
          if text_is_empty(title) {
            errors.push(mctx + ": missing accessible label")
          }
          audit_icon(icon, mctx, errors)
          if actions.is_empty() {
            errors.push(mctx + ": menu must have at least 1 action")
          }
          for b in actions {
            audit_id(b.id, ids, mctx, errors)
            audit_button(b, sheet_ids, mctx, errors)
          }
        }
        Table(id~, title~, columns~, rows~, sort~, ..) => {
          audit_id(id, ids, sctx, errors)
          let tctx = sctx + ".table(" + id + ")"
          audit_table_shape(title, columns, rows, sort, tctx, errors)
          for row in rows {
            if row.action is Some(a) {
              audit_id(row.id, ids, tctx + ".rows", errors)
              audit_action_valid(
                a,
                sheet_ids,
                () => tctx + ".row(" + row.id + ")",
                errors,
              )
            }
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
pub fn audit_safety(screen : UiScreen) -> Array[String] {
  audit_surfaces(screen, None, None)
}

///|
fn audit_surfaces(
  screen : UiScreen,
  split : String?,
  layout : UiLayout?,
) -> Array[String] {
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
  if layout is Some(page) {
    let ctx = "screen(" + screen.id + ")"
    if page.refresh is Some(r) {
      audit_id("$refresh", page_ids, ctx, errors)
      audit_action_valid(r.action, sheet_ids, () => ctx + ".refresh", errors)
    }
    if page.toast is Some(t) {
      if t.action is Some(btn) {
        audit_id(btn.id, page_ids, ctx, errors)
        audit_button(btn, sheet_ids, ctx + ".toast", errors)
      }
      if t.on_dismiss is Some(a) {
        audit_id("$toast_dismiss", page_ids, ctx, errors)
        audit_action_valid(
          a,
          sheet_ids,
          () => ctx + ".toast.on_dismiss",
          errors,
        )
      }
    }
    if page.search is Some(s) {
      audit_id(s.id, page_ids, ctx, errors)
      if s.on_submit is Some(a) {
        audit_id("$search_submit", page_ids, ctx, errors)
        audit_action_valid(
          a,
          sheet_ids,
          () => ctx + ".search.on_submit",
          errors,
        )
      }
    }
    for sc in page.shortcuts {
      audit_id(sc.id, page_ids, ctx, errors)
      audit_action_valid(
        sc.action,
        sheet_ids,
        () => ctx + ".shortcut(" + sc.id + ")",
        errors,
      )
    }
  }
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
