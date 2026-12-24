///|
#derive(Eq, Debug)
pub struct UiProgress {
  id : String
  title : UiText
  completed : Int32?
  total : Int32
  label : UiText
}

///|
pub fn progress(
  id : String,
  title : UiText,
  completed? : Int32,
  total~ : Int32 = 100,
  label? : UiText,
) -> UiItem {
  let total = total.max(1)
  let completed = completed.map(n => n.clamp(min=0, max=total))
  let label = match (label, completed) {
    (Some(text), _) => text
    (None, None) => Literal("…")
    (None, Some(n)) => {
      let percent = (n.to_int64() * 100L / total.to_int64()).to_int()
      Literal("\{percent}%")
    }
  }
  Progress({ id, title, completed, total, label, })
}

///|
fn UiProgress::to_json_value(self : UiProgress) -> Json {
  Json::object({
    "kind": "progress",
    "id": Json(self.id),
    "title": self.title.to_json_value(),
    "label": self.label.to_json_value(),
    "completed": match self.completed {
      Some(n) => Json(n)
      None => Json::null()
    },
    "total": Json(self.total),
  })
}

///|
fn UiProgress::read(raw : Json) -> Result[UiProgress, String] {
  guard raw
    is {
      "id": String(id),
      "title": title,
      "label": label,
      "completed": count,
      "total": maximum,
      ..
    } &&
    id != "" &&
    row_number(maximum, 1, 2147483647) is Some(total) &&
    UiText::from_json_value(title) is Ok(title) &&
    UiText::from_json_value(label) is Ok(label) else {
    return Err("invalid UiItem.progress")
  }
  let completed = match count {
    Null => None
    _ => {
      guard row_number(count, 0, total) is Some(n) else {
        return Err("invalid UiItem.progress.completed")
      }
      Some(n)
    }
  }
  Ok({ id, title, label, completed, total, })
}
