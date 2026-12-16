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
  Json::object({
    "id": Json::string(self.id),
    "label": self.label.to_json_value(),
    "icon": opt_icon_to_json(self.icon),
    "role": self.role.to_json_value(),
    "disabled": Json::boolean(self.disabled),
    "action": self.action.to_json_value(),
  })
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
  Ok({ id, label, icon, role, disabled, action, })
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
pub fn UiStatus::to_json_value(self : UiStatus) -> Json {
  Json::object({
    "label": self.label.to_json_value(),
    "tone": self.tone.to_json_value(),
  })
}

///|
pub fn UiStatus::from_json_value(json : Json) -> Result[UiStatus, String] {
  let obj = match req_obj(json, "UiStatus") {
    Ok(m) => m
    Err(e) => return Err(e)
  }
  let label = match obj.get("label") {
    Some(raw) =>
      match UiText::from_json_value(raw) {
        Ok(t) => t
        Err(e) => return Err("UiStatus.label: " + e)
      }
    None => return Err("missing UiStatus.label")
  }
  let tone = match obj.get("tone") {
    Some(raw) =>
      match UiTone::from_json_value(raw) {
        Ok(t) => t
        Err(e) => return Err("UiStatus.tone: " + e)
      }
    None => return Err("missing UiStatus.tone")
  }
  Ok({ label, tone, })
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

///|
pub fn UiHeroItem::to_json_value(self : UiHeroItem) -> Json {
  Json::object({
    "id": Json::string(self.id),
    "title": self.title.to_json_value(),
    "subtitle": opt_text_to_json(self.subtitle),
    "mono_detail": opt_to_json(self.mono_detail),
    "avatar_seed": opt_to_json(self.avatar_seed),
    "icon": opt_icon_to_json(self.icon),
    "primary_action": match self.primary_action {
      Some(b) => b.to_json_value()
      None => Json::null()
    },
    "secondary_action": match self.secondary_action {
      Some(b) => b.to_json_value()
      None => Json::null()
    },
  })
}

///|
pub fn UiHeroItem::from_json_value(json : Json) -> Result[UiHeroItem, String] {
  let obj = match req_obj(json, "UiHeroItem") {
    Ok(m) => m
    Err(e) => return Err(e)
  }
  let id = match req_str(obj, "id", "UiHeroItem") {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let title = match obj.get("title") {
    Some(raw) =>
      match UiText::from_json_value(raw) {
        Ok(t) => t
        Err(e) => return Err("UiHeroItem.title: " + e)
      }
    None => return Err("missing UiHeroItem.title")
  }
  let subtitle = match opt_text(obj, "subtitle", "UiHeroItem") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let mono_detail = match opt_str(obj, "mono_detail", "UiHeroItem") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let avatar_seed = match opt_str(obj, "avatar_seed", "UiHeroItem") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let icon = match opt_icon(obj, "icon", "UiHeroItem") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let primary_action = match obj.get("primary_action") {
    None | Some(Null) => None
    Some(raw) =>
      match UiButton::from_json_value(raw) {
        Ok(b) => Some(b)
        Err(e) => return Err("UiHeroItem.primary_action: " + e)
      }
  }
  let secondary_action = match obj.get("secondary_action") {
    None | Some(Null) => None
    Some(raw) =>
      match UiButton::from_json_value(raw) {
        Ok(b) => Some(b)
        Err(e) => return Err("UiHeroItem.secondary_action: " + e)
      }
  }
  Ok({
    id,
    title,
    subtitle,
    mono_detail,
    avatar_seed,
    icon,
    primary_action,
    secondary_action,
  })
}

///|
pub fn UiMetric::to_json_value(self : UiMetric) -> Json {
  Json::object({
    "label": self.label.to_json_value(),
    "value": self.value.to_json_value(),
  })
}

///|
pub fn UiMetric::from_json_value(json : Json) -> Result[UiMetric, String] {
  let obj = match req_obj(json, "UiMetric") {
    Ok(m) => m
    Err(e) => return Err(e)
  }
  let label = match obj.get("label") {
    Some(raw) =>
      match UiText::from_json_value(raw) {
        Ok(t) => t
        Err(e) => return Err("UiMetric.label: " + e)
      }
    None => return Err("missing UiMetric.label")
  }
  let value = match obj.get("value") {
    Some(raw) =>
      match UiText::from_json_value(raw) {
        Ok(t) => t
        Err(e) => return Err("UiMetric.value: " + e)
      }
    None => return Err("missing UiMetric.value")
  }
  Ok({ label, value, })
}
