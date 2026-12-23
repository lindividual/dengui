///| JSON serialization and deserialization for `dengui/ui` types.

///|
fn opt_to_json(v : String?) -> Json {
  match v {
    Some(s) => Json::string(s)
    None => Json::null()
  }
}

///|
fn opt_text_to_json(v : UiText?) -> Json {
  match v {
    Some(t) => t.to_json_value()
    None => Json::null()
  }
}

///|
fn opt_icon_to_json(v : UiIcon?) -> Json {
  match v {
    Some(i) => i.to_json_value()
    None => Json::null()
  }
}

///|
fn req_obj(json : Json, label : String) -> Result[Map[String, Json], String] {
  match json {
    Object(m) => Ok(m)
    _ => Err("expected object for " + label)
  }
}

///|
fn req_str(
  obj : Map[String, Json],
  key : String,
  ctx : String,
) -> Result[String, String] {
  match obj.get(key) {
    Some(String(s)) => Ok(s)
    Some(_) => Err("expected string for " + ctx + "." + key)
    None => Err("missing " + ctx + "." + key)
  }
}

///|
fn opt_str(
  obj : Map[String, Json],
  key : String,
  ctx : String,
) -> Result[String?, String] {
  match obj.get(key) {
    None | Some(Null) => Ok(None)
    Some(String(s)) => Ok(Some(s))
    Some(_) => Err("expected string or null for " + ctx + "." + key)
  }
}

///|
fn req_bool(
  obj : Map[String, Json],
  key : String,
  ctx : String,
) -> Result[Bool, String] {
  match obj.get(key) {
    Some(True) => Ok(true)
    Some(False) => Ok(false)
    Some(_) => Err("expected bool for " + ctx + "." + key)
    None => Err("missing " + ctx + "." + key)
  }
}

///|
fn opt_bool(
  obj : Map[String, Json],
  key : String,
  default : Bool,
  ctx : String,
) -> Result[Bool, String] {
  match obj.get(key) {
    None | Some(Null) => Ok(default)
    Some(True) => Ok(true)
    Some(False) => Ok(false)
    Some(_) => Err("expected bool for " + ctx + "." + key)
  }
}

///|
fn opt_text(
  obj : Map[String, Json],
  key : String,
  ctx : String,
) -> Result[UiText?, String] {
  match obj.get(key) {
    None | Some(Null) => Ok(None)
    Some(raw) =>
      match UiText::from_json_value(raw) {
        Ok(v) => Ok(Some(v))
        Err(e) => Err(ctx + "." + key + ": " + e)
      }
  }
}

