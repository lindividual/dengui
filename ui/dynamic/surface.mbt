///|
/// A deliberately small, host-defined A2UI 1.0 catalog. Only named actions
/// and complete, absolute text bindings can cross the agent boundary.
pub(all) struct Catalog {
  id : String
  paths : Array[String]
  actions : Array[String]
  allow_label : (String) -> Bool
}

///|
priv enum Kind {
  Column
  Row
  Card(String)
  Label(String, String)
  Bound(String, String)
  Button(String, Bool)
}

///|
priv struct Node {
  kind : Kind
  children : Array[String]
  raw : Json
}

///|
/// A validated tree. Updates construct a separate candidate before returning.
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
fn decode(raw : Json, catalog : Catalog) -> (String, Node) raise {
  guard raw is Object(m) else { fail("expected component") }
  let id = string(m, "id")
  check_id(id)
  let children = []
  let component = string(m, "component")
  let kind : Kind = match component {
    "Row" | "Column" => {
      fields(m, ["id", "component", "children"])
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
      if component == "Row" {
        Row
      } else {
        Column
      }
    }
    "Card" => {
      fields(m, ["id", "component", "child", "tone"])
      let child = string(m, "child")
      check_id(child)
      children.push(child)
      Card(option(m, "tone", ["paper", "mist", "brand"]))
    }
    "Text" => {
      fields(m, ["id", "component", "text", "variant"])
      let variant = option(m, "variant", ["body", "caption", "title", "display"])
      match m.get("text") {
        Some(String(s)) if s.length() > 0 &&
          s.length() <= 64 &&
          (catalog.allow_label)(s) => Label(s, variant)
        Some(Object(binding)) => {
          fields(binding, ["@path"])
          let path = string(binding, "@path")
          guard path.has_prefix("/") && catalog.paths.contains(path) else {
            fail("unavailable binding: " + path)
          }
          Bound(path, variant)
        }
        _ => fail("invalid label or binding")
      }
    }
    "Button" => {
      fields(m, ["id", "component", "action", "variant"])
      guard m.get("action") is Some(Object(a)) &&
        a.get("event") is Some(Object(e)) else {
        fail("expected event")
      }
      fields(a, ["event"])
      fields(e, ["name"])
      let name = string(e, "name")
      guard catalog.actions.contains(name) else { fail("unsupported action") }
      Button(name, option(m, "variant", ["secondary", "primary"]) == "primary")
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
/// Accept an inline createSurface, a component upsert, or a deleteSurface.
/// Provide the existing surface for edits. Omitted subtrees are pruned.
/// The input string is decoded privately, so callers cannot mutate a saved tree.
///
/// ```mbt check
/// test {
///   let catalog : @dynamic.Catalog = {
///     id: "urn:demo",
///     paths: [],
///     actions: [],
///     allow_label: _ => true,
///   }
///   let msg =
///     #|{"version":"1.0","createSurface":{"surfaceId":"home","catalogId":"urn:demo","components":[{"id":"root","component":"Text","text":"Hi"}]}}
///   let home = @dynamic.apply(catalog, None, msg).unwrap()
///   assert_eq(home.id, "home")
/// }
/// ```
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
/// Persist this complete createSurface, never a rendered balance or callback.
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
