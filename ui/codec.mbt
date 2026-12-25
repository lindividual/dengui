///|
priv suberror CodecErr {
  CodecErr(String)
}

///|
fn[T] run_codec(f : () -> T raise CodecErr) -> Result[T, String] {
  Ok(f()) catch {
    CodecErr(msg) => Err(msg)
  }
}

///|
fn[T] lift(res : Result[T, String]) -> T raise CodecErr {
  match res {
    Ok(v) => v
    Err(e) => raise CodecErr(e)
  }
}

///|
fn[T] lift_ctx(res : Result[T, String], ctx : String) -> T raise CodecErr {
  match res {
    Ok(v) => v
    Err(e) => raise CodecErr(ctx + ": " + e)
  }
}

///|
fn[T] opt_json(v : T?, f : (T) -> Json) -> Json {
  match v {
    Some(x) => f(x)
    None => Json::null()
  }
}

///|
fn opt_to_json(v : String?) -> Json {
  opt_json(v, Json::string)
}

///|
fn opt_text_to_json(v : UiText?) -> Json {
  opt_json(v, UiText::to_json_value)
}

///|
fn opt_icon_to_json(v : UiIcon?) -> Json {
  opt_json(v, UiIcon::to_json_value)
}

///|
fn r_obj(json : Json, label : String) -> Map[String, Json] raise CodecErr {
  guard json is Object(m) else {
    raise CodecErr("expected object for " + label)
  }
  m
}

///|
fn r_str(
  obj : Map[String, Json],
  key : String,
  ctx : String,
) -> String raise CodecErr {
  match obj.get(key) {
    Some(String(s)) => s
    Some(_) => raise CodecErr("expected string for " + ctx + "." + key)
    None => raise CodecErr("missing " + ctx + "." + key)
  }
}

///|
fn o_str(
  obj : Map[String, Json],
  key : String,
  ctx : String,
) -> String? raise CodecErr {
  match obj.get(key) {
    None | Some(Null) => None
    Some(String(s)) => Some(s)
    Some(_) => raise CodecErr("expected string or null for " + ctx + "." + key)
  }
}

///|
fn r_bool(
  obj : Map[String, Json],
  key : String,
  ctx : String,
) -> Bool raise CodecErr {
  match obj.get(key) {
    Some(True) => true
    Some(False) => false
    Some(_) => raise CodecErr("expected bool for " + ctx + "." + key)
    None => raise CodecErr("missing " + ctx + "." + key)
  }
}

///|
fn o_bool(
  obj : Map[String, Json],
  key : String,
  default : Bool,
  ctx : String,
) -> Bool raise CodecErr {
  match obj.get(key) {
    None | Some(Null) => default
    Some(True) => true
    Some(False) => false
    Some(_) => raise CodecErr("expected bool for " + ctx + "." + key)
  }
}

///|
fn r_num(
  obj : Map[String, Json],
  key : String,
  ctx : String,
) -> Double raise CodecErr {
  match obj.get(key) {
    Some(Number(n, ..)) if n.is_finite() => n
    Some(_) => raise CodecErr("expected finite number for " + ctx + "." + key)
    None => raise CodecErr("missing " + ctx + "." + key)
  }
}

///|
fn r_int_range(
  raw : Json?,
  lo : Int32,
  hi : Int32,
  label : String,
  required~ : Bool,
  default~ : Int32 = 0,
) -> Int32? raise CodecErr {
  match raw {
    None | Some(Null) =>
      if required {
        raise CodecErr("missing " + label)
      } else {
        Some(default)
      }
    Some(Number(n, ..)) if n.is_finite() &&
      n.floor() == n &&
      n >= lo.to_double() &&
      n <= hi.to_double() => Some(n.to_int())
    Some(_) => raise CodecErr("invalid " + label)
  }
}

///|
fn o_int_range(
  obj : Map[String, Json],
  key : String,
  lo : Int32,
  hi : Int32,
  ctx : String,
) -> Int32? raise CodecErr {
  match obj.get(key) {
    None | Some(Null) => None
    Some(Number(n, ..)) if n.is_finite() &&
      n.floor() == n &&
      n >= lo.to_double() &&
      n <= hi.to_double() => Some(n.to_int())
    Some(_) => raise CodecErr("invalid " + ctx + "." + key)
  }
}

