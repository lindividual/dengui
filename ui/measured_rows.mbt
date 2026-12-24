///|
pub struct MeasuredRows {
  count : Int32
  estimate : Double
  priv blocks : Map[Int32, HeightBlock]
  priv tree : Map[Int32, Double]
  priv mut total : Double
}

///|
priv enum HeightBlock {
  Single(Int32, Double)
  Dense(FixedArray[Double])
}

///|
const BLOCK_SIZE = 32

///|
fn block_height(
  block : HeightBlock?,
  slot : Int32,
  estimate : Double,
) -> Double {
  match block {
    Some(Single(i, h)) if i == slot => h
    Some(Dense(values)) => values[slot]
    _ => estimate
  }
}

///|
#derive(Eq, Debug, ToJson)
pub struct RowAnchor {
  index : Int32
  inset : Double
  bottom : Bool
}

///|
pub fn RowAnchor::at(index : Int32) -> RowAnchor {
  { index: index.max(0), inset: 0.0, bottom: false, }
}

///|
fn valid_height(h : Double) -> Bool {
  h > 0.0 && h <= 2147483647.0
}

///|
pub fn MeasuredRows::new(count : Int32, estimate~ : Double) -> MeasuredRows {
  let n = count.max(0)
  let h = if valid_height(estimate) { estimate } else { 1.0 }
  {
    count: n,
    estimate: h,
    blocks: Map([]),
    tree: Map([]),
    total: n.to_double() * h,
  }
}

///|
pub fn MeasuredRows::measure(
  self : MeasuredRows,
  index : Int32,
  height : Double,
) -> Bool {
  guard index >= 0 && index < self.count && valid_height(height) else {
    return false
  }
  let block = index / BLOCK_SIZE
  let slot = index % BLOCK_SIZE
  let data = self.blocks.get(block)
  let previous = block_height(data, slot, self.estimate)
  if previous == height {
    return false
  }
  match data {
    None => self.blocks[block] = Single(slot, height)
    Some(Single(i, h)) =>
      if i != slot {
        let values = FixedArray::make(BLOCK_SIZE, self.estimate)
        values[i] = h
        values[slot] = height
        self.blocks[block] = Dense(values)
      } else if height == self.estimate {
        self.blocks.remove(block)
      } else {
        self.blocks[block] = Single(slot, height)
      }
    Some(Dense(values)) => {
      values[slot] = height
      if height == self.estimate && values.all(h => h == self.estimate) {
        self.blocks.remove(block)
      }
    }
  }
  let change = height - previous
  self.total += change
  let limit = self.count / BLOCK_SIZE
  let mut i = block + 1
  while i <= limit {
    match self.tree.get(i) {
      None => self.tree[i] = change
      Some(old) => {
        let delta = old + change
        if delta == 0.0 {
          self.tree.remove(i)
        } else {
          self.tree[i] = delta
        }
      }
    }
    i += i & -i
  }
  true
}

///|
fn MeasuredRows::block_delta(self : MeasuredRows, i : Int32) -> Double {
  if i == 0 {
    0.0
  } else {
    self.block_delta(i & (i - 1)) + self.tree.get_or_default(i, 0.0)
  }
}

///|
pub fn MeasuredRows::offset(self : MeasuredRows, index : Int32) -> Double {
  if index >= self.count {
    return self.total
  }
  if index <= 0 {
    return 0.0
  }
  let block = index / BLOCK_SIZE
  let mut delta = self.block_delta(block)
  let tail = index % BLOCK_SIZE
  match self.blocks.get(block) {
    Some(Dense(values)) =>
      for j in 0..<tail {
        delta += values[j] - self.estimate
      }
    Some(Single(j, h)) if j < tail => delta += h - self.estimate
    _ => ()
  }
  index.to_double() * self.estimate + delta
}

///|
fn MeasuredRows::prefix(
  self : MeasuredRows,
  y : Double,
  inclusive~ : Bool,
) -> Int32 {
  let blocks = self.count / BLOCK_SIZE
  let mut step = 1
  while step <= blocks / 2 {
    step = step << 1
  }
  let mut i = 0
  let mut deviation = 0.0
  while step > 0 {
    if step <= blocks - i {
      let next = i + step
      let d = deviation + self.tree.get_or_default(next, 0.0)
      let edge = (next * BLOCK_SIZE).to_double() * self.estimate + d
      if edge < y || (inclusive && edge == y) {
        deviation = d
        i = next
      }
    }
    step = step >> 1
  }
  let start = i * BLOCK_SIZE
  let block = self.blocks.get(i)
  let length = (self.count - start).min(BLOCK_SIZE - 1)
  for j in 0..<length {
    deviation += block_height(block, j, self.estimate) - self.estimate
    let edge = (start + j + 1).to_double() * self.estimate + deviation
    if edge > y || (!inclusive && edge == y) {
      return start + j
    }
  }
  start + length
}

