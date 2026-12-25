///|
pub(all) enum UiControlStyle {
  Automatic
  Plain
  Outlined
  Filled
}

///|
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
pub fn UiNode::style(self : UiNode, style : UiControlStyle) -> UiNode {
  { ..self, preset: Some(style), }
}

///|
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
    if item
      is Row(id~, title~, subtitle~, value~, accessory~, action=Some(_), ..) {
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