///|
fn r_text(
  obj : Map[String, Json],
  key : String,
  label : String,
) -> UiText raise CodecErr {
  match obj.get(key) {
    Some(raw) => lift_ctx(UiText::from_json_value(raw), label)
    None => raise CodecErr("missing " + label)
  }
}

///|
fn o_text(
  obj : Map[String, Json],
  key : String,
  ctx : String,
) -> UiText? raise CodecErr {
  match obj.get(key) {
    None | Some(Null) => None
    Some(raw) => Some(lift_ctx(UiText::from_json_value(raw), ctx + "." + key))
  }
}

///|
fn o_icon(
  obj : Map[String, Json],
  key : String,
  ctx : String,
) -> UiIcon? raise CodecErr {
  match obj.get(key) {
    None | Some(Null) => None
    Some(raw) => Some(lift_ctx(UiIcon::from_json_value(raw), ctx + "." + key))
  }
}

///|
fn[T] r_decoded(
  obj : Map[String, Json],
  key : String,
  ctx : String,
  decode : (Json) -> Result[T, String],
) -> T raise CodecErr {
  match obj.get(key) {
    Some(raw) => lift_ctx(decode(raw), ctx + "." + key)
    None => raise CodecErr("missing " + ctx + "." + key)
  }
}

///|
fn[T] o_decoded(
  obj : Map[String, Json],
  key : String,
  ctx : String,
  decode : (Json) -> Result[T, String],
) -> T? raise CodecErr {
  match obj.get(key) {
    None | Some(Null) => None
    Some(raw) => Some(lift_ctx(decode(raw), ctx + "." + key))
  }
}

///|
fn[T] r_arr_map(
  obj : Map[String, Json],
  key : String,
  ctx : String,
  decode : (Json) -> Result[T, String],
  required~ : Bool = true,
  max_len~ : Int32 = -1,
  min_len~ : Int32 = 0,
) -> Array[T] raise CodecErr {
  let out : Array[T] = []
  match obj.get(key) {
    None | Some(Null) if !required => out
    Some(Array(arr)) => {
      if arr.length() < min_len || (max_len >= 0 && arr.length() > max_len) {
        raise CodecErr("invalid " + ctx + "." + key + " count")
      }
      for idx, raw in arr {
        out.push(
          lift_ctx(decode(raw), ctx + "." + key + "[" + idx.to_string() + "]"),
        )
      }
      out
    }
    _ => raise CodecErr("expected array for " + ctx + "." + key)
  }
}

///|
fn r_slot_id(
  obj : Map[String, Json],
  key : String,
  ctx : String,
) -> String raise CodecErr {
  let s = r_str(obj, key, ctx)
  guard !s.is_empty() && !s.has_prefix("$") && !s.contains(".$") else {
    raise CodecErr("invalid " + ctx + "." + key)
  }
  s
}

///|
fn[T] wire_enum_from_json(
  json : Json,
  label : String,
  from_wire : (String) -> T?,
) -> Result[T, String] {
  match json {
    String(s) =>
      match from_wire(s) {
        Some(v) => Ok(v)
        None => Err("unknown " + label + ": " + s)
      }
    _ => Err("expected string for " + label)
  }
}

///|
fn is_safe_rich_link(url : String) -> Bool {
  url.has_prefix("https://") ||
  url.has_prefix("http://") ||
  url.has_prefix("mailto:")
}

///|
pub fn UiTextSpan::to_json_value(self : UiTextSpan) -> Json {
  let obj : Map[String, Json] = {
    "text": Json::string(self.text),
    "bold": Json::boolean(self.bold),
    "italic": Json::boolean(self.italic),
    "code": Json::boolean(self.code),
    "strikethrough": Json::boolean(self.strikethrough),
    "underline": Json::boolean(self.underline),
  }
  if self.tone is Some(t) {
    obj["tone"] = Json::string(t.to_wire())
  }
  if self.link is Some(url) {
    obj["link"] = Json::string(url)
  }
  Json::object(obj)
}

