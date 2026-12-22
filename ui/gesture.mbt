///|
/// Recognizers sharing one hit area. Pinch and Rotate can run simultaneously.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) enum UiGesture {
  Tap
  DoubleTap
  LongPress
  Drag
  Swipe
  Pinch
  Rotate
}

///|
#derive(Eq, Debug, ToJson, FromJson)
pub(all) enum UiGesturePhase {
  Started
  Changed
  Ended
  Cancelled
}

///|
/// Translation in logical units, cumulative scale and clockwise radians.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct UiGestureEvent {
  id : String
  kind : UiGesture
  phase : UiGesturePhase
  dx : Double
  dy : Double
  scale : Double
  rotation : Double
}

///|
#derive(Eq, Debug, ToJson, FromJson)
priv struct GestureSpec {
  id : String
  kinds : Array[UiGesture]
  axis : String
  live : Bool
  preview : Bool
}

///|
fn GestureSpec::valid(self : GestureSpec) -> Bool {
  guard valid_slot_ident(self.id) &&
    self.axis is ("both" | "horizontal" | "vertical") &&
    self.kinds.length() >= 1 &&
    self.kinds.length() <= 7 else {
    return false
  }
  for i, kind in self.kinds {
    for j in 0..<i {
      if self.kinds[j] == kind {
        return false
      }
    }
  }
  true
}

///|
/// Attach a gesture surface to text, images, buttons or a group of them.
/// Axis limits drag/swipe recognition. Set live for continuous updates.
/// Set preview for a temporary host-local transform until release or cancellation.
///
/// ```mbt check
/// test {
///   let card = @ui.text("name", Literal("River")).gestures(
///     "card",
///     [Tap, Drag],
///     axis=Horizontal,
///   )
///   ignore(@ui.compose("story", card))
/// }
/// ```
pub fn UiNode::gestures(
  self : UiNode,
  id : String,
  kinds : Array[UiGesture],
  axis? : UiScrollAxis,
  live~ : Bool = false,
  preview~ : Bool = false,
) -> UiNode {
  let axis = match axis {
    Some(Horizontal) => "horizontal"
    Some(Vertical) => "vertical"
    None => "both"
  }
  {
    ..self,
    spec: {
      ..self.spec,
      gesture: Some({ id, kinds: kinds.copy(), axis, live, preview, }),
    },
  }
}

///|
/// Decode a host gesture before falling back to decode_event for ordinary actions.
pub fn decode_gesture(input : Json) -> Result[UiGestureEvent, String] {
  guard input is { "gesture": value, .. } else {
    return Err("expected gesture envelope")
  }
  let e : UiGestureEvent = @json.from_json(value) catch {
    err => return Err("invalid gesture: \{err}")
  }
  guard valid_slot_ident(e.id) &&
    e.dx.is_finite() &&
    e.dy.is_finite() &&
    e.rotation.is_finite() &&
    e.scale.is_finite() &&
    e.scale > 0 &&
    (e.phase == Ended || e.kind is (Drag | Pinch | Rotate)) else {
    return Err("invalid gesture values")
  }
  Ok(e)
}
