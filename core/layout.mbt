///|
/// The layout engine: a small SwiftUI-inspired layout subset, pure MoonBit.
///
/// Text measurement is injected: the core never touches a font system.
/// Headless tests pass a mock measurer; the macOS shell passes CoreText;
/// the web backend never uses this at all (CSS does the work).
///
/// measure(text, font_size, bold, max_width) -> (width, height)
///

///|
/// A laid-out box: final rect plus a reference back to the source node.
pub(all) struct Box[Msg] {
  node : Node[Msg]
  mut x : Double
  mut y : Double
  w : Double
  h : Double
  children : Array[Box[Msg]]
  /// total vertical content extent for scroll containers; equals h when not scrolling
  content_h : Double
  /// total horizontal content extent for horizontal scroll containers;
  /// equals w outside horizontal scrolling
  content_w : Double
  /// axis-dependent scroll offset baked into this box's children, for scrollbar rendering
  mut scrolled_by : Double
}

///|
fn prop_size(props : Array[Prop], which : String) -> Size? {
  for p in props {
    match (which, p) {
      ("width", Width(s)) => return Some(s)
      ("height", Height(s)) => return Some(s)
      _ => ()
    }
  }
  None
}

///|
fn prop_number(props : Array[Prop], which : String, default : Double) -> Double {
  for p in props {
    match (which, p) {
      ("gap", Gap(n)) => return n
      ("padding", Padding(n)) => return n
      ("font-size", FontSize(n)) => return n
      _ => ()
    }
  }
  default
}

///|
priv struct Insets {
  top : Double
  leading : Double
  bottom : Double
  trailing : Double
}

///|
fn insets_horizontal(i : Insets) -> Double {
  i.leading + i.trailing
}

///|
fn insets_vertical(i : Insets) -> Double {
  i.top + i.bottom
}

///|
/// Resolve the order-independent padding shorthand plus edge overrides.
/// `default` is the control-specific base used when no padding prop exists;
/// once uniform padding is explicit it becomes the base for every edge.
fn padding_insets(
  props : Array[Prop],
  default~ : Double = 0.0,
) -> Insets {
  let mut uniform : Double? = None
  let mut top : Double? = None
  let mut leading : Double? = None
  let mut bottom : Double? = None
  let mut trailing : Double? = None
  for p in props {
    match p {
      Padding(n) => uniform = Some(n)
      PaddingTop(n) => top = Some(n)
      PaddingLeading(n) => leading = Some(n)
      PaddingBottom(n) => bottom = Some(n)
      PaddingTrailing(n) => trailing = Some(n)
      _ => ()
    }
  }
  let base = uniform.unwrap_or(default)
  {
    top: top.unwrap_or(base),
    leading: leading.unwrap_or(base),
    bottom: bottom.unwrap_or(base),
    trailing: trailing.unwrap_or(base),
  }
}

///|
fn explicit_layout_weight(props : Array[Prop]) -> Double? {
  for p in props {
    if p is LayoutWeight(w) {
      return Some(w)
    }
  }
  None
}

///|
/// Main-axis flexibility. Spacer and Fill keep their historical implicit
/// weight of one; LayoutWeight is explicit and overrides that default even
/// when it is zero.
fn[Msg] main_axis_weight(node : Node[Msg], axis : String) -> Double {
  match explicit_layout_weight(node.props) {
    Some(w) => return max2(0.0, w)
    None => ()
  }
  let implicit_fill = match axis {
    "width" => prop_size(node.props, "width") is Some(Fill)
    _ => prop_size(node.props, "height") is Some(Fill)
  }
  if node.kind is Spacer || implicit_fill {
    1.0
  } else {
    0.0
  }
}

///|
///|
fn scroll_axis_value(props : Array[Prop]) -> ScrollAxis {
  for p in props {
    if p is ScrollAxis(axis) {
      return axis
    }
  }
  ScrollAxis::Vertical
}

fn node_offset(props : Array[Prop]) -> (Double, Double) {
  for p in props {
    if p is Offset(x, y) {
      return (x, y)
    }
  }
  (0.0, 0.0)
}

///|
///|
fn fraction_factor(n : Double) -> Double {
  if n < 0.0 {
    0.0
  } else if n > 1.0 {
    1.0
  } else {
    n
  }
}