///|
pub fn UiTextSpan::from_json_value(json : Json) -> Result[UiTextSpan, String] {
  run_codec(() => {
    let obj = r_obj(json, "UiTextSpan")
    let text = r_str(obj, "text", "UiTextSpan")
    let tone = match obj.get("tone") {
      None | Some(Null) => None
      Some(String(s)) => UiTone::from_wire(s)
      Some(_) => raise CodecErr("expected string for UiTextSpan.tone")
    }
    let link = match o_str(obj, "link", "UiTextSpan") {
      Some(url) => {
        guard is_safe_rich_link(url) else {
          raise CodecErr("invalid UiTextSpan.link scheme")
        }
        Some(url)
      }
      None => None
    }
    {
      text,
      bold: o_bool(obj, "bold", false, "UiTextSpan"),
      italic: o_bool(obj, "italic", false, "UiTextSpan"),
      code: o_bool(obj, "code", false, "UiTextSpan"),
      strikethrough: o_bool(obj, "strikethrough", false, "UiTextSpan"),
      underline: o_bool(obj, "underline", false, "UiTextSpan"),
      tone,
      link,
    }
  })
}

///|
pub fn UiText::to_json_value(self : UiText) -> Json {
  match self {
    Literal(text) => { "kind": "literal", "text": Json(text) }
    Key(key, args) => {
      let args_obj : Map[String, Json] = Map([])
      for k, v in args {
        args_obj[k] = Json::string(v)
      }
      { "kind": "key", "key": Json(key), "args": Json::object(args_obj) }
    }
    Rich(rich) => {
      let obj : Map[String, Json] = {
        "kind": Json::string("rich"),
        "spans": Json::array(rich.spans.map(sp => sp.to_json_value())),
      }
      if rich.line_limit is Some(lim) {
        obj["line_limit"] = Json::number(lim.to_double())
      }
      if rich.selectable {
        obj["selectable"] = Json::boolean(true)
      }
      Json::object(obj)
    }
  }
}

///|
pub fn UiText::from_json_value(json : Json) -> Result[UiText, String] {
  run_codec(() => {
    let obj = r_obj(json, "UiText")
    let kind = r_str(obj, "kind", "UiText")
    match kind {
      "literal" => Literal(r_str(obj, "text", "UiText"))
      "key" => {
        let key = r_str(obj, "key", "UiText")
        let args : Map[String, String] = Map([])
        match obj.get("args") {
          None | Some(Null) => ()
          Some(Object(m)) =>
            for k, v in m {
              guard v is String(s) else {
                raise CodecErr("expected string arg for UiText.args." + k)
              }
              args[k] = s
            }
          Some(_) => raise CodecErr("expected object for UiText.args")
        }
        Key(key, args)
      }
      "rich" => {
        let spans = r_arr_map(
          obj,
          "spans",
          "UiText",
          UiTextSpan::from_json_value,
        )
        let line_limit = o_int_range(obj, "line_limit", 1, 2147483647, "UiText")
        let selectable = o_bool(obj, "selectable", false, "UiText")
        Rich({ spans, line_limit, selectable, })
      }
      _ => raise CodecErr("unknown UiText.kind: " + kind)
    }
  })
}

///|
pub fn UiTone::to_wire(self : UiTone) -> String {
  match self {
    Default => "default"
    Secondary => "secondary"
    Accent => "accent"
    Destructive => "destructive"
    Positive => "positive"
    Warning => "warning"
  }
}

///|
pub fn UiTone::from_wire(s : String) -> UiTone? {
  match s {
    "default" => Some(Default)
    "secondary" => Some(Secondary)
    "accent" => Some(Accent)
    "destructive" => Some(Destructive)
    "positive" => Some(Positive)
    "warning" => Some(Warning)
    _ => None
  }
}

///|
pub fn UiTone::to_json_value(self : UiTone) -> Json {
  Json::string(self.to_wire())
}

///|
pub fn UiTone::from_json_value(json : Json) -> Result[UiTone, String] {
  wire_enum_from_json(json, "UiTone", UiTone::from_wire)
}

///|
fn valid_svg_path(d : String) -> Bool {
  guard d.length() > 0 && d.length() <= 2048 else { return false }
  let mut has_move = false
  for c in d {
    if c == 'M' || c == 'm' {
      has_move = true
    }
    guard c
      is ('a'..<='z'
      | 'A'..<='Z'
      | '0'..<='9'
      | ' '
      | '.'
      | ','
      | '-'
      | '+'
      | '\t'
      | '\n'
      | '\r') else {
      return false
    }
  }
  has_move
}

///|
pub fn UiIcon::valid(self : UiIcon) -> Bool {
  match self {
    Svg(d) => valid_svg_path(d)
    Asset(src) => local_asset(src)
    _ => true
  }
}

