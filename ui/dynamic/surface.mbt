///|
pub(all) struct Catalog {
  id : String
  paths : Array[String]
  actions : Array[String]
  allow_label : (String) -> Bool
}

///|
pub fn Catalog::describe(self : Catalog) -> Json {
  Json::object({
    "version": "1.0",
    "catalogId": Json::string(self.id),
    "limits": Json::object({
      "maxComponents": 64,
      "maxDepth": 9,
      "maxMessageBytes": 32768,
    }),
    "paths": Json::array(self.paths.map(Json::string)),
    "actions": Json::array(self.actions.map(Json::string)),
    "components": Json::array(
      [
        "Row", "Column", "Wrap", "Card", "Text", "Badge", "Metric", "Progress", "Banner",
        "Button", "Toggle", "RowItem", "Divider", "Spacer",
      ].map(Json::string),
    ),
  })
}

///|
priv enum TextOrBound {
  Lit(String)
  Path(String)
}

///|
priv enum BoolOrBound {
  Flag(Bool)
  Path(String)
}

///|
priv enum IntOrBound {
  Num(Int32)
  Path(String)
}

///|
priv enum Kind {
  Column(gap~ : Int32, align~ : String)
  Row(gap~ : Int32, align~ : String)
  Wrap(gap~ : Int32, align~ : String)
  Card(tone~ : String, elevation~ : Int32)
  Label(String, String, String)
  Bound(String, String, String)
  Badge(TextOrBound, String)
  Metric(label~ : TextOrBound, value~ : TextOrBound, tone~ : String)
  Progress(label~ : TextOrBound, completed~ : IntOrBound?, total~ : Int32)
  Banner(text~ : TextOrBound, tone~ : String, retry_action~ : String?)
  Button(
    name~ : String,
    variant~ : String,
    icon~ : @ui.UiIcon?,
    disabled~ : Bool,
  )
  Toggle(label~ : TextOrBound, checked~ : BoolOrBound, action~ : String)
  RowItem(
    title~ : TextOrBound,
    subtitle~ : TextOrBound?,
    value~ : TextOrBound?,
    icon~ : @ui.UiIcon?,
    tone~ : String,
    action~ : String?,
  )
  Divider
  Spacer
}

///|
priv struct Node {
  kind : Kind
  children : Array[String]
  raw : Json
}

///|
pub struct Surface {
  id : String
  catalog_id : String
  priv nodes : Map[String, Node]
}

///|
fn fields(m : Map[String, Json], keys : Array[String]) -> Unit raise {
  for k in m.keys() {
    guard keys.contains(k) else { fail("unsupported field: " + k) }
  }
}

///|
fn string(m : Map[String, Json], name : String) -> String raise {
  guard m.get(name) is Some(String(s)) && s.length() > 0 else {
    fail("expected " + name)
  }
  s
}

///|
fn check_id(id : String) -> Unit raise {
  guard id.length() <= 48 && id.length() > 0 else { fail("bad id length") }
  for c in id {
    guard c is ('a'..<='z' | 'A'..<='Z' | '0'..<='9' | '-' | '_') else {
      fail("bad id")
    }
  }
}

///|
fn option(
  m : Map[String, Json],
  name : String,
  values : Array[String],
) -> String raise {
  if !m.contains(name) {
    return values[0]
  }
  let s = string(m, name)
  guard values.contains(s) else { fail("bad " + name) }
  s
}

///|
fn int_field(
  m : Map[String, Json],
  name : String,
  default : Int32,
  low : Int32,
  high : Int32,
) -> Int32 raise {
  match m.get(name) {
    None => default
    Some(Number(n, ..)) if n.is_finite() && n.to_int().to_double() == n => {
      let v = n.to_int()
      guard v >= low && v <= high else { fail("out of range: " + name) }
      v
    }
    _ => fail("expected integer " + name)
  }
}

///|
fn bool_field(
  m : Map[String, Json],
  name : String,
  default : Bool,
) -> Bool raise {
  match m.get(name) {
    None => default
    Some(True) => true
    Some(False) => false
    _ => fail("expected boolean " + name)
  }
}

///|
fn parse_action_name(raw : Json?, catalog : Catalog) -> String raise {
  guard raw is Some(Object(a)) && a.get("event") is Some(Object(e)) else {
    fail("expected event")
  }
  fields(a, ["event"])
  fields(e, ["name"])
  let name = string(e, "name")
  guard catalog.actions.contains(name) else { fail("unsupported action") }
  name
}

///|
fn parse_builtin_icon(m : Map[String, Json]) -> @ui.UiIcon? raise {
  match m.get("icon") {
    None => None
    Some(String(raw)) =>
      match @ui.UiIcon::from_wire(raw) {
        Some(Svg(_) | Asset(_)) | None => fail("unsupported icon: " + raw)
        Some(icon) => Some(icon)
      }
    _ => fail("expected icon string")
  }
}