///|
fn dimension_minimum(props : Array[Prop], axis : String) -> Double {
  for p in props {
    match (axis, p) {
      ("width", MinWidth(n)) => return max2(0.0, n)
      ("height", MinHeight(n)) => return max2(0.0, n)
      _ => ()
    }
  }
  0.0
}

///|
/// Maximum constraint, or -1 when absent. Negative wire values mean zero.
fn dimension_maximum(props : Array[Prop], axis : String) -> Double {
  for p in props {
    match (axis, p) {
      ("width", MaxWidth(n)) => return max2(0.0, n)
      ("height", MaxHeight(n)) => return max2(0.0, n)
      _ => ()
    }
  }
  -1.0
}

///|
/// Minimum/maximum bounds in one prop scan. Layout calls clamps in its hottest
/// recursive paths; scanning the prop array twice for every clamp is measurable
/// in large list-shaped trees.
fn dimension_bounds(props : Array[Prop], axis : String) -> (Double, Double) {
  let mut minimum = 0.0
  let mut maximum = -1.0
  for p in props {
    match (axis, p) {
      ("width", MinWidth(n)) => minimum = max2(0.0, n)
      ("height", MinHeight(n)) => minimum = max2(0.0, n)
      ("width", MaxWidth(n)) => maximum = max2(0.0, n)
      ("height", MaxHeight(n)) => maximum = max2(0.0, n)
      _ => ()
    }
  }
  (minimum, maximum)
}

///|
/// Clamp one border-box dimension. When constraints contradict each other,
/// the maximum wins: preserving the upper bound is safer for viewport and
/// safe-area adaptation than forcing overflow through a larger minimum.
fn clamp_dimension(value : Double, minimum : Double, maximum : Double) -> Double {
  let effective_min = if maximum >= 0.0 && minimum > maximum {
    maximum
  } else {
    minimum
  }
  let positive = max2(0.0, value)
  let at_least = max2(positive, effective_min)
  if maximum >= 0.0 {
    min2(at_least, maximum)
  } else {
    at_least
  }
}

///|
fn clamp_width(props : Array[Prop], value : Double) -> Double {
  let (minimum, maximum) = dimension_bounds(props, "width")
  clamp_dimension(value, minimum, maximum)
}

///|
fn clamp_height(props : Array[Prop], value : Double) -> Double {
  let (minimum, maximum) = dimension_bounds(props, "height")
  clamp_dimension(value, minimum, maximum)
}

///|
fn effective_dimension_minimum(minimum : Double, maximum : Double) -> Double {
  if maximum >= 0.0 && minimum > maximum {
    maximum
  } else {
    minimum
  }
}

///|
fn[Msg] dimension_arrays(
  children : Array[Node[Msg]],
  axis : String,
) -> (Array[Double], Array[Double]) {
  let minimums : Array[Double] = []
  let maximums : Array[Double] = []
  for child in children {
    minimums.push(dimension_minimum(child.props, axis))
    maximums.push(dimension_maximum(child.props, axis))
  }
  (minimums, maximums)
}

///|
/// Distribute exactly `total` flexible space by weight while honoring
/// explicit min/max constraints. Minimums are materialized first; leftover
/// is then redistributed away from children that hit their maximum. The
/// input arrays are parallel to the child array; non-flexible children have
/// weight zero and receive no allocation here.
fn distribute_weighted(
  total : Double,
  weights : Array[Double],
  minimums : Array[Double],
  maximums : Array[Double],
) -> Array[Double] {
  let mut any_weight = false
  for weight in weights {
    if weight > 0.0 {
      any_weight = true
    }
  }
  let result : Array[Double] = []
  if !any_weight {
    for _ in weights {
      result.push(0.0)
    }
    return result
  }
  let active : Array[Bool] = []
  let mut remaining_weight = 0.0
  let mut minimum_total = 0.0
  for i, weight in weights {
    let mut minimum = minimums[i]
    let maximum = maximums[i]
    minimum = effective_dimension_minimum(minimum, maximum)
    if weight > 0.0 {
      result.push(minimum)
      minimum_total = minimum_total + minimum
      let has_room = maximum < 0.0 || minimum < maximum
      active.push(has_room)
      if has_room {
        remaining_weight = remaining_weight + weight
      }
    } else {
      result.push(0.0)
      active.push(false)
    }
  }
  let mut remaining = total - minimum_total
  if remaining < 0.0 {
    remaining = 0.0
  }
  for step = 0; step < weights.length(); step = step + 1 {
    ignore(step)
    if remaining <= 0.0 || remaining_weight <= 0.0 {
      break
    }
    let unit = remaining / remaining_weight
    let mut capped = false
    for i, weight in weights {
      if active[i] {
        let proposed = unit * weight
        let maximum = maximums[i]
        if maximum >= 0.0 && result[i] + proposed >= maximum {
          let granted = max2(0.0, maximum - result[i])
          result[i] = maximum
          remaining = remaining - granted
          remaining_weight = remaining_weight - weight
          active[i] = false
          capped = true
        }
      }
    }
    if !capped {
      for i, weight in weights {
        if active[i] {
          result[i] = result[i] + unit * weight
          active[i] = false
        }
      }
      remaining = 0.0
      remaining_weight = 0.0
    }
  }
  result
}

