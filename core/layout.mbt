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
  x : Double
  mut y : Double
  w : Double
  h : Double
  children : Array[Box[Msg]]
  /// total content extent for scroll containers; equals h when not scrolling
  content_h : Double
  /// the scroll offset baked into this box's children, for scrollbar rendering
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
  match prop_size(child.props, "width") {
    Some(Fill) => inner_w
    Some(Px(n)) => min2(n, inner_w)
    _ => min2(intrinsic_width(child, measure), inner_w)
  }
}

///|
/// Intrinsic height of a node laid out at the given width.
fn[Msg] intrinsic_height(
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
  let padding = prop_number(node.props, "padding", 0.0)
  let gap = prop_number(node.props, "gap", 0.0)
  match node.kind {
    Text => {
      let size = prop_number(node.props, "font-size", 15.0)
      let bold = prop_bool(node.props, "bold")
      let (_, h) = measure(node.text, size, bold, width - 2.0 * padding)
      h + 2.0 * padding
    }
    Button => {
      let size = prop_number(node.props, "font-size", 15.0)
      let (_, h) = measure(node.text, size, false, 10000.0)
      h + 2.0 * prop_number(node.props, "padding", 8.0)
    }
    TextInput => 36.0
    Column | Scroll => {
      let inner_w = width - 2.0 * padding
      let mut total = 2.0 * padding
      for i, child in node.children {
        if i > 0 {
          total = total + gap
        }
        total = total + intrinsic_height(child, inner_w, measure)
      }
      total
    }
    Overlay => {
      let inner_w = width - 2.0 * padding
      let mut max_h = 0.0
      for child in node.children {
        let h = intrinsic_height(child, inner_w, measure)
        if h > max_h {
          max_h = h
        }
      }
      max_h + 2.0 * padding
    }
    Row => {
      let inner_w = width - 2.0 * padding
      let count = node.children.length()
      if count == 0 {
        return 2.0 * padding
      }
      let share = inner_w / count.to_double()
      let mut max_h = 0.0
      for child in node.children {
        let h = intrinsic_height(child, share, measure)
        if h > max_h {
          max_h = h
        }
      }
      max_h + 2.0 * padding
    }
    Spacer => 0.0
    Shape => 24.0
    Image => 40.0
    Custom(_) => 80.0
  }
}

