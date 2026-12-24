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
pub struct RowAddress {
  key : String
  generation : Int32
  index : Int32
}

///|
pub(all) struct RowBinding {
  value : Json
  action : (String, Json)?
}

///|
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
#derive(Debug, Eq)
pub struct RowPage {
  rev : Int32
  generation : Int32
  offset : Int32
  total : Int32
  items : Array[Json]
}

///|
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
pub fn[Model, Key : Eq] Slice::rows(
  select : (Model, Environment) -> Key,
  count~ : (Key) -> Int32,
  item~ : (Key, Int32) -> Json,
) -> Slice[Model] {
  row_slice(select, count, key => Plain(i => item(key, i)), None, None)
}

///|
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