///|
priv struct ScrollSpace {
  extent : Double
  range : Double
  logical_range : Double
}

///|
fn MeasuredRows::space(
  self : MeasuredRows,
  viewport : Double,
  limit : Double?,
) -> ScrollSpace {
  let extent = match limit {
    Some(bound) if bound.is_finite() =>
      self.total.min(bound.max(viewport + 1.0))
    _ => self.total
  }
  {
    extent,
    range: (extent - viewport).max(0.0),
    logical_range: (self.total - viewport).max(0.0),
  }
}

///|
fn ScrollSpace::locate(self : ScrollSpace, scroll : Double) -> (Double, Double) {
  let y = if scroll.is_nan() {
    0.0
  } else {
    scroll.clamp(min=0.0, max=self.range)
  }
  let logical = if self.range == self.logical_range {
    y
  } else {
    y / self.range * self.logical_range
  }
  (y, logical)
}

///|
pub fn MeasuredRows::anchor(
  self : MeasuredRows,
  scroll~ : Double,
  viewport~ : Double,
  extent_limit? : Double,
  gap~ : Double = 0.0,
) -> RowAnchor {
  guard self.count > 0 && viewport > 0.0 && viewport.is_finite() else {
    return { index: 0, inset: 0.0, bottom: false, }
  }
  let space = self.space(viewport, extent_limit)
  let (y, top) = space.locate(scroll)
  let index = self.prefix(top, inclusive=true).min(self.count - 1)
  let bottom = space.range > 0.0 && y == space.range
  if gap > 0.0 && gap.is_finite() && index + 1 < self.count {
    let remaining = self.offset(index + 1) - top
    if remaining > 0.0 && remaining <= gap {
      return { index: index + 1, inset: -remaining, bottom, }
    }
  }
  { index, inset: (top - self.offset(index)).max(0.0), bottom, }
}

///|
pub fn MeasuredRows::restore(
  self : MeasuredRows,
  anchor : RowAnchor,
  viewport~ : Double,
  extent_limit? : Double,
) -> Double {
  guard self.count > 0 && viewport > 0.0 && viewport.is_finite() else {
    return 0.0
  }
  let space = self.space(viewport, extent_limit)
  if anchor.bottom || space.range == 0.0 {
    return space.range
  }
  let index = anchor.index.min(self.count - 1)
  let height = block_height(
    self.blocks.get(index / BLOCK_SIZE),
    index % BLOCK_SIZE,
    self.estimate,
  )
  let inset = if anchor.inset < height {
    anchor.inset
  } else {
    (height - 1.0).max(0.0)
  }
  let logical = (self.offset(index) + inset).clamp(
    min=0.0,
    max=space.logical_range,
  )
  if space.logical_range == space.range {
    logical
  } else {
    let physical = logical / space.logical_range * space.range
    if physical / space.range * space.logical_range < logical {
      (physical + physical * 4.440892098500626e-16).min(space.range)
    } else {
      physical
    }
  }
}

///|
pub fn MeasuredRows::window(
  self : MeasuredRows,
  scroll~ : Double,
  viewport~ : Double,
  overscan~ : Int32 = 4,
  extent_limit? : Double,
) -> RowWindow {
  guard self.count > 0 && viewport > 0.0 && viewport.is_finite() else {
    return { start: 0, end: 0, first: 0, offset: 0.0, extent: 0.0, }
  }
  let space = self.space(viewport, extent_limit)
  let (y, top) = space.locate(scroll)
  let first = self.prefix(top, inclusive=true).min(self.count - 1)
  let last = self
    .prefix(top + viewport, inclusive=false)
    .min(self.count - 1)
    .max(first)
  let margin = overscan.max(0)
  let start = (first - margin).max(0)
  let end = last + 1 + margin.min(self.count - 1 - last)
  {
    start,
    end,
    first,
    offset: y + (self.offset(start) - top),
    extent: space.extent,
  }
}
