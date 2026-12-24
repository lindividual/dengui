///|
/// Deterministic amounts in the range 1,000..500,999 cents.
/// Reduce the index first so the product fits in UInt32 on every backend.
pub fn cents(i : Int32) -> Int32 {
  (i.reinterpret_as_uint() % 500000U * 7919U % 500000U).reinterpret_as_int() +
  1000
}

///|
/// Only the ordering is retained. Row display data is created on demand.
struct Orders {
  indices : FixedArray[Int32]
  mut sorted : Bool
}

///|
/// Example: `let rows = @gui_bench.Orders::new(10000)`.
pub fn Orders::new(count : Int32) -> Orders {
  { indices: FixedArray::makei(count.max(0), i => i), sorted: false, }
}

///|
/// Stable descending counting sort over the fixture's bounded amount domain.
/// Repeated clicks alternate between amount order and source order.
pub fn Orders::toggle_sort(self : Orders) -> Unit {
  let indices = self.indices
  if self.sorted {
    for i in 0..<indices.length() {
      indices[i] = i
    }
  } else {
    let ranks = FixedArray::make(500000, 0)
    for i in 0..<indices.length() {
      ranks[cents(i) - 1000] += 1
    }
    let mut cursor = 0
    for k in 0..<ranks.length() {
      let key = ranks.length() - k - 1
      let n = ranks[key]
      ranks[key] = cursor
      cursor += n
    }
    for i in 0..<indices.length() {
      let key = cents(i) - 1000
      indices[ranks[key]] = i
      ranks[key] += 1
    }
  }
  self.sorted = !self.sorted
}

///|
/// Indices for the visible range, plus the host's positioning instructions.
pub fn Orders::window(self : Orders, scroll : Double, height : Int32) -> Json {
  let w = @ui.row_window(
    self.indices.length(),
    row_height=52,
    viewport=height,
    scroll~,
    extent_limit=8000000,
  )
  let rows : Array[Json] = []
  for i in w.start..<w.end {
    let id = self.indices[i]
    rows.push(Json::array([Json(id), Json(cents(id)), Json(id * 37 % 101)]))
  }
  Json::object({
    "window": Json(w),
    "rows": Json::array(rows),
    "sorted": Json(self.sorted),
  })
}
