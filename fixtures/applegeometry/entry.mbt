///|
/// Apple host geometry validation fixture. This is deliberately not a product
/// demo: it makes the horizontal scroller's cross-axis viewport fact visible
/// through the debug state endpoint so host_validate can distinguish correct
/// height semantics from accidentally reporting main-axis width.

priv struct AppleGeometryModel {
  horizontal_viewport_height : Double
  horizontal_viewport_events : Int32
  horizontal_scroll_offset : Double
  horizontal_scroll_events : Int32
}

///|
priv enum AppleGeometryMsg {
  HorizontalViewport(Double)
  HorizontalScrolled(Double)
}

///|
fn AppleGeometryModel::new() -> AppleGeometryModel {
  {
    horizontal_viewport_height: 0.0,
    horizontal_viewport_events: 0,
    horizontal_scroll_offset: 0.0,
    horizontal_scroll_events: 0,
  }
}

///|
fn update(
  msg : AppleGeometryMsg,
  model : AppleGeometryModel,
) -> AppleGeometryModel {
  match msg {
    HorizontalViewport(height) =>
      {
        ..model,
        horizontal_viewport_height: height,
        horizontal_viewport_events: model.horizontal_viewport_events + 1,
      }
    HorizontalScrolled(offset) =>
      {
        ..model,
        horizontal_scroll_offset: offset,
        horizontal_scroll_events: model.horizontal_scroll_events + 1,
      }
  }
}

///|
let model : Ref[AppleGeometryModel] = { val: AppleGeometryModel::new() }

///|
fn strip_cell(index : Int32) -> @core.Node[AppleGeometryMsg] {
  @core.row(
    [
      @core.text("cell \{index}", props=[
        @core.FontSize(14.0),
        @core.Color(@core.rgb(30, 30, 30)),
      ]),
    ],
    props=[
      @core.Width(@core.Size::Px(140.0)),
      @core.Height(@core.Size::Px(80.0)),
      @core.Padding(8.0),
      @core.Background(
        if index % 2 == 0 {
          @core.rgb(235, 240, 255)
        } else {
          @core.rgb(226, 235, 246)
        },
      ),
    ],
  ).keyed("applegeometry.cell.\{index}")
}

///|
fn view(model : AppleGeometryModel) -> Array[@core.Node[AppleGeometryMsg]] {
  let cells : Array[@core.Node[AppleGeometryMsg]] = []
  for index in 0..<20 {
    cells.push(strip_cell(index))
  }
  [
    @core.column(
      [
        @core.text(
          "horizontal viewport \{model.horizontal_viewport_height} · events \{model.horizontal_viewport_events}",
          props=[
            @core.FontSize(12.0),
            @core.Padding(6.0),
            @core.Width(@core.Size::Fill),
            @core.Height(@core.Size::Px(48.0)),
          ],
        ).test_id("applegeometry.status"),
        @core.scroll(
          @core.row(cells, props=[@core.Gap(8.0)]),
          key="applegeometry.strip",
          axis=@core.ScrollAxis::Horizontal,
          props=[
            @core.Width(@core.Size::Fill),
            @core.Height(@core.Size::Px(120.0)),
          ],
        )
        .test_id("applegeometry.strip")
        .on_viewport(fn(height) { AppleGeometryMsg::HorizontalViewport(height) })
        .on_scroll(fn(offset) { AppleGeometryMsg::HorizontalScrolled(offset) }),
      ],
      props=[
        @core.Width(@core.Size::Fill),
        @core.Height(@core.Size::Fill),
        @core.Background(@core.rgb(255, 255, 255)),
      ],
    ),
  ]
}

///|
fn state_json(model : AppleGeometryModel) -> String {
  "{\"demo\":\"applegeometry\",\"horizontal_viewport_height\":" +
  model.horizontal_viewport_height.to_string() +
  ",\"horizontal_viewport_events\":" +
  model.horizontal_viewport_events.to_string() +
  ",\"horizontal_scroll_offset\":" +
  model.horizontal_scroll_offset.to_string() +
  ",\"horizontal_scroll_events\":" +
  model.horizontal_scroll_events.to_string() +
  "}"
}

///|
#export_name("deng_setup")
pub fn deng_setup() -> Unit {
  @shell.register_state_provider(fn() { state_json(model.val) })
  ignore(
    @shell.register_semantic_app(
      fn() { view(model.val) },
      fn(msg) { model.val = update(msg, model.val) },
    ),
  )
}

///|
#export_name("deng_ops")
pub fn deng_ops() -> String {
  @shell.semantic_ops_json()
}

///|
#export_name("deng_ui_event")
pub fn deng_ui_event(handler_id : Int32, payload : String) -> Unit {
  @shell.semantic_event(handler_id, payload)
}

///|
#export_name("deng_semantic_key")
pub fn deng_semantic_key(name : String) -> Unit {
  @shell.semantic_key(name)
}

///|
#export_name("deng_semantic_input_focused")
pub fn deng_semantic_input_focused() -> Unit {
  @shell.semantic_input_focused()
}

///|
#export_name("deng_output_ack")
pub fn deng_output_ack(seq : Int64, stage : Int32) -> Unit {
  @shell.output_ack_stage(seq, stage)
}

///|
#export_name("deng_host_event")
pub fn deng_host_event(payload : String) -> Unit {
  @shell.host_event(payload)
}

///|
#export_name("deng_geometry_flush")
pub fn deng_geometry_flush(output_seq : Int64, revision : Int64) -> Unit {
  @shell.note_native_geometry_flush(output_seq, revision)
}

///|
#export_name("deng_debug_command")
pub fn deng_debug_command(line : String) -> String {
  @shell.handle_debug_command(line)
}

///|
#export_name("deng_platform_info")
pub fn deng_platform_info(json : String) -> Unit {
  @shell.set_platform_info(json)
}

///|
#export_name("deng_dirty")
pub fn deng_dirty() -> Int32 {
  @shell.is_dirty()
}

///|
#export_name("deng_tick")
pub fn deng_tick() -> Unit {

}

///|
#export_name("deng_tick_interval_ms")
pub fn deng_tick_interval_ms() -> Int32 {
  0
}

///|
#export_name("deng_audio_intent")
pub fn deng_audio_intent() -> String {
  ""
}

///|
#export_name("deng_audio_position")
pub fn deng_audio_position(_position : Double) -> Unit {

}
