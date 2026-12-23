///|
/// Unified host-side reactive variable sources evaluated at 120 Hz on the host
/// UI thread without synchronous per-frame FFI round-trips.
#derive(Eq, Debug)
pub(all) enum UiHostVarSource {
  Gesture(id~ : String, channel~ : String)
  Scroll(id~ : String, channel~ : String)
  Geometry(id~ : String, channel~ : String)
  Interaction(id~ : String, channel~ : String)
  Clock(id~ : String, channel~ : String)
}

///|
/// Bounded, statically validated host expression (zero scripting runtime).
#derive(Eq, Debug)
pub(all) enum UiHostExpr {
  Clamp(scale~ : Double, offset~ : Double, min~ : Double, max~ : Double)
  Interpolate(stops~ : Array[(Double, Double)])
  Spring(scale~ : Double, offset~ : Double, stiffness~ : Double, damping~ : Double)
}

///|
/// Host-local visual property or shader uniform driven by a `UiHostBinding`.
#derive(Eq, Debug)
pub(all) enum UiHostVarTarget {
  OffsetX
  OffsetY
  Scale
  Rotation
  Opacity
  CornerRadius
  BlurRadius
  ShaderUniform(String)
}

///|
/// Declarative binding from a host reactive variable source to a target
/// visual property or shader uniform.
#derive(Eq, Debug)
pub(all) struct UiHostBinding {
  source : UiHostVarSource
  expr : UiHostExpr
  target : UiHostVarTarget
}

///|
/// Typed static uniform value passed into `UiModifier::Effect`.
#derive(Eq, Debug)
pub(all) enum UiShaderUniform {
  Float(name~ : String, value~ : Double)
  Vec2(name~ : String, x~ : Double, y~ : Double)
  Color(name~ : String, paint~ : UiPaint)
}

///|
pub fn ui_host_binding(
  source : UiHostVarSource,
  expr : UiHostExpr,
  target : UiHostVarTarget,
) -> UiHostBinding {
  { source, expr, target }
}

///|
pub fn ui_host_clamp(
  scale~ : Double = 1.0,
  offset~ : Double = 0.0,
  min~ : Double = -10000.0,
  max~ : Double = 10000.0,
) -> UiHostExpr {
  Clamp(scale~, offset~, min~, max~)
}

///|
pub fn ui_host_interpolate(stops : Array[(Double, Double)]) -> UiHostExpr {
  Interpolate(stops=stops.copy())
}

///|
pub fn ui_host_spring(
  scale~ : Double = 1.0,
  offset~ : Double = 0.0,
  stiffness~ : Double = 300.0,
  damping~ : Double = 24.0,
) -> UiHostExpr {
  Spring(scale~, offset~, stiffness~, damping~)
}

///|
pub fn ui_uniform_float(name : String, value : Double) -> UiShaderUniform {
  Float(name~, value~)
}

///|
pub fn ui_uniform_vec2(name : String, x : Double, y : Double) -> UiShaderUniform {
  Vec2(name~, x~, y~)
}

///|
pub fn ui_uniform_color(name : String, paint : UiPaint) -> UiShaderUniform {
  Color(name~, paint~)
}

///|
#derive(Eq, Debug, FromJson, ToJson)
priv struct HostVarSourceSpec {
  kind : String
  id : String
  channel : String
}

///|
#derive(Eq, Debug, FromJson, ToJson)
priv struct HostExprSpec {
  kind : String
  scale : Double?
  offset : Double?
  min : Double?
  max : Double?
  stops : Array[Array[Double]]?
  stiffness : Double?
  damping : Double?
}

///|
#derive(Eq, Debug, FromJson, ToJson)
priv struct HostBindingSpec {
  source : HostVarSourceSpec
  expr : HostExprSpec
  target : String
}

///|
#derive(Eq, Debug, FromJson, ToJson)
priv struct ShaderUniformSpec {
  name : String
  kind : String
  value : Double?
  x : Double?
  y : Double?
  paint : UiPaint?
}

///|
fn HostVarSourceSpec::from_ui(s : UiHostVarSource) -> HostVarSourceSpec {
  match s {
    Gesture(id~, channel~) => { kind: "gesture", id, channel }
    Scroll(id~, channel~) => { kind: "scroll", id, channel }
    Geometry(id~, channel~) => { kind: "geometry", id, channel }
    Interaction(id~, channel~) => { kind: "interaction", id, channel }
    Clock(id~, channel~) => { kind: "clock", id, channel }
  }
}

///|
fn HostVarSourceSpec::valid(self : HostVarSourceSpec) -> Bool {
  if !valid_slot_ident(self.id) {
    return false
  }
  match self.kind {
    "gesture" =>
      self.channel is ("dx" | "dy" | "scale" | "rotation" | "velocity_x" | "velocity_y")
    "scroll" => self.channel is ("offset_x" | "offset_y" | "progress")
    "geometry" => self.channel is ("width" | "height" | "min_x" | "min_y")
    "interaction" => self.channel is ("hovered" | "pressed" | "focused")
    "clock" => self.channel == "elapsed_sec"
    _ => false
  }
}

///|
fn HostVarSourceSpec::key(self : HostVarSourceSpec) -> String {
  self.kind + ":" + self.id + ":" + self.channel
}

