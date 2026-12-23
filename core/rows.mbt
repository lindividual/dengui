///|
priv struct RowSource {
  count : Int32
  generation : Int32
  reader : RowReader
}

///|
priv enum RowReader {
  Plain((Int32) -> Json)
  Interactive((RowAddress) -> Result[RowBinding, String])
}

///|
/// Position in a particular generation of a named projection.
pub struct RowAddress {
  key : String
  generation : Int32
  index : Int32
}

///|
/// Public row representation and an optional ID and event kept in the runtime.
pub(all) struct RowBinding {
  value : Json
  action : (String, Json)?
}

///|
/// Send this reference through the ordinary dispatch path. The runtime
/// resolves the event again against the current source before reduction.
pub fn RowAddress::event(self : RowAddress, id : String) -> Json {
  Json::object({
    "$dengui_row": Json::object({
      "key": Json(self.key),
      "generation": Json(self.generation),
      "index": Json(self.index),
      "id": Json(id),
    }),
  })
}

///|
/// A bounded response from an immutable projection. A generation belongs
/// to a single named source within a single runtime.
#derive(Debug, Eq)
pub struct RowPage {
  rev : Int32
  generation : Int32
  offset : Int32
  total : Int32
  items : Array[Json]
}

///|
/// Encode a response with the same pagination fields as the debug command.
/// Example: `let wire = page.to_json_value().stringify()`.
pub fn RowPage::to_json_value(self : RowPage) -> Json {
  let end = self.offset + self.items.length()
  Json::object({
    "ok": true,
    "rev": Json(self.rev),
    "generation": Json(self.generation),
    "offset": Json(self.offset),
    "total": Json(self.total),
    "items": Json::array(self.items),
    "next_offset": if end < self.total {
      Json(end)
    } else {
      Json::null()
    },
  })
}

///|
/// Project a list on demand. The step contains only its count and generation.
/// Include every dependency of count and item in the immutable key. Both
/// functions must be pure so reads can be repeated without side effects.
///
/// ```mbt check
/// test {
///   let source : @core.Slice[Int32] = @core.Slice::rows(
///     fn(n, _) { n },
///     count=fn(n) { n },
///     item=fn(_, i) { Json(i) },
///   )
///   let spec : @core.AppSpec[Int32, Unit] = @core.AppSpec::new(
///     init=fn() { @core.pure(1000000) },
///     update=fn(_, m) { @core.pure(m) },
///     view_model=fn(n, _) { Json(n) },
///     decode_event=fn(_) { Err("typed only") },
///   )
///   let c = @core.Core::with_slices(spec, { "log": source })
///   ignore(c.snapshot())
///   guard c.read_rows("log", offset=999999, limit=5) is Ok(page) else {
///     fail("missing log")
///   }
///   assert_true(page.items is [999999])
/// }
/// ```
pub fn[Model, Key : Eq] Slice::rows(
  select : (Model, Environment) -> Key,
  count~ : (Key) -> Int32,
  item~ : (Key, Int32) -> Json,
) -> Slice[Model] {
  row_slice(select, count, key => Plain(i => item(key, i)), None, None)
}

///|
/// Project rows with optional actions. Include every dependency of both
/// presentation and activation in the immutable selection key. For semantic
/// lists use `source` from `dengui/ui/rows`.
pub fn[Model, Key : Eq] Slice::interactive_rows(
  select : (Model, Environment) -> Key,
  count~ : (Key) -> Int32,
  item~ : (Key, RowAddress) -> Result[RowBinding, String],
) -> Slice[Model] {
  row_slice(
    select,
    count,
    key => Interactive(address => item(key, address)),
    None,
    None,
  )
}

///|
fn[Model, Key : Eq] row_slice(
  select : (Model, Environment) -> Key,
  count : (Key) -> Int32,
  reader : (Key) -> RowReader,
  previous : Key?,
  source : RowSource?,
) -> Slice[Model] {
  {
    source,
    evaluate_wire: None,
    evaluate_patch: None,
    materialize_wire: None,
    encode_dgw2: None,
    evaluate: fn(m, env) {
      let key = select(m, env)
      if previous is Some(old) && old == key {
        return None
      }
      let generation = match source {
        Some(s) if s.generation < 2147483647 => s.generation + 1
        _ => 1
      }
      let n = count(key).max(0)
      let next : RowSource = { count: n, generation, reader: reader(key), }
      let descriptor = Json::object({
        "count": Json(n),
        "generation": Json(generation),
      })
      Some(
        (row_slice(select, count, reader, Some(key), Some(next)), descriptor),
      )
    },
  }
}

///|
/// Read at most 100 rows from the current projection. Pass the generation
/// from the slice descriptor to reject a request based on an older list.
/// Example: `c.read_rows("log", offset=15, limit=5, generation=1)`.
pub fn[Model, Event] Core::read_rows(
  self : Core[Model, Event],
  key : String,
  offset~ : Int32 = 0,
  limit~ : Int32 = 20,
  generation? : Int32,
) -> Result[RowPage, String] {
  guard offset >= 0 && limit >= 1 && limit <= 100 else {
    return Err("invalid row range")
  }
  guard self.started &&
    self.slice_state.get(key) is Some(slice) &&
    slice.source is Some(source) else {
    return Err("no active row source: " + key)
  }
  if generation is Some(g) && g != source.generation {
    return Err("stale row generation")
  }
  let size = (source.count - offset).max(0).min(limit)
  let items = match source.reader {
    Plain(item) => Array::makei(size, i => item(offset + i))
    Interactive(render) => {
      let rows = Array(capacity=size)
      for i in 0..<size {
        match
          render({ key, generation: source.generation, index: offset + i, }) {
          Ok(row) => rows.push(row.value)
          Err(message) => return Err(message)
        }
      }
      rows
    }
  }
  Ok({
    rev: self.rev,
    generation: source.generation,
    offset,
    total: source.count,
    items,
  })
}

///|
fn[Model, Event] Core::resolve_row_event(
  self : Core[Model, Event],
  raw : Json,
) -> Result[Json, String] {
  guard raw is Object(fields) &&
    fields.length() == 4 &&
    raw
    is {
      "key": String(key),
      "generation": Number(g, ..),
      "index": Number(n, ..),
      "id": String(id),
      ..
    } &&
    id != "" &&
    positive_int32(g) &&
    (n == 0.0 || positive_int32(n)) else {
    return Err("invalid row reference")
  }
  guard self.started &&
    self.slice_state.get(key) is Some({ source: Some(source), .. }) &&
    source.reader is Interactive(render) else {
    return Err("no interactive source: " + key)
  }
  guard source.generation == g.to_int() && n.to_int() < source.count else {
    return Err("stale or out-of-range row")
  }
  match render({ key, generation: source.generation, index: n.to_int(), }) {
    Ok({ action: Some((current, event)), .. }) if current == id => Ok(event)
    Ok(_) => Err("row changed or unavailable")
    Err(message) => Err(message)
  }
}
