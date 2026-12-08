///|
/// Fixed-pitch virtualization probe. This is deliberately a validation
/// fixture rather than a product demo: it makes scroll offset, viewport
/// height, and hover readback observable so real host input can be checked
/// without inspecting framework internals.
pub(all) struct VirtualProbeModel {
  count : Int32
  scroll_offset : Double
  viewport_height : Double
  hovered : Bool
  scroll_events : Int32
  viewport_events : Int32
  horizontal_scroll_offset : Double
  horizontal_viewport_height : Double
  horizontal_scroll_events : Int32
  horizontal_viewport_events : Int32
}

///|
pub(all) enum VirtualProbeMsg {
  Scrolled(Double)
  ViewportChanged(Double)
  HoverChanged(Bool)
  HorizontalScrolled(Double)
  HorizontalViewportChanged(Double)
}

///|
pub fn VirtualProbeModel::new() -> VirtualProbeModel {
  // 480 is only the pre-layout estimate. Hosts replace it with the real
  // viewport fact after the first layout/resize pass.
  {
    count: 200,
    scroll_offset: 0.0,
    viewport_height: 480.0,
    hovered: false,
    scroll_events: 0,
    viewport_events: 0,
    horizontal_scroll_offset: 0.0,
    horizontal_viewport_height: 0.0,
    horizontal_scroll_events: 0,
    horizontal_viewport_events: 0,
  }
}

///|
pub fn virtualprobe_update(
  msg : VirtualProbeMsg,
  model : VirtualProbeModel,
) -> VirtualProbeModel {
  match msg {
    Scrolled(offset) =>
      {
        ..model,
        scroll_offset: offset,
        scroll_events: model.scroll_events + 1,
      }
    ViewportChanged(height) =>
      {
        ..model,
        viewport_height: height,
        viewport_events: model.viewport_events + 1,
      }
    HoverChanged(hovered) => { ..model, hovered, }
    HorizontalScrolled(offset) =>
      {
        ..model,
        horizontal_scroll_offset: offset,
        horizontal_scroll_events: model.horizontal_scroll_events + 1,
      }
    HorizontalViewportChanged(height) =>
      {
        ..model,
        horizontal_viewport_height: height,
        horizontal_viewport_events: model.horizontal_viewport_events + 1,
      }
  }
}

///|
fn probe_row(index : Int32) -> @core.Node[VirtualProbeMsg] {
  @core.row(
    [
      @core.text("probe row \{index}", props=[
        @core.FontSize(14.0),
        @core.Color(@core.rgb(30, 30, 30)),
      ]),
    ],
    props=[
      @core.Width(@core.Size::Fill),
      @core.Height(@core.Size::Px(40.0)),
      @core.Padding(8.0),
      @core.Background(
        if index % 2 == 0 {
          @core.rgb(247, 247, 249)
        } else {
          @core.rgb(238, 238, 242)
        },
      ),
    ],
  ).keyed("probe.row.\{index}")
}

///|
pub fn virtualprobe_view(
  model : VirtualProbeModel,
) -> Array[@core.Node[VirtualProbeMsg]] {
  let hover_bg = if model.hovered {
    @core.rgb(10, 132, 255)
  } else {
    @core.rgb(230, 230, 235)
  }
  let hover_fg = if model.hovered {
    @core.rgb(255, 255, 255)
  } else {
    @core.rgb(30, 30, 30)
  }
  let horizontal_items : Array[@core.Node[VirtualProbeMsg]] = []
  for i in 0..<24 {
    horizontal_items.push(
      @core.text("hcell \{i}", props=[
        @core.FontSize(13.0),
        @core.Color(@core.rgb(30, 30, 30)),
        @core.Width(@core.Size::Px(120.0)),
        @core.Height(@core.Size::Px(40.0)),
      ]).keyed("probe.horizontal.item.\{i}"),
    )
  }
  [
    @core.column(
      [
        @core.text(
          "viewport \{model.viewport_height} · offset \{model.scroll_offset}",
          props=[
            @core.FontSize(12.0),
            @core.Padding(6.0),
            @core.Width(@core.Size::Fill),
            // Fixed even when the readout wraps: the list's fill height
            // must not depend on the textual rendering of its own value.
            @core.Height(@core.Size::Px(48.0)),
          ],
        ).test_id("probe.status"),
        @core.row(
          [
            @core.text(if model.hovered { "hovered" } else { "hover target" }, props=[
              @core.FontSize(14.0),
              @core.Color(hover_fg),
            ]),
          ],
          props=[
            @core.Width(@core.Size::Fill),
            @core.Height(@core.Size::Px(36.0)),
            @core.Padding(8.0),
            @core.Background(hover_bg),
          ],
        )
        .test_id("probe.hover")
        .on_hover(fn(hovered) { VirtualProbeMsg::HoverChanged(hovered) }),
        @core.scroll(
          @core.hstack(horizontal_items, spacing=8.0, props=[]),
          key="probe.horizontal.strip",
          axis=@core.ScrollAxis::Horizontal,
          props=[
            @core.Width(@core.Size::Fill),
            @core.Height(@core.Size::Px(56.0)),
            @core.Background(@core.rgb(244, 244, 248)),
          ],
        )
        .test_id("probe.horizontal")
        .on_scroll(fn(offset) { VirtualProbeMsg::HorizontalScrolled(offset) })
        .on_viewport(fn(height) {
          VirtualProbeMsg::HorizontalViewportChanged(height)
        }),
        @core.scroll(
          @core.virtual_list(
            model.count,
            40.0,
            model.scroll_offset,
            model.viewport_height,
            probe_row,
            overscan=80.0,
            key="probe.rows",
            props=[@core.Width(@core.Size::Fill)],
          ),
          key="probe.list",
          props=[@core.Height(@core.Size::Fill), @core.Width(@core.Size::Fill)],
        )
        .test_id("probe.list")
        .on_scroll(fn(offset) { VirtualProbeMsg::Scrolled(offset) })
        .on_viewport(fn(height) { VirtualProbeMsg::ViewportChanged(height) }),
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
pub fn virtualprobe_state_json(model : VirtualProbeModel) -> String {
  "{\"demo\":\"virtualprobe\",\"count\":" +
  model.count.to_string() +
  ",\"scroll_offset\":" +
  model.scroll_offset.to_string() +
  ",\"viewport_height\":" +
  model.viewport_height.to_string() +
  ",\"hovered\":" +
  model.hovered.to_string() +
  ",\"scroll_events\":" +
  model.scroll_events.to_string() +
  ",\"viewport_events\":" +
  model.viewport_events.to_string() +
  ",\"horizontal_scroll_offset\":" +
  model.horizontal_scroll_offset.to_string() +
  ",\"horizontal_viewport_height\":" +
  model.horizontal_viewport_height.to_string() +
  ",\"horizontal_scroll_events\":" +
  model.horizontal_scroll_events.to_string() +
  ",\"horizontal_viewport_events\":" +
  model.horizontal_viewport_events.to_string() +
  "}"
}