///|
fn parse_text_or_bound(
  m : Map[String, Json],
  field_name : String,
  catalog : Catalog,
) -> TextOrBound raise {
  match m.get(field_name) {
    Some(String(s)) if s.length() > 0 &&
      s.length() <= 64 &&
      (catalog.allow_label)(s) => Lit(s)
    Some(Object(binding)) => {
      fields(binding, ["@path"])
      let path = string(binding, "@path")
      guard path.has_prefix("/") && catalog.paths.contains(path) else {
        fail("unavailable binding: " + path)
      }
      Path(path)
    }
    _ => fail("invalid label or binding for " + field_name)
  }
}

///|
fn parse_opt_text_or_bound(
  m : Map[String, Json],
  field_name : String,
  catalog : Catalog,
) -> TextOrBound? raise {
  if !m.contains(field_name) {
    return None
  }
  Some(parse_text_or_bound(m, field_name, catalog))
}

///|
fn parse_bool_or_bound(
  m : Map[String, Json],
  field_name : String,
  catalog : Catalog,
) -> BoolOrBound raise {
  match m.get(field_name) {
    Some(True) => Flag(true)
    Some(False) => Flag(false)
    Some(Object(binding)) => {
      fields(binding, ["@path"])
      let path = string(binding, "@path")
      guard path.has_prefix("/") && catalog.paths.contains(path) else {
        fail("unavailable binding: " + path)
      }
      Path(path)
    }
    _ => fail("expected boolean or binding for " + field_name)
  }
}

///|
fn parse_opt_int_or_bound(
  m : Map[String, Json],
  field_name : String,
  catalog : Catalog,
  low : Int32,
  high : Int32,
) -> IntOrBound? raise {
  match m.get(field_name) {
    None => None
    Some(Number(n, ..)) if n.is_finite() && n.to_int().to_double() == n => {
      let v = n.to_int()
      guard v >= low && v <= high else { fail("out of range: " + field_name) }
      Some(Num(v))
    }
    Some(Object(binding)) => {
      fields(binding, ["@path"])
      let path = string(binding, "@path")
      guard path.has_prefix("/") && catalog.paths.contains(path) else {
        fail("unavailable binding: " + path)
      }
      Some(Path(path))
    }
    _ => fail("expected integer or binding for " + field_name)
  }
}

///|
let allowed_tones : Array[String] = [
  "default", "secondary", "accent", "positive", "warning", "destructive",
]

///|
fn decode(raw : Json, catalog : Catalog) -> (String, Node) raise {
  guard raw is Object(m) else { fail("expected component") }
  let id = string(m, "id")
  check_id(id)
  let children = []
  let component = string(m, "component")
  let kind : Kind = match component {
    "Row" | "Column" | "Wrap" => {
      fields(m, ["id", "component", "children", "gap", "align"])
      guard m.get("children") is Some(Array(ids)) &&
        ids.length() > 0 &&
        ids.length() <= 64 else {
        fail("bad children")
      }
      for entry in ids {
        guard entry is String(child) else { fail("expected child id") }
        check_id(child)
        children.push(child)
      }
      let gap = int_field(m, "gap", 10, 0, 64)
      let default_align = if component == "Column" {
        "stretch"
      } else {
        "center"
      }
      let align = if m.contains("align") {
        option(m, "align", ["start", "center", "end", "stretch"])
      } else {
        default_align
      }
      match component {
        "Row" => Row(gap~, align~)
        "Wrap" => Wrap(gap~, align~)
        _ => Column(gap~, align~)
      }
    }
    "Card" => {
      fields(m, ["id", "component", "child", "tone", "elevation"])
      let child = string(m, "child")
      check_id(child)
      children.push(child)
      let tone = option(m, "tone", [
        "paper", "mist", "brand", "accent", "positive", "warning", "destructive",
      ])
      let elevation = int_field(m, "elevation", 0, 0, 3)
      Card(tone~, elevation~)
    }
    "Text" => {
      fields(m, ["id", "component", "text", "variant", "tone"])
      let variant = option(m, "variant", [
        "body", "caption", "title", "display", "mono",
      ])
      let tone = option(m, "tone", allowed_tones)
      match parse_text_or_bound(m, "text", catalog) {
        Lit(s) => Label(s, variant, tone)
        Path(path) => Bound(path, variant, tone)
      }
    }
    "Badge" => {
      fields(m, ["id", "component", "text", "tone"])
      let text = parse_text_or_bound(m, "text", catalog)
      let tone = option(m, "tone", [
        "accent", "default", "secondary", "positive", "warning", "destructive",
      ])
      Badge(text, tone)
    }
    "Metric" => {
      fields(m, ["id", "component", "label", "value", "tone"])
      let label = parse_text_or_bound(m, "label", catalog)
      let value = parse_text_or_bound(m, "value", catalog)
      let tone = option(m, "tone", allowed_tones)
      Metric(label~, value~, tone~)
    }
    "Progress" => {
      fields(m, ["id", "component", "label", "completed", "total"])
      let label = parse_text_or_bound(m, "label", catalog)
      let completed = parse_opt_int_or_bound(m, "completed", catalog, 0, 10000)
      let total = int_field(m, "total", 100, 1, 10000)
      Progress(label~, completed~, total~)
    }
    "Banner" => {
      fields(m, ["id", "component", "text", "tone", "retryAction"])
      let text = parse_text_or_bound(m, "text", catalog)
      let tone = option(m, "tone", allowed_tones)
      let retry_action = if m.contains("retryAction") {
        Some(parse_action_name(m.get("retryAction"), catalog))
      } else {
        None
      }
      Banner(text~, tone~, retry_action~)
    }
    "Button" => {
      fields(m, ["id", "component", "action", "variant", "icon", "disabled"])
      let name = parse_action_name(m.get("action"), catalog)
      let variant = option(m, "variant", [
        "secondary", "primary", "destructive", "plain",
      ])
      let icon = parse_builtin_icon(m)
      let disabled = bool_field(m, "disabled", false)
      Button(name~, variant~, icon~, disabled~)
    }
    "Toggle" => {
      fields(m, ["id", "component", "label", "checked", "action"])
      let label = parse_text_or_bound(m, "label", catalog)
      let checked = parse_bool_or_bound(m, "checked", catalog)
      let action = parse_action_name(m.get("action"), catalog)
      Toggle(label~, checked~, action~)
    }
    "RowItem" => {
      fields(m, [
        "id", "component", "title", "subtitle", "value", "icon", "tone", "action",
      ])
      let title = parse_text_or_bound(m, "title", catalog)
      let subtitle = parse_opt_text_or_bound(m, "subtitle", catalog)
      let value = parse_opt_text_or_bound(m, "value", catalog)
      let icon = parse_builtin_icon(m)
      let tone = option(m, "tone", allowed_tones)
      let action = if m.contains("action") {
        Some(parse_action_name(m.get("action"), catalog))
      } else {
        None
      }
      RowItem(title~, subtitle~, value~, icon~, tone~, action~)
    }
    "Divider" => {
      fields(m, ["id", "component"])
      Divider
    }
    "Spacer" => {
      fields(m, ["id", "component"])
      Spacer
    }
    _ => fail("unsupported component: " + component)
  }
  (id, { kind, children, raw, })
}