///|
/// Height that is definite before content measurement: parent override,
/// explicit Px, or Fraction against an already definite height basis.
fn definite_height(
  props : Array[Prop],
  height_override : Double,
  height_basis : Double,
) -> Double? {
  if height_override > 0.0 {
    return Some(clamp_height(props, height_override))
  }
  match prop_size(props, "height") {
    Some(Px(n)) => Some(clamp_height(props, n))
    Some(Fraction(f)) =>
      if height_basis > 0.0 {
        Some(clamp_height(props, height_basis * fraction_factor(f)))
      } else {
        None
      }
    _ => None
  }
}

///|
/// Resolve the final border-box height after parent override, explicit
/// definite sizing, or content height, then apply MinHeight/MaxHeight.
fn resolved_node_height(
  props : Array[Prop],
  height_override : Double,
  height_basis : Double,
  content_h : Double,
) -> Double {
  match definite_height(props, height_override, height_basis) {
    Some(h) => h
    None => clamp_height(props, content_h)
  }
}

///|
fn prop_bool(props : Array[Prop], which : String) -> Bool {
  for p in props {
    if (which, p) is ("bold", Bold(b)) {
      return b
    }
  }
  false
}

///|
fn vstack_alignment(props : Array[Prop]) -> HorizontalAlignment {
  for p in props {
    if p is VStackAlignment(a) {
      return a
    }
  }
  HorizontalAlignment::Center
}

///|
fn hstack_alignment(props : Array[Prop]) -> VerticalAlignment {
  for p in props {
    if p is HStackAlignment(a) {
      return a
    }
  }
  VerticalAlignment::Center
}

///|
fn zstack_alignment(props : Array[Prop]) -> Alignment {
  for p in props {
    if p is ZStackAlignment(a) {
      return a
    }
  }
  Alignment::Center
}

///|
fn horizontal_fraction_h(a : HorizontalAlignment) -> Double {
  match a {
    Leading => 0.0
    Center => 0.5
    Trailing => 1.0
  }
}

///|
fn vertical_fraction_v(a : VerticalAlignment) -> Double {
  match a {
    Top => 0.0
    Center => 0.5
    Bottom => 1.0
  }
}

///|
fn horizontal_fraction(a : Alignment) -> Double {
  match a {
    TopLeading | Leading | BottomLeading => 0.0
    Top | Center | Bottom => 0.5
    TopTrailing | Trailing | BottomTrailing => 1.0
  }
}

///|
fn vertical_fraction(a : Alignment) -> Double {
  match a {
    TopLeading | Top | TopTrailing => 0.0
    Leading | Center | Trailing => 0.5
    BottomLeading | Bottom | BottomTrailing => 1.0
  }
}

///|
fn min2(a : Double, b : Double) -> Double {
  if a < b {
    a
  } else {
    b
  }
}

///|
fn max2(a : Double, b : Double) -> Double {
  if a > b {
    a
  } else {
    b
  }
}

///|
fn[Msg] arranged_width(
  child : Node[Msg],
  inner_w : Double,
  measure : (String, Double, Bool, Double) -> (Double, Double),
) -> Double {
  let base = match prop_size(child.props, "width") {
    Some(Fill) => inner_w
    Some(Px(n)) => min2(n, inner_w)
    Some(Fraction(f)) => inner_w * fraction_factor(f)
    _ => min2(intrinsic_width(child, measure), inner_w)
  }
  min2(clamp_width(child.props, base), max2(0.0, inner_w))
}