///|
fn opt_icon(
  obj : Map[String, Json],
  key : String,
  ctx : String,
) -> Result[UiIcon?, String] {
  match obj.get(key) {
    None | Some(Null) => Ok(None)
    Some(raw) =>
      match UiIcon::from_json_value(raw) {
        Ok(v) => Ok(Some(v))
        Err(e) => Err(ctx + "." + key + ": " + e)
      }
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
  let obj = match req_obj(json, "UiTextSpan") {
    Ok(m) => m
    Err(e) => return Err(e)
  }
  let text = match req_str(obj, "text", "UiTextSpan") {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let opt_flag = fn(key : String) -> Result[Bool, String] {
    match obj.get(key) {
      None | Some(Null) => Ok(false)
      Some(True) => Ok(true)
      Some(False) => Ok(false)
      Some(_) => Err("expected bool for UiTextSpan." + key)
    }
  }
  let bold = match opt_flag("bold") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let italic = match opt_flag("italic") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let code = match opt_flag("code") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let strikethrough = match opt_flag("strikethrough") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let underline = match opt_flag("underline") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let tone = match obj.get("tone") {
    None | Some(Null) => None
    Some(String(s)) => UiTone::from_wire(s)
    Some(_) => return Err("expected string for UiTextSpan.tone")
  }
  let link = match opt_str(obj, "link", "UiTextSpan") {
    Ok(Some(url)) => {
      guard is_safe_rich_link(url) else {
        return Err("invalid UiTextSpan.link scheme")
      }
      Some(url)
    }
    Ok(None) => None
    Err(e) => return Err(e)
  }
  Ok({ text, bold, italic, code, strikethrough, underline, tone, link })
}

///|
pub fn UiText::to_json_value(self : UiText) -> Json {
  match self {
    Literal(text) =>
      Json::object({
        "kind": Json::string("literal"),
        "text": Json::string(text),
      })
    Key(key, args) => {
      let args_obj : Map[String, Json] = Map([])
      for k, v in args {
        args_obj[k] = Json::string(v)
      }
      Json::object({
        "kind": Json::string("key"),
        "key": Json::string(key),
        "args": Json::object(args_obj),
      })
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
  let obj = match req_obj(json, "UiText") {
    Ok(m) => m
    Err(e) => return Err(e)
  }
  let kind = match req_str(obj, "kind", "UiText") {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  match kind {
    "literal" =>
      match req_str(obj, "text", "UiText") {
        Ok(text) => Ok(Literal(text))
        Err(e) => Err(e)
      }
    "key" => {
      let key = match req_str(obj, "key", "UiText") {
        Ok(k) => k
        Err(e) => return Err(e)
      }
      let args : Map[String, String] = Map([])
      match obj.get("args") {
        None | Some(Null) => ()
        Some(Object(m)) =>
          for k, v in m {
            match v {
              String(s) => args[k] = s
              _ => return Err("expected string arg for UiText.args." + k)
            }
          }
        Some(_) => return Err("expected object for UiText.args")
      }
      Ok(Key(key, args))
    }
    "rich" => {
      let spans : Array[UiTextSpan] = []
      match obj.get("spans") {
        Some(Array(arr)) =>
          for item in arr {
            match UiTextSpan::from_json_value(item) {
              Ok(sp) => spans.push(sp)
              Err(e) => return Err("UiText.spans: " + e)
            }
          }
        _ => return Err("missing or invalid UiText.spans")
      }
      let line_limit : Int32? = match obj.get("line_limit") {
        None | Some(Null) => None
        Some(Number(n, ..)) if n >= 1.0 &&
          n <= 2147483647.0 &&
          n.to_int().to_double() == n => Some(n.to_int())
        Some(_) => return Err("invalid UiText.line_limit")
      }
      let selectable = match obj.get("selectable") {
        None | Some(Null) => false
        Some(True) => true
        Some(False) => false
        Some(_) => return Err("invalid UiText.selectable")
      }
      Ok(Rich({ spans, line_limit, selectable }))
    }
    _ => Err("unknown UiText.kind: " + kind)
  }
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
  match json {
    String(s) =>
      match UiTone::from_wire(s) {
        Some(v) => Ok(v)
        None => Err("unknown UiTone: " + s)
      }
    _ => Err("expected string for UiTone")
  }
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
pub fn UiIcon::to_wire(self : UiIcon) -> String {
  match self {
    Sparkles => "sparkles"
    Person => "person"
    Globe => "globe"
    Buildings => "buildings"
    Chat => "chat"
    Wrench => "wrench"
    SignOut => "sign_out"
    Search => "search"
    Check => "check"
    Refresh => "refresh"
    Info => "info"
    Warning => "warning"
    Shield => "shield"
    Clock => "clock"
    Home => "home"
    Bookmark => "bookmark"
    Settings => "settings"
    Heart => "heart"
    Plus => "plus"
    Trash => "trash"
    Calendar => "calendar"
    Mail => "mail"
    Svg(d) => "svg:" + d
    Asset(src) => "asset:" + src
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
  match s {
    "sparkles" => Some(Sparkles)
    "person" => Some(Person)
    "globe" => Some(Globe)
    "buildings" => Some(Buildings)
    "chat" => Some(Chat)
    "wrench" => Some(Wrench)
    "sign_out" => Some(SignOut)
    "search" => Some(Search)
    "check" => Some(Check)
    "refresh" => Some(Refresh)
    "info" => Some(Info)
    "warning" => Some(Warning)
    "shield" => Some(Shield)
    "clock" => Some(Clock)
    "home" => Some(Home)
    "bookmark" => Some(Bookmark)
    "settings" => Some(Settings)
    "heart" => Some(Heart)
    "plus" => Some(Plus)
    "trash" => Some(Trash)
    "calendar" => Some(Calendar)
    "mail" => Some(Mail)
    _ => None
  }
}

///|
pub fn UiIcon::to_json_value(self : UiIcon) -> Json {
  Json::string(self.to_wire())
}

///|
pub fn UiIcon::from_json_value(json : Json) -> Result[UiIcon, String] {
  match json {
    String(s) =>
      match UiIcon::from_wire(s) {
        Some(v) => Ok(v)
        None => Err("unknown UiIcon: " + s)
      }
    _ => Err("expected string for UiIcon")
  }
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
  match json {
    String(s) =>
      match UiTitleMode::from_wire(s) {
        Some(v) => Ok(v)
        None => Err("unknown UiTitleMode: " + s)
      }
    _ => Err("expected string for UiTitleMode")
  }
}

///|
pub fn UiAccessory::to_json_value(self : UiAccessory) -> Json {
  match self {
    Empty => Json::object({ "kind": Json::string("none") })
    Chevron => Json::object({ "kind": Json::string("chevron") })
    Checkmark => Json::object({ "kind": Json::string("checkmark") })
    Badge(text) =>
      Json::object({
        "kind": Json::string("badge"),
        "text": text.to_json_value(),
      })
  }
}

///|
pub fn UiAccessory::from_json_value(json : Json) -> Result[UiAccessory, String] {
  let obj = match req_obj(json, "UiAccessory") {
    Ok(m) => m
    Err(e) => return Err(e)
  }
  let kind = match req_str(obj, "kind", "UiAccessory") {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  match kind {
    "none" => Ok(Empty)
    "chevron" => Ok(Chevron)
    "checkmark" => Ok(Checkmark)
    "badge" =>
      match obj.get("text") {
        Some(raw) =>
          match UiText::from_json_value(raw) {
            Ok(t) => Ok(Badge(t))
            Err(e) => Err("UiAccessory.text: " + e)
          }
        None => Err("missing UiAccessory.text")
      }
    _ => Err("unknown UiAccessory.kind: " + kind)
  }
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
  match json {
    String(s) =>
      match UiButtonRole::from_wire(s) {
        Some(v) => Ok(v)
        None => Err("unknown UiButtonRole: " + s)
      }
    _ => Err("expected string for UiButtonRole")
  }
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
  match json {
    String(s) =>
      match UiPickerStyle::from_wire(s) {
        Some(v) => Ok(v)
        None => Err("unknown UiPickerStyle: " + s)
      }
    _ => Err("expected string for UiPickerStyle")
  }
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
  match json {
    String(s) =>
      match UiDateMode::from_wire(s) {
        Some(v) => Ok(v)
        None => Err("unknown UiDateMode: " + s)
      }
    _ => Err("expected string for UiDateMode")
  }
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
/// Choices omit `detail` / `icon` when absent to keep long lists compact.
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
  let obj = match req_obj(json, "UiChoice") {
    Ok(m) => m
    Err(e) => return Err(e)
  }
  let value = match req_str(obj, "value", "UiChoice") {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let label = match obj.get("label") {
    Some(raw) =>
      match UiText::from_json_value(raw) {
        Ok(t) => t
        Err(e) => return Err("UiChoice.label: " + e)
      }
    None => return Err("missing UiChoice.label")
  }
  let detail = match opt_text(obj, "detail", "UiChoice") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let icon = match opt_icon(obj, "icon", "UiChoice") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  Ok({ value, label, detail, icon, })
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
  let obj = match req_obj(json, "UiTableColumn") {
    Ok(m) => m
    Err(e) => return Err(e)
  }
  let id = match req_str(obj, "id", "UiTableColumn") {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let title = match obj.get("title") {
    Some(raw) =>
      match UiText::from_json_value(raw) {
        Ok(t) => t
        Err(e) => return Err("UiTableColumn.title: " + e)
      }
    None => return Err("missing UiTableColumn.title")
  }
  let align : UiColumnAlign = match obj.get("align") {
    None | Some(Null) => Start
    Some(String(s)) =>
      match UiColumnAlign::from_wire(s) {
        Some(a) => a
        None => return Err("unknown UiTableColumn.align: " + s)
      }
    Some(_) => return Err("expected string for UiTableColumn.align")
  }
  let sortable = match opt_bool(obj, "sortable", false, "UiTableColumn") {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  let width : Int32? = match obj.get("width") {
    None | Some(Null) => None
    Some(Number(n, ..)) if n >= table_min_col_width.to_double() &&
      n <= table_max_col_width.to_double() &&
      n.to_int().to_double() == n => Some(n.to_int())
    Some(_) => return Err("invalid UiTableColumn.width")
  }
  Ok({ id, title, align, sortable, width, })
}

///|
fn parse_non_neg_int_key(s : String) -> Int? {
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
  let obj = match req_obj(json, "UiTableRow") {
    Ok(m) => m
    Err(e) => return Err(e)
  }
  let id = match req_str(obj, "id", "UiTableRow") {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let cells : Array[UiText] = []
  match obj.get("cells") {
    Some(Array(arr)) =>
      for idx, raw in arr {
        match UiText::from_json_value(raw) {
          Ok(t) => cells.push(t)
          Err(e) =>
            return Err("UiTableRow.cells[" + idx.to_string() + "]: " + e)
        }
      }
    _ => return Err("expected array for UiTableRow.cells")
  }
  let action = match obj.get("action") {
    None | Some(Null) => None
    Some(raw) =>
      match UiAction::from_json_value(raw) {
        Ok(a) => Some(a)
        Err(e) => return Err("UiTableRow.action: " + e)
      }
  }
  let cell_contents : Map[Int, UiSlot] = Map([])
  match obj.get("cell_contents") {
    None | Some(Null) => ()
    Some(Object(map)) => {
      guard map.length() <= 64 else {
        return Err("UiTableRow.cell_contents: too many cell slots")
      }
      for k, raw in map {
        guard parse_non_neg_int_key(k) is Some(col_idx) else {
          return Err("UiTableRow.cell_contents: invalid column key " + k)
        }
        match UiSlot::from_json_value_interactive(raw) {
          Ok(slot) => cell_contents[col_idx] = slot
          Err(e) => return Err("UiTableRow.cell_contents[" + k + "]: " + e)
        }
      }
    }
    _ => return Err("expected object for UiTableRow.cell_contents")
  }
  Ok({ id, cells, action, cell_contents })
}

///|
pub fn UiTableSort::to_json_value(self : UiTableSort) -> Json {
  Json::object({
    "column": Json::string(self.column),
    "direction": Json::string(self.direction.to_wire()),
  })
}

///|
pub fn UiTableSort::from_json_value(json : Json) -> Result[UiTableSort, String] {
  let obj = match req_obj(json, "UiTableSort") {
    Ok(m) => m
    Err(e) => return Err(e)
  }
  let column = match req_str(obj, "column", "UiTableSort") {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let direction = match obj.get("direction") {
    Some(String(s)) =>
      match UiSortDirection::from_wire(s) {
        Some(d) => d
        None => return Err("unknown UiTableSort.direction: " + s)
      }
    _ => return Err("missing or invalid UiTableSort.direction")
  }
  Ok({ column, direction, })
}

///|
pub fn UiConfirm::to_json_value(self : UiConfirm) -> Json {
  Json::object({
    "title": self.title.to_json_value(),
    "body": opt_text_to_json(self.body),
    "confirm_label": self.confirm_label.to_json_value(),
    "cancel_label": opt_text_to_json(self.cancel_label),
    "destructive": Json::boolean(self.destructive),
  })
}

///|
pub fn UiConfirm::from_json_value(json : Json) -> Result[UiConfirm, String] {
  let obj = match req_obj(json, "UiConfirm") {
    Ok(m) => m
    Err(e) => return Err(e)
  }
  let title = match obj.get("title") {
    Some(raw) =>
      match UiText::from_json_value(raw) {
        Ok(t) => t
        Err(e) => return Err("UiConfirm.title: " + e)
      }
    None => return Err("missing UiConfirm.title")
  }
  let body = match opt_text(obj, "body", "UiConfirm") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let confirm_label = match obj.get("confirm_label") {
    Some(raw) =>
      match UiText::from_json_value(raw) {
        Ok(t) => t
        Err(e) => return Err("UiConfirm.confirm_label: " + e)
      }
    None => return Err("missing UiConfirm.confirm_label")
  }
  let cancel_label = match opt_text(obj, "cancel_label", "UiConfirm") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let destructive = match opt_bool(obj, "destructive", true, "UiConfirm") {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  Ok({ title, body, confirm_label, cancel_label, destructive, })
}

///|
pub fn UiAction::to_json_value(self : UiAction) -> Json {
  Json::object({
    "event_json": match self.event_json {
      Some(ev) => ev
      None => Json::null()
    },
    "open_sheet": opt_to_json(self.open_sheet),
    "dismiss_sheet": Json::boolean(self.dismiss_sheet),
    "confirm": match self.confirm {
      Some(c) => c.to_json_value()
      None => Json::null()
    },
  })
}

///|
pub fn UiAction::from_json_value(json : Json) -> Result[UiAction, String] {
  let obj = match req_obj(json, "UiAction") {
    Ok(m) => m
    Err(e) => return Err(e)
  }
  let event_json = match obj.get("event_json") {
    None | Some(Null) => None
    Some(ev) => Some(ev)
  }
  let open_sheet = match opt_str(obj, "open_sheet", "UiAction") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let dismiss_sheet = match opt_bool(obj, "dismiss_sheet", false, "UiAction") {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  let confirm = match obj.get("confirm") {
    None | Some(Null) => None
    Some(raw) =>
      match UiConfirm::from_json_value(raw) {
        Ok(c) => Some(c)
        Err(e) => return Err("UiAction.confirm: " + e)
      }
  }
  Ok({ event_json, open_sheet, dismiss_sheet, confirm, })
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
  let obj = match req_obj(json, "UiButton") {
    Ok(m) => m
    Err(e) => return Err(e)
  }
  let id = match req_str(obj, "id", "UiButton") {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let label = match obj.get("label") {
    Some(raw) =>
      match UiText::from_json_value(raw) {
        Ok(t) => t
        Err(e) => return Err("UiButton.label: " + e)
      }
    None => return Err("missing UiButton.label")
  }
  let icon = match opt_icon(obj, "icon", "UiButton") {
    Ok(i) => i
    Err(e) => return Err(e)
  }
  let role = match obj.get("role") {
    Some(raw) =>
      match UiButtonRole::from_json_value(raw) {
        Ok(r) => r
        Err(e) => return Err("UiButton.role: " + e)
      }
    None => return Err("missing UiButton.role")
  }
  let disabled = match opt_bool(obj, "disabled", false, "UiButton") {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  let action = match obj.get("action") {
    Some(raw) =>
      match UiAction::from_json_value(raw) {
        Ok(a) => a
        Err(e) => return Err("UiButton.action: " + e)
      }
    None => return Err("missing UiButton.action")
  }
  let content = match obj.get("content") {
    None | Some(Null) => None
    Some(raw) =>
      match UiSlot::from_json_value(raw) {
        Ok(slot) => Some(slot)
        Err(e) => return Err("UiButton.content: " + e)
      }
  }
  Ok({ id, label, icon, role, disabled, action, content })
}

///|
pub fn UiBanner::to_json_value(self : UiBanner) -> Json {
  Json::object({
    "id": Json::string(self.id),
    "text": self.text.to_json_value(),
    "tone": self.tone.to_json_value(),
    "icon": opt_icon_to_json(self.icon),
    "retry_action": match self.retry_action {
      Some(a) => a.to_json_value()
      None => Json::null()
    },
    "retry_label": opt_text_to_json(self.retry_label),
  })
}

///|
pub fn UiBanner::from_json_value(json : Json) -> Result[UiBanner, String] {
  let obj = match req_obj(json, "UiBanner") {
    Ok(m) => m
    Err(e) => return Err(e)
  }
  let id = match req_str(obj, "id", "UiBanner") {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let text = match obj.get("text") {
    Some(raw) =>
      match UiText::from_json_value(raw) {
        Ok(t) => t
        Err(e) => return Err("UiBanner.text: " + e)
      }
    None => return Err("missing UiBanner.text")
  }
  let tone = match obj.get("tone") {
    Some(raw) =>
      match UiTone::from_json_value(raw) {
        Ok(t) => t
        Err(e) => return Err("UiBanner.tone: " + e)
      }
    None => return Err("missing UiBanner.tone")
  }
  let icon = match opt_icon(obj, "icon", "UiBanner") {
    Ok(i) => i
    Err(e) => return Err(e)
  }
  let retry_action = match obj.get("retry_action") {
    None | Some(Null) => None
    Some(raw) =>
      match UiAction::from_json_value(raw) {
        Ok(a) => Some(a)
        Err(e) => return Err("UiBanner.retry_action: " + e)
      }
  }
  let retry_label = match opt_text(obj, "retry_label", "UiBanner") {
    Ok(t) => t
    Err(e) => return Err(e)
  }
  Ok({ id, text, tone, icon, retry_action, retry_label, })
}

///|
pub fn UiOption::to_json_value(self : UiOption) -> Json {
  Json::object({
    "value": Json::string(self.value),
    "label": self.label.to_json_value(),
    "action": self.action.to_json_value(),
  })
}

///|
pub fn UiOption::from_json_value(json : Json) -> Result[UiOption, String] {
  let obj = match req_obj(json, "UiOption") {
    Ok(m) => m
    Err(e) => return Err(e)
  }
  let value = match req_str(obj, "value", "UiOption") {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let label = match obj.get("label") {
    Some(raw) =>
      match UiText::from_json_value(raw) {
        Ok(t) => t
        Err(e) => return Err("UiOption.label: " + e)
      }
    None => return Err("missing UiOption.label")
  }
  let action = match obj.get("action") {
    Some(raw) =>
      match UiAction::from_json_value(raw) {
        Ok(a) => a
        Err(e) => return Err("UiOption.action: " + e)
      }
    None => return Err("missing UiOption.action")
  }
  Ok({ value, label, action, })
}