///|
fn HostExprSpec::from_ui(e : UiHostExpr) -> HostExprSpec {
  match e {
    Clamp(scale~, offset~, min~, max~) =>
      {
        kind: "clamp",
        scale: Some(scale),
        offset: Some(offset),
        min: Some(min),
        max: Some(max),
        stops: None,
        stiffness: None,
        damping: None,
      }
    Interpolate(stops~) =>
      {
        kind: "interpolate",
        scale: None,
        offset: None,
        min: None,
        max: None,
        stops: Some(stops.map(p => [p.0, p.1])),
        stiffness: None,
        damping: None,
      }
    Spring(scale~, offset~, stiffness~, damping~) =>
      {
        kind: "spring",
        scale: Some(scale),
        offset: Some(offset),
        min: None,
        max: None,
        stops: None,
        stiffness: Some(stiffness.clamp(min=10.0, max=2000.0)),
        damping: Some(damping.clamp(min=1.0, max=100.0)),
      }
  }
}

///|
fn HostExprSpec::valid(self : HostExprSpec) -> Bool {
  match self.kind {
    "clamp" =>
      match (self.scale, self.offset, self.min, self.max) {
        (Some(sc), Some(off), Some(lo), Some(hi)) =>
          sc.is_finite() &&
          off.is_finite() &&
          lo.is_finite() &&
          hi.is_finite() &&
          lo <= hi
        _ => false
      }
    "interpolate" =>
      match self.stops {
        Some(arr) =>
          if arr.length() < 2 || arr.length() > 16 {
            false
          } else {
            let mut ok = true
            let mut prev_x : Double? = None
            for pt in arr {
              if pt.length() != 2 || !pt[0].is_finite() || !pt[1].is_finite() {
                ok = false
                break
              }
              if prev_x is Some(px) && pt[0] <= px {
                ok = false
                break
              }
              prev_x = Some(pt[0])
            }
            ok
          }
        None => false
      }
    "spring" =>
      match (self.scale, self.offset, self.stiffness, self.damping) {
        (Some(sc), Some(off), Some(k), Some(d)) =>
          sc.is_finite() &&
          off.is_finite() &&
          k.is_finite() &&
          d.is_finite() &&
          k >= 10.0 &&
          k <= 2000.0 &&
          d >= 1.0 &&
          d <= 100.0
        _ => false
      }
    _ => false
  }
}

///|
fn HostExprSpec::eval(self : HostExprSpec, input : Double) -> Double {
  match self.kind {
    "clamp" => {
      let sc = self.scale.unwrap_or(1.0)
      let off = self.offset.unwrap_or(0.0)
      let lo = self.min.unwrap_or(-10000.0)
      let hi = self.max.unwrap_or(10000.0)
      (input * sc + off).clamp(min=lo, max=hi)
    }
    "interpolate" =>
      match self.stops {
        Some(stops) if stops.length() >= 2 => {
          if input <= stops[0][0] {
            return stops[0][1]
          }
          let last = stops.length() - 1
          if input >= stops[last][0] {
            return stops[last][1]
          }
          for i in 0..<last {
            let x0 = stops[i][0]
            let y0 = stops[i][1]
            let x1 = stops[i + 1][0]
            let y1 = stops[i + 1][1]
            if input >= x0 && input <= x1 {
              let t = (input - x0) / (x1 - x0)
              return y0 + (y1 - y0) * t
            }
          }
          stops[last][1]
        }
        _ => input
      }
    "spring" => {
      let sc = self.scale.unwrap_or(1.0)
      let off = self.offset.unwrap_or(0.0)
      input * sc + off
    }
    _ => input
  }
}

///|
/// Evaluate a `UiHostExpr` against a scalar input value.
pub fn UiHostExpr::eval(self : UiHostExpr, input : Double) -> Double {
  HostExprSpec::from_ui(self).eval(input)
}

///|
fn host_target_wire(t : UiHostVarTarget) -> String {
  match t {
    OffsetX => "offset_x"
    OffsetY => "offset_y"
    Scale => "scale"
    Rotation => "rotation"
    Opacity => "opacity"
    CornerRadius => "corner_radius"
    BlurRadius => "blur_radius"
    ShaderUniform(name) => "uniform:" + name
  }
}

///|
fn valid_host_target(wire : String) -> Bool {
  match wire {
    "offset_x"
    | "offset_y"
    | "scale"
    | "rotation"
    | "opacity"
    | "corner_radius"
    | "blur_radius" => true
    _ =>
      if wire.has_prefix("uniform:") {
        let name = wire.unsafe_substring(start=8, end=wire.length())
        valid_slot_ident(name)
      } else {
        false
      }
  }
}

///|
fn HostBindingSpec::from_ui(b : UiHostBinding) -> HostBindingSpec {
  {
    source: HostVarSourceSpec::from_ui(b.source),
    expr: HostExprSpec::from_ui(b.expr),
    target: host_target_wire(b.target),
  }
}

///|
fn HostBindingSpec::valid(self : HostBindingSpec) -> Bool {
  self.source.valid() && self.expr.valid() && valid_host_target(self.target)
}

///|
fn ShaderUniformSpec::from_ui(u : UiShaderUniform) -> ShaderUniformSpec {
  match u {
    Float(name~, value~) =>
      { name, kind: "float", value: Some(value), x: None, y: None, paint: None }
    Vec2(name~, x~, y~) =>
      { name, kind: "vec2", value: None, x: Some(x), y: Some(y), paint: None }
    Color(name~, paint~) =>
      { name, kind: "color", value: None, x: None, y: None, paint: Some(paint) }
  }
}

///|
fn ShaderUniformSpec::valid(self : ShaderUniformSpec) -> Bool {
  if !valid_slot_ident(self.name) {
    return false
  }
  match self.kind {
    "float" => self.value.map(v => v.is_finite()).unwrap_or(false)
    "vec2" =>
      self.x.map(v => v.is_finite()).unwrap_or(false) &&
      self.y.map(v => v.is_finite()).unwrap_or(false)
    "color" => self.paint.map(p => p.valid()).unwrap_or(false)
    _ => false
  }
}