///|
/// Intrinsic height of a node laid out at the given width.
fn[Msg] intrinsic_height_raw(
  node : Node[Msg],
  width : Double,
  measure : (String, Double, Bool, Double) -> (Double, Double),
) -> Double {
  // explicit sizes are not a hint, they are the answer — a cell that
  // says Px(24) is 24 tall no matter what its contents would prefer
  match prop_size(node.props, "height") {
    Some(Px(n)) => return n
    _ => ()
  }
  let pad = padding_insets(node.props)
  let gap = prop_number(node.props, "gap", 0.0)
  match node.kind {
    Text => {
      let size = prop_number(node.props, "font-size", 15.0)
      let bold = prop_bool(node.props, "bold")
      let (_, h) = measure(
        node.text,
        size,
        bold,
        width - insets_horizontal(pad),
      )
      h + insets_vertical(pad)
    }
    Button => {
      let size = prop_number(node.props, "font-size", 15.0)
      let button_pad = padding_insets(node.props, default=8.0)
      let (_, h) = measure(node.text, size, false, 10000.0)
      h + insets_vertical(button_pad)
    }
    TextInput => 36.0
    Column | Scroll => {
      let inner_w = width - insets_horizontal(pad)
      if node.kind is Scroll && scroll_axis_value(node.props) is Horizontal {
        let mut max_h = 0.0
        for child in node.children {
          let child_w = intrinsic_width(child, measure)
          let h = intrinsic_height(child, child_w, measure)
          if h > max_h {
            max_h = h
          }
        }
        max_h + insets_vertical(pad)
      } else {
        let mut total = insets_vertical(pad)
        for i, child in node.children {
          if i > 0 {
            total = total + gap
          }
          total = total + intrinsic_height(child, inner_w, measure)
        }
        total
      }
    }
    Overlay => {
      let inner_w = width - insets_horizontal(pad)
      let mut max_h = 0.0
      for child in node.children {
        let h = intrinsic_height(child, inner_w, measure)
        if h > max_h {
          max_h = h
        }
      }
      max_h + insets_vertical(pad)
    }
    Row => {
      let inner_w = width - insets_horizontal(pad)
      let count = node.children.length()
      if count == 0 {
        return insets_vertical(pad)
      }
      let share = inner_w / count.to_double()
      let mut max_h = 0.0
      for child in node.children {
        let h = intrinsic_height(child, share, measure)
        if h > max_h {
          max_h = h
        }
      }
      max_h + insets_vertical(pad)
    }
    Spacer => 0.0
    Shape => 24.0
    Image => 40.0
    Raster =>
      match node.raster {
        Some(spec) =>
          if spec.viewport_width > 0.0 && spec.viewport_height > 0.0 {
            width * spec.viewport_height / spec.viewport_width
          } else {
            80.0
          }
        None => 80.0
      }
    Custom(_) => 80.0
  }
}

///|
fn[Msg] intrinsic_height(
  node : Node[Msg],
  width : Double,
  measure : (String, Double, Bool, Double) -> (Double, Double),
) -> Double {
  clamp_height(node.props, intrinsic_height_raw(node, width, measure))
}

///|
/// Intrinsic width of a node ignoring wrapping (for row distribution).
fn[Msg] intrinsic_width_raw(
  node : Node[Msg],
  measure : (String, Double, Bool, Double) -> (Double, Double),
) -> Double {
  match prop_size(node.props, "width") {
    Some(Px(n)) => return n
    _ => ()
  }
  let pad = padding_insets(node.props)
  match node.kind {
    Text => {
      let size = prop_number(node.props, "font-size", 15.0)
      let bold = prop_bool(node.props, "bold")
      let (w, _) = measure(node.text, size, bold, 10000.0)
      w + insets_horizontal(pad)
    }
    Button => {
      let size = prop_number(node.props, "font-size", 15.0)
      let button_pad = padding_insets(node.props, default=8.0)
      let (w, _) = measure(node.text, size, false, 10000.0)
      w + insets_horizontal(button_pad) + 16.0
    }
    TextInput => 160.0
    Spacer => 0.0
    Shape => 24.0
    Column | Scroll | Overlay => {
      // a stack is as wide as its widest child, plus its own padding
      let mut max_w = 0.0
      for child in node.children {
        let w = intrinsic_width(child, measure)
        if w > max_w {
          max_w = w
        }
      }
      max_w + insets_horizontal(pad)
    }
    Row => {
      // a row is as wide as its children plus gaps, plus its own padding
      let mut total = insets_horizontal(pad)
      let count = node.children.length()
      for i, child in node.children {
        if i > 0 {
          total = total + prop_number(node.props, "gap", 0.0)
        }
        total = total + intrinsic_width(child, measure)
      }
      ignore(count)
      total
    }
    Image => 40.0
    Raster => 80.0
    Custom(_) => 80.0
  }
}

