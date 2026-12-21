///|
/// Resolve data and actions on the host, including the button label. The
/// returned composition can be embedded beside trusted application controls.
pub fn Surface::render(
  self : Surface,
  read~ : (String) -> String?,
  action~ : (String) -> (String, @ui.UiAction)?,
) -> @ui.UiNode raise {
  fn build(id : String, inverse : Bool) -> @ui.UiNode raise {
    let node = self.nodes[id]
    let key = "dynamic-" + self.id + "-" + id
    match node.kind {
      Column | Row => {
        let cells = []
        for child in node.children {
          let cell = build(child, inverse)
          cells.push(if node.kind is Row { cell.grow() } else { cell })
        }
        if node.kind is Row {
          @ui.row(cells, gap=10, collapse_below=248)
        } else {
          @ui.column(cells, gap=12)
        }
      }
      Card(tone) => {
        let paint = match tone {
          "brand" => @ui.paint(0x3046bc, dark=0x303e99)
          "mist" => @ui.paint(0xeef2ff, dark=0x222c46)
          _ => @ui.paint(0xffffff, dark=0x171d30)
        }
        build(node.children[0], tone == "brand")
        .padding(x=16, y=16)
        .background(paint)
        .radius(20)
      }
      Label(value, variant) | Bound(value, variant) => {
        let text = if node.kind is Bound(_, _) {
          read(value).unwrap_or("—")
        } else {
          value
        }
        let (size, weight) = match variant {
          "display" => (32, 750)
          "title" => (20, 650)
          "caption" => (13, 550)
          _ => (16, 500)
        }
        let color = if inverse {
          @ui.paint(0xffffff)
        } else if variant == "caption" {
          @ui.paint(0x546080, dark=0xb9c4ed)
        } else {
          @ui.paint(0x141d36, dark=0xf4f6ff)
        }
        @ui.text(key, Literal(text), size~, weight~, color~)
      }
      Button(name, primary) => {
        guard action(name) is Some((label, event)) else {
          fail("action unavailable")
        }
        @ui.item(
          Button(
            @ui.ui_button(
              key,
              Literal(label),
              event,
              role=if primary { Primary } else { Secondary },
            ),
          ),
        )
      }
    }
  }
  build("root", false)
}
