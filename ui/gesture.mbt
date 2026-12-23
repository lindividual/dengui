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
/// Host-local visual property driven at 120 Hz by a continuous gesture binding.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) enum UiGestureProperty {
  OffsetX
  OffsetY
  Scale
  Rotation
  Opacity
}

///|
/// Declarative mapping from a continuous gesture delta to a host-local property.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct UiGestureBinding {
  property : UiGestureProperty
  source : UiGesture
  factor : Double
  min : Double
  max : Double
  rubber_band : Double
}

///|
/// Spring snap settle threshold for direct manipulation. When set with `live=false`,
/// continuous drags stay local to the host and only dispatch committed transitions.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct UiSpringSnap {
  threshold : Double
  velocity_threshold : Double
  stiffness : Double
  damping : Double
  commit_target : Double
}

///|
pub fn ui_gesture_binding(
  property : UiGestureProperty,
  source~ : UiGesture = Drag,
  factor~ : Double = 1.0,
  min~ : Double = -10000.0,
  max~ : Double = 10000.0,
  rubber_band~ : Double = 0.0,
) -> UiGestureBinding {
  { property, source, factor, min, max, rubber_band }
}

///|
pub fn ui_spring_snap(
  threshold~ : Double = 96.0,
  velocity_threshold~ : Double = 0.0,
  stiffness~ : Double = 320.0,
  damping~ : Double = 28.0,
  commit_target~ : Double = 0.0,
) -> UiSpringSnap {
  { threshold, velocity_threshold, stiffness, damping, commit_target }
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
  bindings : Array[UiGestureBinding]?
  snap : UiSpringSnap?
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
  if self.bindings is Some(bs) {
    guard bs.length() >= 1 && bs.length() <= 8 else { return false }
    for i, b in bs {
      guard b.source is (Drag | Pinch | Rotate) &&
        self.kinds.contains(b.source) &&
        b.factor.is_finite() &&
        b.min.is_finite() &&
        b.max.is_finite() &&
        b.rubber_band.is_finite() &&
        b.min <= b.max &&
        b.rubber_band >= 0.0 &&
        b.rubber_band <= 1.0 &&
        (b.property != Scale || b.min > 0.0) &&
        (b.property != Opacity || (b.min >= 0.0 && b.max <= 1.0)) else {
        return false
      }
      for j in 0..<i {
        if bs[j].property == b.property {
          return false
        }
      }
    }
  }
  if self.snap is Some(s) {
    guard s.threshold.is_finite() &&
      s.velocity_threshold.is_finite() &&
      s.stiffness.is_finite() &&
      s.damping.is_finite() &&
      s.commit_target.is_finite() &&
      s.threshold > 0.0 &&
      s.velocity_threshold >= 0.0 &&
      s.stiffness > 0.0 &&
      s.damping > 0.0 else {
      return false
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
  bindings? : Array[UiGestureBinding],
  snap? : UiSpringSnap,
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
      gesture: Some({
        id,
        kinds: kinds.copy(),
        axis,
        live,
        preview,
        bindings: bindings.map(bs => bs.copy()),
        snap,
      }),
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
