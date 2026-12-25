///|
fn parse_align(align : String) -> @ui.UiAlign {
  match align {
    "start" => Start
    "center" => Center
    "end" => End
    _ => Stretch
  }
}

///|
fn parse_tone(tone : String) -> @ui.UiTone {
  match tone {
    "secondary" => Secondary
    "accent" => Accent
    "positive" => Positive
    "warning" => Warning
    "destructive" => Destructive
    _ => Default
  }
}

///|
fn resolve_text(value : TextOrBound, read : (String) -> String?) -> String {
  match value {
    Lit(s) => s
    Path(p) => read(p).unwrap_or("—")
  }
}

///|
fn resolve_bool(value : BoolOrBound, read : (String) -> String?) -> Bool {
  match value {
    Flag(b) => b
    Path(p) =>
      match read(p) {
        Some("true" | "1" | "yes") => true
        _ => false
      }
  }
}

///|
fn parse_small_int(s : String) -> Int32? {
  let trimmed = s.trim()
  if trimmed.is_empty() {
    return None
  }
  let mut acc = 0
  for c in trimmed {
    if c < '0' || c > '9' {
      return None
    }
    if acc > 100000 {
      return None
    }
    acc = acc * 10 + (c.to_int() - '0'.to_int())
  }
  Some(acc)
}

///|
pub fn Surface::render(
  self : Surface,
  read~ : (String) -> String?,
  action~ : (String) -> (String, @ui.UiAction)?,
) -> @ui.UiNode raise {
  fn build(id : String, inverse : Bool) -> @ui.UiNode raise {
    let node = self.nodes[id]
    let key = "dynamic-" + self.id + "-" + id
    match node.kind {
      Column(gap~, align~) => {
        let cells = node.children.map(child => build(child, inverse))
        @ui.column(cells, gap~, align=parse_align(align))
      }
      Row(gap~, align~) => {
        let cells = node.children.map(child => build(child, inverse).grow())
        @ui.row(cells, gap~, align=parse_align(align), collapse_below=248)
      }
      Wrap(gap~, align~) => {
        let cells = node.children.map(child => build(child, inverse))
        @ui.wrap(cells, gap~, align=parse_align(align))
      }
      Card(tone~, elevation~) => {
        let paint = match tone {
          "brand" => @ui.paint(0x3046bc, dark=0x303e99)
          "mist" => @ui.paint(0xeef2ff, dark=0x222c46)
          "accent" => @ui.paint(0xe0f2fe, dark=0x0c2d48)
          "positive" => @ui.paint(0xdcfce7, dark=0x143322)
          "warning" => @ui.paint(0xfef3c7, dark=0x3a2a0b)
          "destructive" => @ui.paint(0xfee2e2, dark=0x3b1818)
          _ => @ui.paint(0xffffff, dark=0x171d30)
        }
        build(node.children[0], tone == "brand")
        .padding(x=16, y=16)
        .background(paint)
        .radius(20)
        .when(elevation > 0, n => n.elevation(elevation))
      }
      Label(value, variant, tone) | Bound(value, variant, tone) => {
        let text = if node.kind is Bound(_, _, _) {
          read(value).unwrap_or("—")
        } else {
          value
        }
        let (size, weight) = match variant {
          "display" => (32, 750)
          "title" => (20, 650)
          "caption" => (13, 550)
          "mono" => (13, 500)
          _ => (16, 500)
        }
        let color = if inverse {
          @ui.paint(0xffffff)
        } else if tone == "accent" {
          @ui.paint(0x1d4ed8, dark=0x93c5fd)
        } else if tone == "positive" {
          @ui.paint(0x166534, dark=0x86efac)
        } else if tone == "warning" {
          @ui.paint(0x92400e, dark=0xfcd34d)
        } else if tone == "destructive" {
          @ui.paint(0x991b1b, dark=0xfca5a5)
        } else if tone == "secondary" || variant == "caption" {
          @ui.paint(0x546080, dark=0xb9c4ed)
        } else {
          @ui.paint(0x141d36, dark=0xf4f6ff)
        }
        @ui.text(key, Literal(text), size~, weight~, color~)
      }
      Badge(text, tone) =>
        @ui.badge(key, Literal(resolve_text(text, read)), tone=parse_tone(tone))
      Metric(label~, value~, tone~) =>
        @ui.stat_card(
          key,
          Literal(resolve_text(label, read)),
          Literal(resolve_text(value, read)),
          tone=parse_tone(tone),
        )
      Progress(label~, completed~, total~) => {
        let resolved_completed = match completed {
          None => None
          Some(Num(v)) => Some(v.clamp(min=0, max=total))
          Some(Path(p)) =>
            read(p).bind(parse_small_int).map(v => v.clamp(min=0, max=total))
        }
        @ui.item(
          @ui.progress(
            key,
            Literal(resolve_text(label, read)),
            completed?=resolved_completed,
            total~,
          ),
        )
      }
      Banner(text~, tone~, retry_action~) => {
        let (retry, retry_label) = match retry_action {
          None => (None, None)
          Some(name) => {
            guard action(name) is Some((lbl, ev)) else {
              fail("action unavailable")
            }
            (Some(ev), Some(@ui.UiText::Literal(lbl)))
          }
        }
        @ui.item(
          Banner({
            id: key,
            text: Literal(resolve_text(text, read)),
            tone: parse_tone(tone),
            icon: None,
            retry_action: retry,
            retry_label,
          }),
        )
      }
      Button(name~, variant~, icon~, disabled~) => {
        guard action(name) is Some((label, event)) else {
          fail("action unavailable")
        }
        let role : @ui.UiButtonRole = match variant {
          "primary" => Primary
          "destructive" => Destructive
          "plain" => Plain
          _ => Secondary
        }
        let safe_event = match (role, event.confirm) {
          (Destructive, None) =>
            {
              ..event,
              confirm: Some({
                title: Literal(label),
                body: None,
                confirm_label: Literal(label),
                cancel_label: None,
                destructive: true,
              }),
            }
          _ => event
        }
        @ui.item(
          Button(
            @ui.ui_button(
              key,
              Literal(label),
              safe_event,
              icon~,
              role~,
              disabled~,
            ),
          ),
        )
      }
      Toggle(label~, checked~, action=action_name) => {
        guard action(action_name) is Some((_, event)) else {
          fail("action unavailable")
        }
        @ui.item(
          Toggle(
            id=key,
            title=Literal(resolve_text(label, read)),
            subtitle=None,
            checked=resolve_bool(checked, read),
            action=event,
          ),
        )
      }
      RowItem(title~, subtitle~, value~, icon~, tone~, action=action_name) => {
        let row_action = match action_name {
          None => None
          Some(name) => {
            guard action(name) is Some((_, event)) else {
              fail("action unavailable")
            }
            Some(event)
          }
        }
        @ui.item(
          @ui.ui_row(
            key,
            Literal(resolve_text(title, read)),
            subtitle?=subtitle.map(s => {
              @ui.UiText::Literal(resolve_text(s, read))
            }),
            value?=value.map(v => @ui.UiText::Literal(resolve_text(v, read))),
            icon?,
            tone=parse_tone(tone),
            action?=row_action,
          ),
        )
      }
      Divider => @ui.item(Divider)
      Spacer => @ui.spacer()
    }
  }
  build("root", false)
}