///|
let builtin_icons : Array[(String, UiIcon)] = [
  ("sparkles", Sparkles),
  ("person", Person),
  ("globe", Globe),
  ("buildings", Buildings),
  ("chat", Chat),
  ("wrench", Wrench),
  ("sign_out", SignOut),
  ("search", Search),
  ("check", Check),
  ("refresh", Refresh),
  ("info", Info),
  ("warning", Warning),
  ("shield", Shield),
  ("clock", Clock),
  ("home", Home),
  ("bookmark", Bookmark),
  ("settings", Settings),
  ("heart", Heart),
  ("plus", Plus),
  ("trash", Trash),
  ("calendar", Calendar),
  ("mail", Mail),
]

///|
pub fn UiIcon::to_wire(self : UiIcon) -> String {
  match self {
    Svg(d) => "svg:" + d
    Asset(src) => "asset:" + src
    _ => {
      for pair in builtin_icons {
        if pair.1 == self {
          return pair.0
        }
      }
      "sparkles"
    }
  }
}

///|
pub fn UiIcon::from_wire(s : String) -> UiIcon? {
  if s.has_prefix("svg:") {
    let d = s.unsafe_substring(start=4, end=s.length())
    return if valid_svg_path(d) { Some(Svg(d)) } else { None }
  }
  if s.has_prefix("asset:") {
    let src = s.unsafe_substring(start=6, end=s.length())
    return if local_asset(src) { Some(Asset(src)) } else { None }
  }
  for pair in builtin_icons {
    if pair.0 == s {
      return Some(pair.1)
    }
  }
  None
}

///|
pub fn UiIcon::to_json_value(self : UiIcon) -> Json {
  Json::string(self.to_wire())
}

///|
pub fn UiIcon::from_json_value(json : Json) -> Result[UiIcon, String] {
  wire_enum_from_json(json, "UiIcon", UiIcon::from_wire)
}

///|
pub fn UiTitleMode::to_wire(self : UiTitleMode) -> String {
  match self {
    Large => "large"
    Inline => "inline"
  }
}

///|
pub fn UiTitleMode::from_wire(s : String) -> UiTitleMode? {
  match s {
    "large" => Some(Large)
    "inline" => Some(Inline)
    _ => None
  }
}

///|
pub fn UiTitleMode::to_json_value(self : UiTitleMode) -> Json {
  Json::string(self.to_wire())
}

///|
pub fn UiTitleMode::from_json_value(json : Json) -> Result[UiTitleMode, String] {
  wire_enum_from_json(json, "UiTitleMode", UiTitleMode::from_wire)
}

///|
pub fn UiAccessory::to_json_value(self : UiAccessory) -> Json {
  match self {
    Empty => { "kind": "none" }
    Chevron => { "kind": "chevron" }
    Checkmark => { "kind": "checkmark" }
    Badge(text) => { "kind": "badge", "text": text.to_json_value() }
  }
}

///|
pub fn UiAccessory::from_json_value(json : Json) -> Result[UiAccessory, String] {
  run_codec(() => {
    let obj = r_obj(json, "UiAccessory")
    let kind = r_str(obj, "kind", "UiAccessory")
    match kind {
      "none" => Empty
      "chevron" => Chevron
      "checkmark" => Checkmark
      "badge" => Badge(r_text(obj, "text", "UiAccessory.text"))
      _ => raise CodecErr("unknown UiAccessory.kind: " + kind)
    }
  })
}

///|
pub fn UiButtonRole::to_wire(self : UiButtonRole) -> String {
  match self {
    Primary => "primary"
    Secondary => "secondary"
    Destructive => "destructive"
    Plain => "plain"
  }
}

///|
pub fn UiButtonRole::from_wire(s : String) -> UiButtonRole? {
  match s {
    "primary" => Some(Primary)
    "secondary" => Some(Secondary)
    "destructive" => Some(Destructive)
    "plain" => Some(Plain)
    _ => None
  }
}

///|
pub fn UiButtonRole::to_json_value(self : UiButtonRole) -> Json {
  Json::string(self.to_wire())
}

///|
pub fn UiButtonRole::from_json_value(
  json : Json,
) -> Result[UiButtonRole, String] {
  wire_enum_from_json(json, "UiButtonRole", UiButtonRole::from_wire)
}

///|
pub fn UiPickerStyle::to_wire(self : UiPickerStyle) -> String {
  match self {
    Segmented => "segmented"
    Menu => "menu"
  }
}

