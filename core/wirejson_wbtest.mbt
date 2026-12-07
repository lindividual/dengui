///|
/// Whitebox byte-equality pin for the streaming automation projection.
/// The reference below is the original Json-tree implementation.

///|
///|
fn[Msg] ref_inferred_role(node : Node[Msg]) -> String {
  match string_prop(node.props, "semantic-role") {
    Some(role) => role
    None =>
      match node.kind {
        Button => "button"
        TextInput => "text-input"
        Text => "text"
        Scroll => "scroll"
        Image => "image"
        _ => "container"
      }
  }
}

///|
fn[Msg] ref_automation_node_json(node : Node[Msg], path : String) -> Json {
  let children : Array[Json] = []
  for i, child in node.children {
    children.push(ref_automation_node_json(child, path + "/" + i.to_string()))
  }
  let state = match string_prop(node.props, "semantic-state") {
    Some(value) => value
    None => ""
  }
  let hint = match string_prop(node.props, "accessibility-hint") {
    Some(value) => value
    None => ""
  }
  {
    "path": path,
    "kind": kind_name(node.kind),
    "role": ref_inferred_role(node),
    "key": node.key,
    "test_id": node_test_id(node),
    "label": automation_label(node),
    "hint": hint,
    "state": state,
    "text": node.text,
    "focused": bool_prop(node.props, "focused"),
    "events": Json::array(node.on.map(pair => Json::string(event_name(pair.0)))),
    "children": Json::array(children),
  }
}

///|
fn ref_automation_tree_json(nodes : Array[Node[Unit]]) -> String {
  let roots : Array[Json] = []
  for i, node in nodes {
    roots.push(ref_automation_node_json(node, "/" + i.to_string()))
  }
  Json::object({
    "version": 1,
    "backend": "semantic",
    "tree": Json::array(roots),
  }).stringify()
}

///|
test "streaming automation_tree_json is byte-identical to the tree encoding" {
  let tree : Array[Node[Unit]] = [
    column([
      text("héllo\nworld 🤣").keyed("t1"),
      button("Clíck \"me\"", ()).keyed("b1"),
      row([text("nested"), text("")]),
    ]),
  ]
  assert_eq(automation_tree_json(tree), ref_automation_tree_json(tree))
  let empty : Array[Node[Unit]] = []
  assert_eq(automation_tree_json(empty), ref_automation_tree_json(empty))
}
