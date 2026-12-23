///|
/// Appearance for interactive items inside a composition. Automatic with no
/// custom content keeps the host's existing native control.
pub(all) enum UiControlStyle {
  Automatic
  Plain
  Outlined
  Filled
}

///|
/// The semantic target of a label, independent of the chosen preset.
#derive(Eq, Debug)
pub(all) enum UiControlKind {
  Button
  Toggle
  Picker
  Row
  Destination
  Menu
}

///|
/// Read-only input to the content builder. A picker invokes the builder
/// once per option. Only the original semantic item supplies actions.
pub struct UiControlLabel {
  kind : UiControlKind
  subtitle : UiText?
  detail : UiText?
  id : String
  title : UiText
  value : String?
  selected : Bool
  disabled : Bool
}

///|
/// Reuse the localized name. Label contents are scoped to their control.
pub fn UiControlLabel::label(self : UiControlLabel) -> UiNode {
  text(self.id, self.title, weight=if self.selected { 650 } else { 500 })
}

///|
#derive(Eq, Debug, FromJson, ToJson)
priv struct ControlSpec {
  style : String
  vertical : Bool
}

///|
priv struct ControlContent {
  build : (UiControlLabel) -> UiNode
  vertical : Bool
  gap : Int32
}

///|
fn UiItem::control_labels(
  self : UiItem,
  destination : Bool?,
) -> Array[UiControlLabel] {
  match self {
    Button(b) =>
      [
        {
          kind: if destination is Some(_) {
            Destination
          } else {
            Button
          },
          id: b.id,
          title: b.label,
          subtitle: None,
          detail: None,
          value: None,
          selected: destination.unwrap_or(false),
          disabled: b.disabled,
        },
      ]
    Toggle(id~, title~, subtitle~, checked~, ..) =>
      [
        {
          kind: Toggle,
          id,
          title,
          subtitle,
          detail: None,
          value: None,
          selected: checked,
          disabled: false,
        },
      ]
    Row(id~, title~, subtitle~, value~, disabled~, ..) =>
      [
        {
          kind: Row,
          id,
          title,
          subtitle,
          detail: value,
          value: None,
          selected: false,
          disabled,
        },
      ]
    Menu(id~, title~, disabled~, ..) =>
      [
        {
          kind: Menu,
          id,
          title,
          subtitle: None,
          detail: None,
          value: None,
          selected: false,
          disabled,
        },
      ]
    Picker(id~, options~, selected~, ..) if options.length() < 512 =>
      options.map(option => UiControlLabel::{
        kind: Picker,
        id,
        title: option.label,
        subtitle: None,
        detail: None,
        value: Some(option.value),
        selected: option.value == selected,
        disabled: false,
      })
    _ => []
  }
}

///|
/// Set a preset for a control or a row, column or overlay of controls.
/// The nearest preset wins. Automatic cancels an inherited preset.
pub fn UiNode::style(self : UiNode, style : UiControlStyle) -> UiNode {
  { ..self, preset: Some(style), }
}

///|
/// Replace visible labels on a control or a subtree. The nearest builder
/// wins independently of style. Only passive label content is allowed.
/// Pickers visit each option in order, horizontally by default.
pub fn UiNode::content(
  self : UiNode,
  build : (UiControlLabel) -> UiNode,
  vertical~ : Bool = false,
  gap~ : Int32 = 8,
) -> UiNode {
  {
    ..self,
    labels: Some({ build, vertical, gap: gap.clamp(min=0, max=512), }),
  }
}

///|
fn UiControlStyle::wire(self : UiControlStyle) -> String {
  match self {
    Automatic => "automatic"
    Plain => "plain"
    Outlined => "outlined"
    Filled => "filled"
  }
}

///|
/// Resolve inherited presentation once, before encoding. Hosts only see
/// ordinary per-control nodes. No callback or scope enters the wire format.
fn UiNode::resolve_control(
  self : UiNode,
  preset : UiControlStyle,
  labels : ControlContent?,
  destination : Bool?,
) -> UiNode {
  if preset is Automatic && labels is None {
    return self
  }
  guard self.spec.kind == "item" &&
    self.leaf is Some(item) &&
    item is (Button(_) | Toggle(..) | Picker(..) | Row(..) | Menu(..)) else {
    // Inheritance skips unrelated leaves. Direct misuse remains invalid.
    if self.labels is Some(_) || self.preset is Some(Plain | Outlined | Filled) {
      return { ..self, spec: { ..self.spec, kind: "invalid", }, }
    }
    return self
  }
  let style = preset.wire()
  let control : ControlSpec = {
    style,
    vertical: labels.map(c => c.vertical).unwrap_or(false),
  }
  let spec = { ..self.spec, control: Some(control), }
  guard labels is Some(content) else {
    // A shared preset should not hide the value or secondary text of a row.
    if item is Row(id~, title~, subtitle~, value~, accessory~, action=Some(_), ..) {
      let lines = [text(id, title, weight=500)]
      if subtitle is Some(caption) {
        lines.push(text(id, caption, size=14))
      }
      let parts = [column(lines, align=Start).grow()]
      if value is Some(detail) {
        parts.push(text(id, detail))
      }
      match accessory {
        Empty => ()
        Chevron => parts.push(text(id, Literal("›")))
        Checkmark => parts.push(text(id, Literal("✓")))
        Badge(badge) => parts.push(text(id, badge, weight=600))
      }
      return { ..self, spec, children: [row(parts, gap=8)], }
    }
    return { ..self, spec, }
  }
  let entries = item.control_labels(destination)
  guard !entries.is_empty() else {
    return { ..self, spec: { ..spec, kind: "invalid", }, }
  }
  {
    ..self,
    children: entries.map(content.build),
    spec: { ..spec, gap: content.gap, },
  }
}

///|
fn ControlSpec::valid(self : ControlSpec, item : UiItem, count : Int32) -> Bool {
  guard self.style is ("automatic" | "plain" | "outlined" | "filled") else {
    return false
  }
  let size = match item {
    Button(b) if !text_is_empty(b.label) => 1
    Toggle(title~, ..) | Row(title~, ..) | Menu(title~, ..) if !text_is_empty(
      title,
    ) => 1
    Picker(title~, options~, ..) if !text_is_empty(title) &&
      options.length() >= 2 &&
      options.iter().all(o => !text_is_empty(o.label)) => options.length()
    _ => return false
  }
  count == size || (count == 0 && self.style != "automatic")
}
