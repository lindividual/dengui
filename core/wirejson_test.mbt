///|
/// Byte-equality pins for the streaming wire encoders. The reference
/// implementations below are copies of the original Json-tree encoders;
/// the streaming versions in framejson.mbt / protocol.mbt must produce
/// identical bytes for every input.

///|
fn ref_cmd_json(cmd : @core.DrawCmd) -> Json {
  match cmd {
    @core.DrawCmd::Rect(x~, y~, w~, h~, color~, radius~) =>
      {
        "cmd": "rect",
        "x": x,
        "y": y,
        "w": w,
        "h": h,
        "color": color.reinterpret_as_int(),
        "radius": radius,
      }
    @core.DrawCmd::TextCmd(x~, y~, text~, size~, bold~, color~, max_w~) =>
      {
        "cmd": "text",
        "x": x,
        "y": y,
        "text": text,
        "size": size,
        "bold": bold,
        "color": color.reinterpret_as_int(),
        "maxW": max_w,
      }
    @core.DrawCmd::ClipPush(x~, y~, w~, h~) =>
      { "cmd": "clipPush", "x": x, "y": y, "w": w, "h": h }
    @core.DrawCmd::ClipPop => { "cmd": "clipPop" }
    @core.DrawCmd::ShapeCmd(x~, y~, w~, h~, path~, viewport~, color~) =>
      {
        "cmd": "shape",
        "x": x,
        "y": y,
        "w": w,
        "h": h,
        "path": path,
        "viewport": viewport,
        "color": color.reinterpret_as_int(),
      }
    @core.DrawCmd::ShapeRectCmd(x~, y~, w~, h~, path~, viewport_width~, viewport_height~, color~) =>
      {
        "cmd": "shape",
        "x": x,
        "y": y,
        "w": w,
        "h": h,
        "path": path,
        "viewport": viewport_width,
        "viewport_width": viewport_width,
        "viewport_height": viewport_height,
        "color": color.reinterpret_as_int(),
      }
  }
}

///|
fn ref_frame_json(frame : @core.Frame, seq : Int64) -> String {
  let input_json : Json = match frame.input {
    Some(o) =>
      {
        "x": o.x,
        "y": o.y,
        "w": o.w,
        "h": o.h,
        "value": o.value,
        "placeholder": o.placeholder,
        "focused": o.focused,
      }
    None => Json::null()
  }
  Json::object({
    "seq": seq.to_double(),
    "commands": Json::array(frame.commands.map(ref_cmd_json)),
    "input": input_json,
  }).stringify()
}

///|
test "streaming frame_json is byte-identical to the tree encoding" {
  let commands : Array[@core.DrawCmd] = [
    @core.DrawCmd::Rect(
      x=10.0,
      y=20.5,
      w=100.25,
      h=40.0,
      color=@core.rgb(255, 0, 0),
      radius=8.0,
    ),
    @core.DrawCmd::TextCmd(
      x=0.0,
      y=0.0,
      text="héllo\n\"quoted\" 🤣",
      size=16.0,
      bold=true,
      color=@core.rgb(0, 0, 0),
      max_w=123.456,
    ),
    @core.DrawCmd::ClipPush(x=1.5, y=2.5, w=3.5, h=4.5),
    @core.DrawCmd::ClipPop,
    @core.DrawCmd::ShapeCmd(
      x=5.0,
      y=6.0,
      w=24.0,
      h=24.0,
      path="M12 3v18 M3 12h18",
      viewport=24.0,
      color=@core.rgb(255, 255, 255),
    ),
    @core.DrawCmd::ShapeRectCmd(
      x=7.0,
      y=8.0,
      w=130.0,
      h=58.0,
      path="M0 0h65v29h-65z",
      viewport_width=65.0,
      viewport_height=29.0,
      color=@core.rgb(255, 255, 255),
    ),
    @core.DrawCmd::TextCmd(
      x=7.0,
      y=8.0,
      text="",
      size=0.5,
      bold=false,
      color=4294967295U,
      max_w=0.0,
    ),
  ]
  let frame1 : @core.Frame = { commands, input: None, }
  assert_eq(@core.frame_json(frame1, seq=9L), ref_frame_json(frame1, 9L))
  let frame2 : @core.Frame = {
    commands: [],
    input: Some({
      x: 1.0,
      y: 2.0,
      w: 200.0,
      h: 32.0,
      value: "typed\nvalue",
      placeholder: "pläceholder",
      focused: true,
    }),
  }
  assert_eq(@core.frame_json(frame2, seq=0L), ref_frame_json(frame2, 0L))
}

