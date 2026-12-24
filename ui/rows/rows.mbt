///|
pub fn[Model, Key : Eq] source(
  select : (Model, @core.Environment) -> Key,
  count~ : (Key) -> Int32,
  item~ : (Key, Int32) -> @ui.UiItem,
) -> @core.Slice[Model] {
  @core.Slice::interactive_rows(select, count~, item=fn(key, address) {
    let row = item(key, address.index)
    match row {
      Row(id~, action=None, actions=[], ..) if id != "" =>
        Ok({ value: row.to_json_value(), action: None, })
      Row(id~, disabled~, action=Some(action), actions=[], tone~, ..) => {
        guard id != "" else { return Err("paged action needs an ID") }
        let event = match action.paged_event(tone) {
          Ok(event) => event
          Err(message) => return Err(message)
        }
        let value = row.to_json_value()
        guard value is { "action": Object(encoded), .. } else {
          return Err("invalid action row")
        }
        encoded["event_json"] = address.event(id)
        Ok({ value, action: if disabled { None } else { Some((id, event)) }, })
      }
      _ => Err("expected a named Row without secondary actions")
    }
  })
}

///|
pub fn[Model, Event] command(
  session : @ui.UiSession,
  core : @core.Core[Model, Event],
  input : Json,
) -> Json {
  session.command(
    input,
    read_page=fn(key, offset, limit, generation) {
      core
      .read_rows(key, offset~, limit~, generation?)
      .map(page => page.to_json_value())
    },
    read_row=fn(key, index, generation) {
      match core.read_rows(key, offset=index, generation~, limit=1) {
        Ok({ items: [row], .. }) => Ok(row)
        Ok(_) => Err("row out of range")
        Err(message) => Err(message)
      }
    },
  )
}