///|
pub fn UiPickerStyle::from_wire(s : String) -> UiPickerStyle? {
  match s {
    "segmented" => Some(Segmented)
    "menu" => Some(Menu)
    _ => None
  }
}

///|
pub fn UiPickerStyle::to_json_value(self : UiPickerStyle) -> Json {
  Json::string(self.to_wire())
}

///|
pub fn UiPickerStyle::from_json_value(
  json : Json,
) -> Result[UiPickerStyle, String] {
  wire_enum_from_json(json, "UiPickerStyle", UiPickerStyle::from_wire)
}

///|
pub fn UiDateMode::to_wire(self : UiDateMode) -> String {
  match self {
    Date => "date"
    Time => "time"
    DateTime => "date_time"
  }
}

///|
pub fn UiDateMode::from_wire(s : String) -> UiDateMode? {
  match s {
    "date" => Some(Date)
    "time" => Some(Time)
    "date_time" => Some(DateTime)
    _ => None
  }
}

///|
pub fn UiDateMode::to_json_value(self : UiDateMode) -> Json {
  Json::string(self.to_wire())
}

///|
pub fn UiDateMode::from_json_value(json : Json) -> Result[UiDateMode, String] {
  wire_enum_from_json(json, "UiDateMode", UiDateMode::from_wire)
}

///|
pub fn UiKeyboard::to_wire(self : UiKeyboard) -> String {
  match self {
    Default => "default"
    Email => "email"
    Number => "number"
    Decimal => "decimal"
    Phone => "phone"
    Url => "url"
  }
}

///|
pub fn UiKeyboard::from_wire(s : String) -> UiKeyboard? {
  match s {
    "default" => Some(Default)
    "email" => Some(Email)
    "number" => Some(Number)
    "decimal" => Some(Decimal)
    "phone" => Some(Phone)
    "url" => Some(Url)
    _ => None
  }
}

///|
pub fn UiSubmitLabel::to_wire(self : UiSubmitLabel) -> String {
  match self {
    Default => "default"
    Done => "done"
    Next => "next"
    Go => "go"
    Search => "search"
    Send => "send"
  }
}

///|
pub fn UiSubmitLabel::from_wire(s : String) -> UiSubmitLabel? {
  match s {
    "default" => Some(Default)
    "done" => Some(Done)
    "next" => Some(Next)
    "go" => Some(Go)
    "search" => Some(Search)
    "send" => Some(Send)
    _ => None
  }
}

///|
pub fn UiChoice::to_json_value(self : UiChoice) -> Json {
  let obj : Map[String, Json] = {
    "value": Json::string(self.value),
    "label": self.label.to_json_value(),
  }
  if self.detail is Some(d) {
    obj["detail"] = d.to_json_value()
  }
  if self.icon is Some(i) {
    obj["icon"] = i.to_json_value()
  }
  Json::object(obj)
}

///|
pub fn UiChoice::from_json_value(json : Json) -> Result[UiChoice, String] {
  run_codec(() => {
    let obj = r_obj(json, "UiChoice")
    {
      value: r_str(obj, "value", "UiChoice"),
      label: r_text(obj, "label", "UiChoice.label"),
      detail: o_text(obj, "detail", "UiChoice"),
      icon: o_icon(obj, "icon", "UiChoice"),
    }
  })
}

///|
pub fn UiColumnAlign::to_wire(self : UiColumnAlign) -> String {
  match self {
    Start => "start"
    Center => "center"
    End => "end"
  }
}

///|
pub fn UiColumnAlign::from_wire(s : String) -> UiColumnAlign? {
  match s {
    "start" => Some(Start)
    "center" => Some(Center)
    "end" => Some(End)
    _ => None
  }
}

///|
pub fn UiSortDirection::to_wire(self : UiSortDirection) -> String {
  match self {
    Ascending => "asc"
    Descending => "desc"
  }
}

///|
pub fn UiSortDirection::from_wire(s : String) -> UiSortDirection? {
  match s {
    "asc" => Some(Ascending)
    "desc" => Some(Descending)
    _ => None
  }
}

