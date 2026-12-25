///|
/// Standard host-to-app action event for an interactive primitive.
///
/// An app's event decoder may map `{type: "dengui.action", action, node}` to
/// its own event. Node ids and action strings are local to the rendered tree.
pub fn action_event_json(action : String, node_id : Int32) -> @json.Json {
  @json.Json::object({
    "type": @json.Json::string("dengui.action"),
    "node": @json.Json::number(node_id.to_double()),
    "action": @json.Json::string(action),
  })
}

///|
/// Standard host-to-app input event. The value is the field's current string
/// at the moment the host emitted the event.
pub fn input_event_json(
  action : String,
  node_id : Int32,
  value : String,
) -> @json.Json {
  @json.Json::object({
    "type": @json.Json::string("dengui.input"),
    "node": @json.Json::number(node_id.to_double()),
    "action": @json.Json::string(action),
    "value": @json.Json::string(value),
  })
}
