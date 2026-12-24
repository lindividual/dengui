///|
#derive(Debug, Eq, ToJson)
pub struct RowWindow {
  start : Int32
  end : Int32
  first : Int32
  offset : Double
  extent : Double
}

///|
pub fn row_window(
  count : Int32,
  row_height~ : Int32,
  viewport~ : Int32,
  scroll~ : Double,
  overscan~ : Int32 = 4,
  extent_limit? : Int32,
) -> RowWindow {
  if count <= 0 || row_height <= 0 || viewport <= 0 {
    return { start: 0, end: 0, first: 0, offset: 0.0, extent: 0.0, }
  }
  let h = row_height.to_double()
  let height = viewport.to_double()
  let logical = count.to_double() * h
  let extent = match extent_limit {
    Some(limit) => logical.min(limit.to_double().max(height + 1.0))
    None => logical
  }
  let range = (extent - height).max(0.0)
  let y = if scroll.is_nan() { 0.0 } else { scroll.max(0.0).min(range) }
  let top = if extent == logical { y } else { y / range * (logical - height) }
  let first = (top / h).floor().to_int().min(count - 1)
  let after = ((top + height) / h).ceil().min(count.to_double()).to_int()
  let margin = overscan.max(0)
  let start = (first - margin).max(0)
  let end = after + margin.min(count - after)
  { start, end, first, offset: y + (start.to_double() * h - top), extent, }
}