///|
pub fn UiTableColumn::to_json_value(self : UiTableColumn) -> Json {
  let obj : Map[String, Json] = {
    "id": Json::string(self.id),
    "title": self.title.to_json_value(),
  }
  if self.align != Start {
    obj["align"] = Json::string(self.align.to_wire())
  }
  if self.sortable {
    obj["sortable"] = Json::boolean(true)
  }
  if self.width is Some(w) {
    obj["width"] = Json::number(w.to_double())
  }
  Json::object(obj)
}

///|
pub fn UiTableColumn::from_json_value(
  json : Json,
) -> Result[UiTableColumn, String] {
  run_codec(() => {
    let obj = r_obj(json, "UiTableColumn")
    let align = o_decoded(obj, "align", "UiTableColumn", raw => {
      wire_enum_from_json(raw, "UiTableColumn.align", UiColumnAlign::from_wire)
    }).unwrap_or(Start)
    {
      id: r_str(obj, "id", "UiTableColumn"),
      title: r_text(obj, "title", "UiTableColumn.title"),
      align,
      sortable: o_bool(obj, "sortable", false, "UiTableColumn"),
      width: o_int_range(
        obj, "width", table_min_col_width, table_max_col_width, "UiTableColumn",
      ),
    }
  })
}

///|
fn parse_non_neg_int_key(s : String) -> Int32? {
  guard !s.is_empty() && s.length() <= 6 else { return None }
  let mut acc = 0
  for ch in s {
    guard ch >= '0' && ch <= '9' else { return None }
    acc = acc * 10 + (ch.to_int() - '0'.to_int())
  }
  Some(acc)
}

///|
pub fn UiTableRow::to_json_value(self : UiTableRow) -> Json {
  let obj : Map[String, Json] = {
    "id": Json::string(self.id),
    "cells": Json::array(self.cells.map(c => c.to_json_value())),
  }
  if self.action is Some(a) {
    obj["action"] = a.to_json_value()
  }
  if !self.cell_contents.is_empty() {
    let cc : Map[String, Json] = Map([])
    for col_index, slot in self.cell_contents {
      cc[col_index.to_string()] = slot.to_json_value()
    }
    obj["cell_contents"] = Json::object(cc)
  }
  Json::object(obj)
}

///|
pub fn UiTableRow::from_json_value(json : Json) -> Result[UiTableRow, String] {
  run_codec(() => {
    let obj = r_obj(json, "UiTableRow")
    let id = r_str(obj, "id", "UiTableRow")
    let cells = r_arr_map(obj, "cells", "UiTableRow", UiText::from_json_value)
    let action = o_decoded(
      obj,
      "action",
      "UiTableRow",
      UiAction::from_json_value,
    )
    let cell_contents : Map[Int32, UiSlot] = Map([])
    match obj.get("cell_contents") {
      None | Some(Null) => ()
      Some(Object(map)) => {
        guard map.length() <= 64 else {
          raise CodecErr("UiTableRow.cell_contents: too many cell slots")
        }
        for k, raw in map {
          guard parse_non_neg_int_key(k) is Some(col_idx) else {
            raise CodecErr("UiTableRow.cell_contents: invalid column key " + k)
          }
          cell_contents[col_idx] = lift_ctx(
            UiSlot::from_json_value_interactive(raw),
            "UiTableRow.cell_contents[" + k + "]",
          )
        }
      }
      _ => raise CodecErr("expected object for UiTableRow.cell_contents")
    }
    { id, cells, action, cell_contents, }
  })
}

///|
pub fn UiTableSort::to_json_value(self : UiTableSort) -> Json {
  { "column": Json(self.column), "direction": Json(self.direction.to_wire()) }
}

///|
pub fn UiTableSort::from_json_value(json : Json) -> Result[UiTableSort, String] {
  run_codec(() => {
    let obj = r_obj(json, "UiTableSort")
    let column = r_str(obj, "column", "UiTableSort")
    let direction = r_decoded(obj, "direction", "UiTableSort", raw => {
      wire_enum_from_json(
        raw,
        "UiTableSort.direction",
        UiSortDirection::from_wire,
      )
    })
    { column, direction, }
  })
}

///|
pub fn UiConfirm::to_json_value(self : UiConfirm) -> Json {
  {
    "title": self.title.to_json_value(),
    "body": opt_text_to_json(self.body),
    "confirm_label": self.confirm_label.to_json_value(),
    "cancel_label": opt_text_to_json(self.cancel_label),
    "destructive": Json(self.destructive),
  }
}