///|
fn ref_ops_document_json(ops : Array[@core.Op], seq : Int64) -> String {
  Json::object({
    "version": 1,
    "seq": seq.to_double(),
    "ops": Json::array(ops.map(@core.op_json)),
  }).stringify()
}

///|
test "streaming ops_document_json is byte-identical to the tree encoding" {
  let props : Array[@core.Prop] = [
    @core.Prop::Width(@core.Size::Px(100.5)),
    @core.Prop::Height(@core.Size::Fraction(0.72)),
    @core.Prop::MinWidth(10.0),
    @core.Prop::MaxWidth(420.0),
    @core.Prop::MinHeight(20.0),
    @core.Prop::MaxHeight(700.0),
    @core.Prop::Gap(8.0),
    @core.Prop::Padding(0.25),
    @core.Prop::PaddingTop(1.0),
    @core.Prop::PaddingLeading(2.0),
    @core.Prop::PaddingBottom(3.0),
    @core.Prop::PaddingTrailing(4.0),
    @core.Prop::LayoutWeight(2.5),
    @core.Prop::ScrollAxis(@core.ScrollAxis::Horizontal),
    @core.Prop::Offset(6.0, 7.5),
    @core.Prop::FontSize(16.0),
    @core.Prop::Bold(true),
    @core.Prop::Strikethrough(false),
    @core.Prop::Color(4278190335U),
    @core.Prop::Background(@core.rgb(1, 2, 3)),
    @core.Prop::Placeholder("pläce\nholder"),
    @core.Prop::Value("v\"al"),
    @core.Prop::InputMode("email"),
    @core.Prop::AutoComplete("one-time-code"),
    @core.Prop::AutoCorrect(false),
    @core.Prop::AutoCapitalize("none"),
    @core.Prop::CornerRadius(8.5),
    @core.Prop::BackdropBlur(18.0),
    @core.Prop::FadeTransition(true),
    @core.Prop::Focused(false),
    @core.Prop::AnchorBottom(true),
    @core.Prop::HStackAlignment(@core.VerticalAlignment::Center),
    @core.Prop::VStackAlignment(@core.HorizontalAlignment::Trailing),
    @core.Prop::ZStackAlignment(@core.Alignment::BottomTrailing),
    @core.Prop::FrameAlignment(@core.Alignment::TopLeading),
    @core.Prop::TestId("tid"),
    @core.Prop::SemanticRole("button"),
    @core.Prop::AccessibilityLabel("labél"),
    @core.Prop::AccessibilityHint("hint🤣"),
    @core.Prop::SemanticState("checked"),
    @core.Prop::ShapeViewport(24.0),
    @core.Prop::ShapeViewportSize(65.0, 29.0),
  ]
  let ops : Array[@core.Op] = [
    @core.Op::Create(
      id=7,
      parent=0,
      index=2,
      kind=@core.Kind::Button,
      key="k\"ey",
      props~,
      text="héllo\n🤣",
      raster=Some({
        viewport_width: 100.0,
        viewport_height: 50.0,
        commands: [
          @core.DrawCmd::Rect(
            x=1.0,
            y=2.0,
            w=3.0,
            h=4.0,
            color=4294901760U,
            radius=1.5,
          ),
        ],
      }),
      on=[(@core.Event::Click, 42), (@core.Event::Input, 43)],
    ),
    @core.Op::Update(id=7, props=[], text="", raster=None, on=[]),
    @core.Op::Remove(id=9),
    @core.Op::Move(id=7, parent=1, index=3),
    @core.Op::Create(
      id=11,
      parent=0,
      index=0,
      kind=@core.Kind::Custom("wid-get"),
      key="",
      props=[],
      text="",
      raster=None,
      on=[],
    ),
  ]
  assert_eq(@core.ops_document_json(ops, 17L), ref_ops_document_json(ops, 17L))
  assert_eq(@core.ops_document_json([], 0L), ref_ops_document_json([], 0L))
  assert_eq(
    @core.ops_document_json_with_input_seq([], 3L, 2L),
    "{\"version\":1,\"seq\":3,\"input_seq\":2,\"ops\":[]}",
  )
}
