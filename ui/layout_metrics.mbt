///|
/// A grid's horizontal tracks. Source order is preserved across reflow.
/// The last row keeps the same column widths even if it is incomplete.
#derive(Eq, Debug, ToJson)
pub struct UiGridMetrics {
  sections : Array[String]
  columns : Int32
  column_width : Double
  row_count : Int32
  motion : UiMotion
}

///|
/// Available space in logical units. A pane includes its outer margins.
/// Leading offsets start at the safe edge, so they work in either text
/// direction. The host measures text and determines actual row heights.
#derive(Eq, Debug, ToJson)
pub struct UiLayoutMetrics {
  safe_width : Double
  rail_width : Int32
  split : Bool
  pane_width : Double
  content_leading : Double
  content_width : Double
  gap : Double
  groups : Array[UiGridMetrics]
}

///|
/// Zero-based group, row and column of one section on the page.
#derive(Eq, Debug, ToJson)
pub struct UiSectionPlacement {
  group : Int32
  row : Int32
  column : Int32
  leading : Double
  width : Double
}

///|
/// Find one section in a measured page. Use the stable section ID from
/// the page definition. A modal's contents are a separate screen.
pub fn UiLayoutMetrics::section(
  self : UiLayoutMetrics,
  id : String,
) -> UiSectionPlacement? {
  for index, grid in self.groups {
    for i, section in grid.sections {
      if section == id {
        let column = i % grid.columns
        return Some({
          group: index,
          row: i / grid.columns,
          column,
          leading: self.content_leading +
          column.to_double() * (grid.column_width + self.gap),
          width: grid.column_width,
        })
      }
    }
  }
  None
}

///|
// Rejecting a column at an exact fit because of division roundoff causes
// a one-pixel discrepancy between a host and its headless UI test.
fn fitting_columns(
  available : Double,
  minimum : Double,
  gap : Double,
  limit : Int32,
) -> Int32 {
  for n = limit; n >= 2; n = n - 1 {
    if available >= n.to_double() * minimum + (n - 1).to_double() * gap {
      return n
    }
  }
  1
}

///|
/// Query the same fit policy as a full-width grid before creating a page.
/// For a page that includes a split detail, use the page's measure method.
///
/// `let count = @ui.UiStyle::default().columns(env, limit=3)`
pub fn UiStyle::columns(
  self : UiStyle,
  env : @core.Environment,
  limit~ : Int32 = 2,
  min_column? : Int32,
) -> Int32 {
  let style = if self.valid() { self } else { UiStyle::default() }
  let available = env.safe_width().min(style.max_width.to_double()) -
    2 * style.inset.to_double()
  let min = min_column.unwrap_or(style.min_column).clamp(min=120, max=2048)
  fitting_columns(
    available,
    min.to_double() * env.font_scale.max(1),
    style.gap.to_double(),
    limit.clamp(min=1, max=12),
  )
}

///|
/// Resolve a page built for this environment. This is pure and does not
/// render the screen, serialize it or read any paged rows. Rebuild a
/// model-driven detail with the new environment before measuring a resize.
///
/// `let track = page.measure(env).map(plan => plan.section("summary"))`
pub fn UiLayout::measure(
  self : UiLayout,
  env : @core.Environment,
) -> Result[UiLayoutMetrics, String] {
  guard self.covers_sections() else {
    return Err("layout does not cover every section")
  }
  if self.check_navigation() is Err(error) {
    return Err(error)
  }
  Ok(
    self.measure_content(
      env.safe_width(),
      env.font_scale,
      env.reduce_motion,
      self.presentation is Some({ split: true, .. }),
    ),
  )
}

///|
fn UiLayout::measure_content(
  self : UiLayout,
  width : Double,
  font_scale : Double,
  reduce_motion : Bool,
  split : Bool,
) -> UiLayoutMetrics {
  let style = self.style
  let gap = style.gap.to_double()
  let rail_width = if self.navigation is Some(nav) {
    nav.width(width, font_scale)
  } else {
    0
  }
  let rail = rail_width.to_double()
  let pane = if split {
    ((width - rail - gap) * 0.5).max(0)
  } else {
    width - rail
  }
  let available = (pane.min(style.max_width.to_double()) -
  2 * style.inset.to_double()).max(0)
  let groups = []
  let mut offset = 0
  for i, g in self.groups {
    if (i == 0 && self.navigation is Some(_)) ||
      (i == self.toolbar_index() && self.has_floating_toolbar()) {
      offset += 1
      continue
    }
    let columns = fitting_columns(
      available,
      g.min_column.to_double() * font_scale.max(1.0),
      gap,
      g.columns.min(g.count),
    )
    let sections = Array::makei(g.count, i => {
      self.screen.sections[offset + i].id
    })
    groups.push({
      sections,
      columns,
      column_width: (available - (columns - 1).to_double() * gap) /
      columns.to_double(),
      row_count: (g.count - 1) / columns + 1,
      motion: if reduce_motion {
        { ..g.motion, ms: 0, }
      } else {
        g.motion
      },
    })
    offset += g.count
  }
  {
    safe_width: width,
    rail_width,
    split,
    pane_width: pane,
    content_leading: rail + (pane - available) * 0.5,
    content_width: available,
    gap,
    groups,
  }
}