///|
pub fn UiConfirm::from_json_value(json : Json) -> Result[UiConfirm, String] {
  run_codec(() => {
    let obj = r_obj(json, "UiConfirm")
    {
      title: r_text(obj, "title", "UiConfirm.title"),
      body: o_text(obj, "body", "UiConfirm"),
      confirm_label: r_text(obj, "confirm_label", "UiConfirm.confirm_label"),
      cancel_label: o_text(obj, "cancel_label", "UiConfirm"),
      destructive: o_bool(obj, "destructive", true, "UiConfirm"),
    }
  })
}

///|
pub fn UiAction::to_json_value(self : UiAction) -> Json {
  {
    "event_json": self.event_json.unwrap_or(Json::null()),
    "open_sheet": opt_to_json(self.open_sheet),
    "dismiss_sheet": Json(self.dismiss_sheet),
    "confirm": self.confirm.map(c => c.to_json_value()).unwrap_or(Json::null()),
  }
}

///|
pub fn UiAction::from_json_value(json : Json) -> Result[UiAction, String] {
  run_codec(() => {
    let obj = r_obj(json, "UiAction")
    let event_json = match obj.get("event_json") {
      None | Some(Null) => None
      Some(ev) => Some(ev)
    }
    {
      event_json,
      open_sheet: o_str(obj, "open_sheet", "UiAction"),
      dismiss_sheet: o_bool(obj, "dismiss_sheet", false, "UiAction"),
      confirm: o_decoded(obj, "confirm", "UiAction", UiConfirm::from_json_value),
    }
  })
}

///|
pub fn UiButton::to_json_value(self : UiButton) -> Json {
  let obj : Map[String, Json] = {
    "id": Json::string(self.id),
    "label": self.label.to_json_value(),
    "icon": opt_icon_to_json(self.icon),
    "role": self.role.to_json_value(),
    "disabled": Json::boolean(self.disabled),
    "action": self.action.to_json_value(),
  }
  if self.content is Some(slot) {
    obj["content"] = slot.to_json_value()
  }
  Json::object(obj)
}

///|
pub fn UiButton::from_json_value(json : Json) -> Result[UiButton, String] {
  run_codec(() => {
    let obj = r_obj(json, "UiButton")
    {
      id: r_str(obj, "id", "UiButton"),
      label: r_text(obj, "label", "UiButton.label"),
      icon: o_icon(obj, "icon", "UiButton"),
      role: r_decoded(obj, "role", "UiButton", UiButtonRole::from_json_value),
      disabled: o_bool(obj, "disabled", false, "UiButton"),
      action: r_decoded(obj, "action", "UiButton", UiAction::from_json_value),
      content: o_decoded(obj, "content", "UiButton", UiSlot::from_json_value),
    }
  })
}

///|
pub fn UiBanner::to_json_value(self : UiBanner) -> Json {
  {
    "id": Json(self.id),
    "text": self.text.to_json_value(),
    "tone": self.tone.to_json_value(),
    "icon": opt_icon_to_json(self.icon),
    "retry_action": self.retry_action
    .map(a => a.to_json_value())
    .unwrap_or(Json::null()),
    "retry_label": opt_text_to_json(self.retry_label),
  }
}

///|
pub fn UiBanner::from_json_value(json : Json) -> Result[UiBanner, String] {
  run_codec(() => {
    let obj = r_obj(json, "UiBanner")
    {
      id: r_str(obj, "id", "UiBanner"),
      text: r_text(obj, "text", "UiBanner.text"),
      tone: r_decoded(obj, "tone", "UiBanner", UiTone::from_json_value),
      icon: o_icon(obj, "icon", "UiBanner"),
      retry_action: o_decoded(
        obj,
        "retry_action",
        "UiBanner",
        UiAction::from_json_value,
      ),
      retry_label: o_text(obj, "retry_label", "UiBanner"),
    }
  })
}

///|
pub fn UiOption::to_json_value(self : UiOption) -> Json {
  {
    "value": Json(self.value),
    "label": self.label.to_json_value(),
    "action": self.action.to_json_value(),
  }
}

///|
pub fn UiOption::from_json_value(json : Json) -> Result[UiOption, String] {
  run_codec(() => {
    let obj = r_obj(json, "UiOption")
    {
      value: r_str(obj, "value", "UiOption"),
      label: r_text(obj, "label", "UiOption.label"),
      action: r_decoded(obj, "action", "UiOption", UiAction::from_json_value),
    }
  })
}