///|
/// Intrinsic width of a node ignoring wrapping (for row distribution).
fn[Msg] intrinsic_width(
  node : Node[Msg],
  measure : (String, Double, Bool, Double) -> (Double, Double),
) -> Double {
  match prop_size(node.props, "width") {
    Some(Px(n)) => return n
    _ => ()
  }
  let padding = prop_number(node.props, "padding", 0.0)
  match node.kind {
    Text => {
      let size = prop_number(node.props, "font-size", 15.0)
      let bold = prop_bool(node.props, "bold")
      let (w, _) = measure(node.text, size, bold, 10000.0)
      w + 2.0 * padding
    }
    Button => {
      let size = prop_number(node.props, "font-size", 15.0)
      let (w, _) = measure(node.text, size, false, 10000.0)
      w + 2.0 * prop_number(node.props, "padding", 8.0) + 16.0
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
      max_w + 2.0 * padding
    }
    Row => {
      // a row is as wide as its children plus gaps, plus its own padding
      let mut total = 2.0 * padding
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
    Custom(_) => 80.0
  }
}

///|
fn[Msg] shift_box(b : Box[Msg], dy : Double) -> Unit {
  b.y = b.y + dy
  for child in b.children {
    shift_box(child, dy)
  }
}

///|
/// Lay out a node tree into boxes. Width is the constraint handed down;
/// height is computed from content unless overridden by a container
/// distributing fill space.
pub fn[Msg] layout(
  node : Node[Msg],
  x : Double,
  y : Double,
  width : Double,
  measure : (String, Double, Bool, Double) -> (Double, Double),
  height_override~ : Double = 0.0,
) -> Box[Msg] {
  let padding = prop_number(node.props, "padding", 0.0)
  let gap = prop_number(node.props, "gap", 0.0)
  match node.kind {
    Overlay => {
      let align = zstack_alignment(node.props)
      let inner_x = x + padding
      let inner_w = width - 2.0 * padding
      let content_h = intrinsic_height(node, width, measure)
      let node_h = if height_override > 0.0 {
        height_override
      } else {
        match prop_size(node.props, "height") {
          Some(Px(n)) => n
          _ => content_h
        }
      }
      let inner_h = max2(0.0, node_h - 2.0 * padding)
      let boxes : Array[Box[Msg]] = []
      for child in node.children {
        let child_w = arranged_width(child, inner_w, measure)
        let child_h = match prop_size(child.props, "height") {
          Some(Fill) => inner_h
          Some(Px(n)) => n
          _ => intrinsic_height(child, child_w, measure)
        }
        let child_x = inner_x + (inner_w - child_w) * horizontal_fraction(align)
        let child_y = y +
          padding +
          (inner_h - child_h) * vertical_fraction(align)
        boxes.push(
          layout(
            child,
            child_x,
            child_y,
            child_w,
            measure,
            height_override=child_h,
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
        scrolled_by: 0.0,
      }
    }
    Column | Scroll => {
      let inner_x = x + padding
      let inner_w = width - 2.0 * padding
      let align = vstack_alignment(node.props)
      let widths : Array[Double] = []
      for child in node.children {
        widths.push(arranged_width(child, inner_w, measure))
      }
      // pass 1: measure children at the width they will actually receive
      let heights : Array[Double] = []
      let mut fill_count = 0
      let mut auto_total = 0.0
      for i, child in node.children {
        match prop_size(child.props, "height") {
          Some(Fill) => {
            fill_count = fill_count + 1
            heights.push(-1.0)
          }
          Some(Px(n)) => {
            heights.push(n)
            auto_total = auto_total + n
          }
          _ =>
            if child.kind is Spacer {
              fill_count = fill_count + 1
              heights.push(-1.0)
            } else {
              let h = intrinsic_height(child, widths[i], measure)
              heights.push(h)
              auto_total = auto_total + h
            }
        }
      }
      let gaps_total = if node.children.length() > 1 {
        gap * (node.children.length() - 1).to_double()
      } else {
        0.0
      }
      let content_h = auto_total + gaps_total + 2.0 * padding
      // definite height: override (from parent fill distribution) wins,
      // then explicit props, then content
      let node_h = if height_override > 0.0 {
        height_override
      } else {
        match prop_size(node.props, "height") {
          Some(Px(n)) => n
          _ => content_h
        }
      }
      // fill children share leftover space inside a definite-height column
      let leftover = node_h - content_h
      let fill_share = if fill_count > 0 && leftover > 0.0 {
        leftover / fill_count.to_double()
      } else {
        0.0
      }
      // pass 2: arrange
      let boxes : Array[Box[Msg]] = []
      let mut cur_y = y + padding
      let fx = horizontal_fraction_h(align)
      for i, child in node.children {
        let child_w = widths[i]
        let child_h = heights[i]
        let h = if child_h < 0.0 { fill_share } else { child_h }
        let child_x = inner_x + (inner_w - child_w) * fx
        boxes.push(
          layout(child, child_x, cur_y, child_w, measure, height_override=h),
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
        scrolled_by: 0.0,
      }
    }
    Row => {
      let inner_x = x + padding
      let inner_w = width - 2.0 * padding
      let count = node.children.length()
      let gaps_total = if count > 1 {
        gap * (count - 1).to_double()
      } else {
        0.0
      }
      // pass 1: widths
      let widths : Array[Double] = []
      let mut fill_count = 0
      let mut auto_total = 0.0
      for child in node.children {
        match prop_size(child.props, "width") {
          Some(Fill) => {
            fill_count = fill_count + 1
            widths.push(-1.0)
          }
          Some(Px(n)) => {
            widths.push(n)
            auto_total = auto_total + n
          }
          _ =>
            if child.kind is Spacer {
              fill_count = fill_count + 1
              widths.push(-1.0)
            } else {
              let w = intrinsic_width(child, measure)
              widths.push(w)
              auto_total = auto_total + w
            }
        }
      }
      let fill_share = if fill_count > 0 {
        let remaining = inner_w - auto_total - gaps_total
        let share = remaining / fill_count.to_double()
        if share > 0.0 {
          share
        } else {
          0.0
        }
      } else {
        0.0
      }
      // pass 2: arrange along the main axis, then align on the cross axis
      let boxes : Array[Box[Msg]] = []
      let mut cur_x = inner_x
      let mut max_h = 0.0
      for i, child in node.children {
        let w = if widths[i] < 0.0 { fill_share } else { widths[i] }
        let b = layout(child, cur_x, y + padding, w, measure)
        if b.h > max_h {
          max_h = b.h
        }
        boxes.push(b)
        cur_x = cur_x + w + gap
      }
      let node_h = if height_override > 0.0 {
        height_override
      } else {
        match prop_size(node.props, "height") {
          Some(Px(n)) => n
          _ => max_h + 2.0 * padding
        }
      }
      // Height(Fill) children stretch to the row's cross axis, the way
      // frame(maxHeight: .infinity) behaves inside a SwiftUI HStack. The
      // first pass measured them at content height because the row height
      // was not known yet; now that node_h is settled, re-layout them at
      // the definite inner height.
      let inner_h = node_h - 2.0 * padding
      if inner_h > 0.0 {
        for i, child in node.children {
          if prop_size(child.props, "height") is Some(Fill) {
            boxes[i] = layout(
              child,
              boxes[i].x,
              y + padding,
              boxes[i].w,
              measure,
              height_override=inner_h,
            )
          }
        }
      }
      let fy = vertical_fraction_v(hstack_alignment(node.props))
      for b in boxes {
        let extra = node_h - 2.0 * padding - b.h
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
        content_h: max_h + 2.0 * padding,
        scrolled_by: 0.0,
      }
    }
    Text => {
      let size = prop_number(node.props, "font-size", 15.0)
      let bold = prop_bool(node.props, "bold")
      let (_, h) = measure(node.text, size, bold, width - 2.0 * padding)
      let content_h = h + 2.0 * padding
      let node_h = if height_override > 0.0 {
        height_override
      } else {
        match prop_size(node.props, "height") {
          Some(Px(n)) => n
          _ => content_h
        }
      }
      {
        node,
        x,
        y,
        w: width,
        h: node_h,
        children: [],
        content_h,
        scrolled_by: 0.0,
      }
    }
    Button => {
      let content_h = intrinsic_height(node, width, measure)
      let h = if height_override > 0.0 {
        height_override
      } else {
        match prop_size(node.props, "height") {
          Some(Px(n)) => n
          _ => content_h
        }
      }
      { node, x, y, w: width, h, children: [], content_h, scrolled_by: 0.0, }
    }
    TextInput => {
      let content_h = 36.0
      let h = if height_override > 0.0 {
        height_override
      } else {
        match prop_size(node.props, "height") {
          Some(Px(n)) => n
          _ => content_h
        }
      }
      { node, x, y, w: width, h, children: [], content_h, scrolled_by: 0.0, }
    }
    Spacer => {
      let h = if height_override > 0.0 { height_override } else { 0.0 }
      { node, x, y, w: width, h, children: [], content_h: h, scrolled_by: 0.0, }
    }
    Shape => {
      let h = if height_override > 0.0 {
        height_override
      } else {
        match prop_size(node.props, "height") {
          Some(Px(n)) => n
          _ => 24.0
        }
      }
      { node, x, y, w: width, h, children: [], content_h: h, scrolled_by: 0.0, }
    }
    Image => {
      let h = if height_override > 0.0 {
        height_override
      } else {
        match prop_size(node.props, "height") {
          Some(Px(n)) => n
          _ => 40.0
        }
      }
      { node, x, y, w: width, h, children: [], content_h: h, scrolled_by: 0.0, }
    }
    Custom(_) => {
      let h = if height_override > 0.0 { height_override } else { 80.0 }
      { node, x, y, w: width, h, children: [], content_h: h, scrolled_by: 0.0, }
    }
  }
}