///|
fn[Msg] intrinsic_width(
  node : Node[Msg],
  measure : (String, Double, Bool, Double) -> (Double, Double),
) -> Double {
  clamp_width(node.props, intrinsic_width_raw(node, measure))
}

///|
fn[Msg] shift_box_xy(b : Box[Msg], dx : Double, dy : Double) -> Unit {
  b.x = b.x + dx
  b.y = b.y + dy
  for child in b.children {
    shift_box_xy(child, dx, dy)
  }
}

///|
fn[Msg] shift_box(b : Box[Msg], dy : Double) -> Unit {
  shift_box_xy(b, 0.0, dy)
}

///|
/// Horizontal scroll geometry. The viewport width remains the constraint,
/// while children are content-sized along x and accumulated into content_w.
/// A main-axis Fill child is one viewport-width page; proportional weight is
/// deliberately not interpreted here because horizontal scroll has no finite
/// leftover main-axis space to distribute.
fn[Msg] layout_horizontal_scroll(
  node : Node[Msg],
  x : Double,
  y : Double,
  width : Double,
  measure : (String, Double, Bool, Double) -> (Double, Double),
  height_override~ : Double,
  height_basis~ : Double,
) -> Box[Msg] {
  let pad = padding_insets(node.props)
  let gap = prop_number(node.props, "gap", 0.0)
  let inner_x = x + pad.leading
  let inner_w = width - insets_horizontal(pad)
  let row_height_basis = match definite_height(
    node.props,
    height_override,
    height_basis,
  ) {
    Some(definite) => max2(0.0, definite - insets_vertical(pad))
    None => 0.0
  }
  let widths : Array[Double] = []
  let mut content_w = insets_horizontal(pad)
  for i, child in node.children {
    if i > 0 {
      content_w = content_w + gap
    }
    let child_w = match prop_size(child.props, "width") {
      Some(Px(n)) => clamp_width(child.props, n)
      Some(Fill) => clamp_width(child.props, inner_w)
      Some(Fraction(f)) => clamp_width(child.props, inner_w * fraction_factor(f))
      _ => clamp_width(child.props, intrinsic_width(child, measure))
    }
    widths.push(child_w)
    content_w = content_w + child_w
  }
  let boxes : Array[Box[Msg]] = []
  let mut cur_x = inner_x
  let mut max_h = 0.0
  for i, child in node.children {
    let b = layout(
      child,
      cur_x,
      y + pad.top,
      widths[i],
      measure,
      height_basis=row_height_basis,
      width_is_constraint=false,
    )
    if b.h > max_h {
      max_h = b.h
    }
    boxes.push(b)
    cur_x = cur_x + widths[i] + gap
  }
  let content_h = max_h + insets_vertical(pad)
  let node_h = resolved_node_height(node.props, height_override, height_basis, content_h)
  let inner_h = max2(0.0, node_h - insets_vertical(pad))
  if inner_h > 0.0 {
    for i, child in node.children {
      match prop_size(child.props, "height") {
        Some(Fill) =>
          boxes[i] = layout(
            child,
            boxes[i].x,
            y + pad.top,
            boxes[i].w,
            measure,
            height_override=inner_h,
            height_basis=inner_h,
            width_is_constraint=false,
          )
        Some(Fraction(_)) =>
          boxes[i] = layout(
            child,
            boxes[i].x,
            y + pad.top,
            boxes[i].w,
            measure,
            height_basis=inner_h,
            width_is_constraint=false,
          )
        _ => ()
      }
    }
  }
  let fy = vertical_fraction_v(hstack_alignment(node.props))
  for b in boxes {
    let extra = inner_h - b.h
    if extra > 0.0 {
      shift_box(b, extra * fy)
    }
  }
  {
    node,
    x,
    y,
    w: width,
    h: node_h,
    children: boxes,
    content_h,
    content_w,
    scrolled_by: 0.0,
  }
}