///|
fn tree(nodes : Map[String, Node]) -> Map[String, Node] raise {
  let ordered : Map[String, Node] = Map([])
  fn visit(id : String, depth : Int32) -> Unit raise {
    guard depth <= 9 else { fail("maximum depth exceeded") }
    guard !ordered.contains(id) else {
      fail("cycle or duplicate reference: " + id)
    }
    guard nodes.get(id) is Some(node) else { fail("missing component: " + id) }
    ordered[id] = node
    for child in node.children {
      visit(child, depth + 1)
    }
  }
  visit("root", 1)
  ordered
}

///|
pub fn apply(
  catalog : Catalog,
  base : Surface?,
  message : String,
) -> Surface? raise {
  guard message.length() <= 32768 else { fail("oversize message") }
  let json = @json.parse(message, reject_duplicate_keys=true)
  guard json is Object(envelope) &&
    envelope.length() == 2 &&
    envelope.get("version") == Some(Json::string("1.0")) else {
    fail("expected A2UI 1.0")
  }
  let op = if base is None {
    "createSurface"
  } else if envelope.contains("deleteSurface") {
    "deleteSurface"
  } else {
    "updateComponents"
  }
  guard envelope.get(op) is Some(Object(body)) else { fail("expected " + op) }
  let id = string(body, "surfaceId")
  check_id(id)
  let nodes : Map[String, Node] = Map([])
  match base {
    None => {
      fields(body, ["surfaceId", "catalogId", "components"])
      guard string(body, "catalogId") == catalog.id else {
        fail("wrong catalog")
      }
    }
    Some(previous) => {
      guard previous.id == id && previous.catalog_id == catalog.id else {
        fail("wrong surface")
      }
      if op == "deleteSurface" {
        fields(body, ["surfaceId"])
        return None
      }
      fields(body, ["surfaceId", "components"])
      for key, node in previous.nodes {
        nodes[key] = decode(node.raw, catalog).1
      }
    }
  }
  guard body.get("components") is Some(Array(items)) &&
    items.length() > 0 &&
    items.length() <= 64 else {
    fail("expected 1–64 components")
  }
  let changed : Map[String, Bool] = Map([])
  for item in items {
    let (key, node) = decode(item, catalog)
    guard !changed.contains(key) else { fail("duplicate id: " + key) }
    changed[key] = true
    nodes[key] = node
  }
  let reachable = tree(nodes)
  guard reachable.length() <= 64 else { fail("too many components") }
  for key in changed.keys() {
    guard reachable.contains(key) else { fail("unreachable component: " + key) }
  }
  let surface = Surface::{ id, catalog_id: catalog.id, nodes: reachable, }
  guard surface.snapshot().length() <= 32768 else { fail("oversize surface") }
  Some(surface)
}

///|
pub fn Surface::snapshot(self : Surface) -> String {
  let components = self.nodes.values().to_array().map(n => n.raw)
  let message : Json = {
    "version": "1.0",
    "createSurface": {
      "surfaceId": self.id,
      "catalogId": self.catalog_id,
      "components": Json::array(components),
    },
  }
  message.stringify()
}
