///|
pub(all) struct RasterProbeModel {
  painted : Bool
}

///|
pub(all) enum RasterProbeMsg {
  Noop
}

///|
pub fn RasterProbeModel::new() -> RasterProbeModel {
  { painted: true, }
}

///|
pub fn rasterprobe_update(
  msg : RasterProbeMsg,
  model : RasterProbeModel,
) -> RasterProbeModel {
  match msg {
    Noop => model
  }
}

///|
fn rasterprobe_commands() -> Array[@core.DrawCmd] {
  [
    @core.DrawCmd::Rect(
      x=0.0,
      y=0.0,
      w=100.0,
      h=80.0,
      color=@core.rgb(255, 255, 255),
      radius=0.0,
    ),
    @core.DrawCmd::TextCmd(
      x=4.0,
      y=4.0,
      text="AA",
      size=12.0,
      bold=false,
      color=@core.rgb(0, 0, 255),
      max_w=0.0,
    ),
    @core.DrawCmd::TextCmd(
      x=35.0,
      y=4.0,
      text="one two three four",
      size=9.0,
      bold=false,
      color=@core.rgb(0, 150, 0),
      max_w=34.0,
    ),
    @core.DrawCmd::ClipPush(x=35.0, y=32.0, w=45.0, h=38.0),
    @core.DrawCmd::ClipPush(x=45.0, y=38.0, w=25.0, h=22.0),
    @core.DrawCmd::Rect(
      x=0.0,
      y=30.0,
      w=100.0,
      h=45.0,
      color=@core.rgb(255, 0, 0),
      radius=0.0,
    ),
    @core.DrawCmd::ClipPop,
    @core.DrawCmd::Rect(
      x=30.0,
      y=50.0,
      w=60.0,
      h=15.0,
      color=@core.rgb(255, 204, 0),
      radius=0.0,
    ),
    @core.DrawCmd::ClipPop,
    @core.DrawCmd::Rect(
      x=5.0,
      y=40.0,
      w=20.0,
      h=20.0,
      color=@core.rgb(0, 128, 255),
      radius=0.0,
    ),
  ]
}

///|
pub fn rasterprobe_view(
  _model : RasterProbeModel,
) -> Array[@core.Node[RasterProbeMsg]] {
  [
    @core.column(
      [
        @core.text("raster probe", props=[
          @core.FontSize(18.0),
          @core.Bold(true),
          @core.Color(@core.rgb(20, 20, 20)),
        ]),
        @core.raster(
          rasterprobe_commands(),
          viewport_width=100.0,
          viewport_height=80.0,
          key="raster-probe",
          props=[
            @core.Width(@core.Size::Px(150.0)),
            @core.Height(@core.Size::Px(100.0)),
            @core.TestId("raster.probe"),
            @core.SemanticRole("image"),
            @core.AccessibilityLabel("Raster text and nested clip probe"),
          ],
        ),
      ],
      props=[
        @core.Width(@core.Size::Fill),
        @core.Height(@core.Size::Fill),
        @core.Gap(10.0),
        @core.Padding(20.0),
        @core.Background(@core.rgb(245, 245, 245)),
      ],
    ),
  ]
}

///|
pub fn rasterprobe_state_json(model : RasterProbeModel) -> String {
  "{\"demo\":\"rasterprobe\",\"painted\":" + model.painted.to_string() + "}"
}