///|
/// Lay out a node tree into boxes. Width is the constraint handed down;
/// height is computed from content unless overridden by a container
/// distributing fill space.
fn[Msg] layout_raw(
  node : Node[Msg],
  x : Double,
  y : Double,
  width : Double,
  measure : (String, Double, Bool, Double) -> (Double, Double),
  height_override~ : Double = 0.0,
  height_basis~ : Double = 0.0,
) -> Box[Msg] {
  let pad = padding_insets(node.props)
  let gap = prop_number(node.props, "gap", 0.0)
  match node.kind {
    Overlay => {
      let align = zstack_alignment(node.props)
      let inner_x = x + pad.leading
      let inner_w = width - insets_horizontal(pad)
      let content_h = intrinsic_height(node, width, measure)
      let node_h = resolved_node_height(node.props, height_override, height_basis, content_h)
      let inner_h = max2(0.0, node_h - insets_vertical(pad))
      let boxes : Array[Box[Msg]] = []
      for child in node.children {
        let child_w = arranged_width(child, inner_w, measure)
        let child_h = match prop_size(child.props, "height") {
          Some(Fill) => clamp_height(child.props, inner_h)
          Some(Px(n)) => clamp_height(child.props, n)
          Some(Fraction(f)) => clamp_height(child.props, inner_h * fraction_factor(f))
          _ => intrinsic_height(child, child_w, measure)
        }
        let child_x = inner_x + (inner_w - child_w) * horizontal_fraction(align)
        let child_y = y +
          pad.top +
          (inner_h - child_h) * vertical_fraction(align)
        boxes.push(
          layout(
            child,
            child_x,
            child_y,
            child_w,
            measure,
            height_override=child_h,
            height_basis=inner_h,
            width_is_constraint=false,
          ),
        )
      }
      {
        node,
        x,
        y,
        w: width,
        h: node_h,
        children: boxes,
        content_h,
        content_w: width,
        scrolled_by: 0.0,
      }
    }
    Column | Scroll => {
      if node.kind is Scroll && scroll_axis_value(node.props) is Horizontal {
        return layout_horizontal_scroll(
          node,
          x,
          y,
          width,
          measure,
          height_override~,
          height_basis~,
        )
      }
      let inner_x = x + pad.leading
      let inner_w = width - insets_horizontal(pad)
      let align = vstack_alignment(node.props)
      let parent_height_basis = match definite_height(
        node.props,
        height_override,
        height_basis,
      ) {
        Some(definite) => max2(0.0, definite - insets_vertical(pad))
        None => 0.0
      }
      let widths : Array[Double] = []
      for child in node.children {
        widths.push(arranged_width(child, inner_w, measure))
      }
      // pass 1: measure children at the width they will actually receive
      let heights : Array[Double] = []
      let mut flexible_count = 0
      let mut auto_total = 0.0
      let mut flexible_minimum_total = 0.0
      for i, child in node.children {
        match prop_size(child.props, "height") {
          Some(Px(n)) => {
            let h = clamp_height(child.props, n)
            heights.push(h)
            auto_total = auto_total + h
          }
          _ => {
            let weight = main_axis_weight(child, "height")
            if weight > 0.0 {
              flexible_count = flexible_count + 1
              let minimum = dimension_minimum(child.props, "height")
              let maximum = dimension_maximum(child.props, "height")
              flexible_minimum_total = flexible_minimum_total +
                effective_dimension_minimum(minimum, maximum)
              heights.push(0.0)
            } else {
              let h = match prop_size(child.props, "height") {
                Some(Fraction(f)) =>
                  if parent_height_basis > 0.0 {
                    clamp_height(
                      child.props,
                      parent_height_basis * fraction_factor(f),
                    )
                  } else {
                    intrinsic_height(child, widths[i], measure)
                  }
                _ => intrinsic_height(child, widths[i], measure)
              }
              heights.push(h)
              auto_total = auto_total + h
            }
          }
        }
      }
      let gaps_total = if node.children.length() > 1 {
        gap * (node.children.length() - 1).to_double()
      } else {
        0.0
      }
      let content_h = auto_total +
        flexible_minimum_total +
        gaps_total +
        insets_vertical(pad)
      // definite height: override (from parent fill distribution) wins,
      // then explicit props, then content
      let node_h = resolved_node_height(node.props, height_override, height_basis, content_h)
      // Flexible children share leftover definite space proportionally,
      // with explicit min/max constraints redistributed exactly.
      let flexible_available = node_h - (content_h - flexible_minimum_total)
      let weights : Array[Double] = []
      let flexible_heights = if flexible_count == 0 {
        []
      } else {
        for child in node.children {
          weights.push(main_axis_weight(child, "height"))
        }
        let (minimums, maximums) = dimension_arrays(node.children, "height")
        distribute_weighted(flexible_available, weights, minimums, maximums)
      }
      // pass 2: arrange
      let boxes : Array[Box[Msg]] = []
      let mut cur_y = y + pad.top
      let fx = horizontal_fraction_h(align)
      for i, child in node.children {
        let child_w = widths[i]
        let h = if flexible_count > 0 && weights[i] > 0.0 {
          flexible_heights[i]
        } else {
          heights[i]
        }
        let child_x = inner_x + (inner_w - child_w) * fx
        boxes.push(
          layout(
            child,
            child_x,
            cur_y,
            child_w,
            measure,
            height_override=h,
            height_basis=parent_height_basis,
            width_is_constraint=false,
          ),
        )
        cur_y = cur_y + h + gap
      }
      // bottom anchoring: chat semantics. Only meaningful for scroll
      // containers whose content is shorter than the viewport — shift
      // the whole content down so it hugs the bottom edge.
      if node.kind is Scroll {
        let anchored = {
          let mut found = false
          for p in node.props {
            if p is AnchorBottom(true) {
              found = true
            }
          }
          found
        }
        if anchored && content_h < node_h {
          let shift = node_h - content_h
          for b in boxes {
            shift_box(b, shift)
          }
        }
      }
      {
        node,
        x,
        y,
        w: width,
        h: node_h,
        children: boxes,
        content_h,
        content_w: width,
        scrolled_by: 0.0,
      }
    }
    Row => {
      let inner_x = x + pad.leading
      let inner_w = width - insets_horizontal(pad)
      let count = node.children.length()
      let gaps_total = if count > 1 {
        gap * (count - 1).to_double()
      } else {
        0.0
      }
      let row_height_basis = match definite_height(
        node.props,
        height_override,
        height_basis,
      ) {
        Some(definite) => max2(0.0, definite - insets_vertical(pad))
        None => 0.0
      }
      // pass 1: widths
      let widths : Array[Double] = []
      let mut flexible_count = 0
      let mut auto_total = 0.0
      for child in node.children {
        match prop_size(child.props, "width") {
          Some(Px(n)) => {
            let w = clamp_width(child.props, n)
            widths.push(w)
            auto_total = auto_total + w
          }
          Some(Fraction(f)) => {
            let w = clamp_width(child.props, inner_w * fraction_factor(f))
            widths.push(w)
            auto_total = auto_total + w
          }
          _ => {
            let weight = main_axis_weight(child, "width")
            if weight > 0.0 {
              flexible_count = flexible_count + 1
              widths.push(0.0)
            } else {
              let w = intrinsic_width(child, measure)
              widths.push(w)
              auto_total = auto_total + w
            }
          }
        }
      }
      let weights : Array[Double] = []
      let flexible_widths = if flexible_count == 0 {
        []
      } else {
        for child in node.children {
          weights.push(main_axis_weight(child, "width"))
        }
        let (minimums, maximums) = dimension_arrays(node.children, "width")
        distribute_weighted(
          inner_w - auto_total - gaps_total,
          weights,
          minimums,
          maximums,
        )
      }
      // pass 2: arrange along the main axis, then align on the cross axis
      let boxes : Array[Box[Msg]] = []
      let mut cur_x = inner_x
      let mut max_h = 0.0
      for i, child in node.children {
        let w = if flexible_count > 0 && weights[i] > 0.0 {
          flexible_widths[i]
        } else {
          widths[i]
        }
        let b = layout(
          child,
          cur_x,
          y + pad.top,
          w,
          measure,
          height_basis=row_height_basis,
          width_is_constraint=false,
        )
        if b.h > max_h {
          max_h = b.h
        }
        boxes.push(b)
        cur_x = cur_x + w + gap
      }
      let node_h = resolved_node_height(
        node.props,
        height_override,
        height_basis,
        max_h + insets_vertical(pad),
      )
      // Height(Fill) children stretch to the row's cross axis, the way
      // frame(maxHeight: .infinity) behaves inside a SwiftUI HStack. The
      // first pass measured them at content height because the row height
      // was not known yet; now that node_h is settled, re-layout them at
      // the definite inner height.
      let inner_h = node_h - insets_vertical(pad)
      if inner_h > 0.0 {
        for i, child in node.children {
          match prop_size(child.props, "height") {
            Some(Fill) =>
              boxes[i] = layout(
                child,
                boxes[i].x,
                y + pad.top,
                boxes[i].w,
                measure,
                height_override=inner_h,
                height_basis=inner_h,
                width_is_constraint=false,
              )
            Some(Fraction(_)) =>
              boxes[i] = layout(
                child,
                boxes[i].x,
                y + pad.top,
                boxes[i].w,
                measure,
                height_basis=inner_h,
                width_is_constraint=false,
              )
            _ => ()
          }
        }
      }
      let fy = vertical_fraction_v(hstack_alignment(node.props))
      for b in boxes {
        let extra = node_h - insets_vertical(pad) - b.h
        if extra > 0.0 {
          shift_box(b, extra * fy)
        }
      }
      {
        node,
        x,
        y,
        w: width,
        h: node_h,
        children: boxes,
        content_h: max_h + insets_vertical(pad),
        content_w: width,
        scrolled_by: 0.0,
      }
    }
    Text => {
      let size = prop_number(node.props, "font-size", 15.0)
      let bold = prop_bool(node.props, "bold")
      let (_, h) = measure(
        node.text,
        size,
        bold,
        width - insets_horizontal(pad),
      )
      let content_h = h + insets_vertical(pad)
      let node_h = resolved_node_height(node.props, height_override, height_basis, content_h)
      {
        node,
        x,
        y,
        w: width,
        h: node_h,
        children: [],
        content_h,
        content_w: width,
        scrolled_by: 0.0,
      }
    }
    Button => {
      let content_h = intrinsic_height(node, width, measure)
      let h = resolved_node_height(node.props, height_override, height_basis, content_h)
      { node, x, y, w: width, h, children: [], content_h, content_w: width, scrolled_by: 0.0, }
    }
    TextInput => {
      let content_h = 36.0
      let h = resolved_node_height(node.props, height_override, height_basis, content_h)
      { node, x, y, w: width, h, children: [], content_h, content_w: width, scrolled_by: 0.0, }
    }
    Spacer => {
      let h = resolved_node_height(node.props, height_override, height_basis, 0.0)
      { node, x, y, w: width, h, children: [], content_h: h, content_w: width, scrolled_by: 0.0, }
    }
    Shape => {
      let h = resolved_node_height(node.props, height_override, height_basis, 24.0)
      { node, x, y, w: width, h, children: [], content_h: h, content_w: width, scrolled_by: 0.0, }
    }
    Image => {
      let h = resolved_node_height(node.props, height_override, height_basis, 40.0)
      { node, x, y, w: width, h, children: [], content_h: h, content_w: width, scrolled_by: 0.0, }
    }
    Raster => {
      let default_h = match node.raster {
        Some(spec) =>
          if spec.viewport_width > 0.0 && spec.viewport_height > 0.0 {
            width * spec.viewport_height / spec.viewport_width
          } else {
            80.0
          }
        None => 80.0
      }
      let h = resolved_node_height(node.props, height_override, height_basis, default_h)
      { node, x, y, w: width, h, children: [], content_h: h, content_w: width, scrolled_by: 0.0, }
    }
    Custom(_) => {
      let h = resolved_node_height(node.props, height_override, height_basis, 80.0)
      { node, x, y, w: width, h, children: [], content_h: h, content_w: width, scrolled_by: 0.0, }
    }
  }
}

///|
/// Public layout entry: recursive layout already positions children, while
/// Offset is a post-layout translation of the whole subtree. It deliberately
/// does not feed back into measurement or sibling positions.
pub fn[Msg] layout(
  node : Node[Msg],
  x : Double,
  y : Double,
  width : Double,
  measure : (String, Double, Bool, Double) -> (Double, Double),
  height_override~ : Double = 0.0,
  height_basis~ : Double = 0.0,
  width_is_constraint~ : Bool = true,
) -> Box[Msg] {
  let resolved_width = if width_is_constraint {
    match prop_size(node.props, "width") {
      Some(Px(n)) => clamp_width(node.props, n)
      Some(Fraction(f)) => clamp_width(node.props, width * fraction_factor(f))
      _ => clamp_width(node.props, width)
    }
  } else {
    width
  }
  let b = layout_raw(
    node,
    x,
    y,
    resolved_width,
    measure,
    height_override~,
    height_basis~,
  )
  let (dx, dy) = node_offset(node.props)
  if dx != 0.0 || dy != 0.0 {
    shift_box_xy(b, dx, dy)
  }
  b
}
