///|
/// Headless semantic-shell contract: ops are pulled, never pushed; handler
/// ids round-trip into typed messages; input focus/key policy stays with
/// the app instead of being hard-coded in the framework.
priv enum SemanticTestMsg {
  Edit(String)
  Submit
  Hover(Bool)
  Scrolled(Double)
  ViewportChanged(Double)
}

///|
priv struct SemanticFixture {
  draft : Ref[String]
  keys : Ref[Array[String]]
  focuses : Ref[Int32]
  hovers : Ref[Array[Bool]]
  scroll_positions : Ref[Array[Double]]
  viewport_heights : Ref[Array[Double]]
}

///|
fn semantic_fixture() -> SemanticFixture {
  let draft : Ref[String] = { val: "", }
  let keys : Ref[Array[String]] = { val: [], }
  let focuses : Ref[Int32] = { val: 0, }
  let hovers : Ref[Array[Bool]] = { val: [], }
  let scroll_positions : Ref[Array[Double]] = { val: [], }
  let viewport_heights : Ref[Array[Double]] = { val: [], }
  ignore(
    @shell.register_semantic_app(
      fn() {
        [
          @core.text_input(
            draft.val,
            fn(s) { SemanticTestMsg::Edit(s) },
            on_submit=Some(SemanticTestMsg::Submit),
            key="composer",
          ).test_id("composer").on_hover(fn(inside) {
            SemanticTestMsg::Hover(inside)
          }).on_scroll(fn(offset) { SemanticTestMsg::Scrolled(offset) })
          .on_viewport(fn(height) { SemanticTestMsg::ViewportChanged(height) }),
        ]
      },
      fn(msg) {
        match msg {
          SemanticTestMsg::Edit(s) => draft.val = s
          SemanticTestMsg::Submit => draft.val = ""
          SemanticTestMsg::Hover(inside) => hovers.val.push(inside)
          SemanticTestMsg::Scrolled(offset) => scroll_positions.val.push(offset)
          SemanticTestMsg::ViewportChanged(height) => viewport_heights.val.push(height)
        }
      },
      key=fn(name) { keys.val.push(name) },
      input_focused=fn() { focuses.val = focuses.val + 1 },
    ),
  )
  { draft, keys, focuses, hovers, scroll_positions, viewport_heights, }
}

///|

///|
/// Extract the text input's event id from a pulled ops document. Handler
/// ids cross the wire only in Create/Update payloads, and unchanged trees
/// no longer emit updates — extraction must read the batch that actually
/// introduced the listener, exactly like a real mirror backend does.
fn event_id_from_json(text : String, event_name : String) -> Int32 raise {
  let parsed = @json.parse(text) catch { _ => fail("bad ops json") }
  guard parsed is Object(doc) else { fail("ops document is not an object") }
  guard doc.get("ops") is Some(Array(ops)) else { fail("missing ops array") }
  for op in ops {
    guard op is Object(fields) else { continue }
    if fields.get("on") is Some(Array(on)) {
      for pair in on {
        if pair is Array([String(name), Number(id, ..)]) && name == event_name {
          return id.to_int()
        }
      }
    }
  }
  fail("missing wire event")
  -1
}

///|
fn semantic_output_seq(text : String) -> Int64 raise {
  let parsed = @json.parse(text) catch { _ => fail("bad semantic output json") }
  guard parsed is Object(obj) else { fail("semantic output is not an object") }
  match obj.get("seq") {
    Some(Number(n, ..)) => n.to_int64()
    _ => fail("missing numeric semantic output seq")
  }
}

///|
test "semantic shell pulls versioned ops and consumes dirty" {
  let fixture = semantic_fixture()
  assert_eq(@shell.is_dirty(), 1)
  let first = @shell.semantic_ops_json()
  assert_true(first.contains("\"version\":1"))
  assert_true(semantic_output_seq(first) > 0L)
  assert_true(first.contains("text-input"))
  assert_eq(@shell.is_dirty(), 0)
  @shell.draw_ack(semantic_output_seq(first))
  ignore(fixture)
}

///|
test "semantic event round trip updates model through app dispatch" {
  let fixture = semantic_fixture()
  let initial = @shell.semantic_ops_json()
  @shell.draw_ack(semantic_output_seq(initial))
  let input_id = event_id_from_json(initial, "input")
  @shell.semantic_event(input_id, "hello")
  assert_eq(fixture.draft.val, "hello")
  assert_eq(@shell.is_dirty(), 1)
  let pulled = @shell.semantic_ops_json()
  assert_true(pulled.contains("hello"))
  assert_eq(@shell.is_dirty(), 0)
  @shell.draw_ack(semantic_output_seq(pulled))
}

///|
test "semantic input returning to its initial value still yields a sync batch" {
  let fixture = semantic_fixture()
  let initial = @shell.semantic_ops_json()
  @shell.draw_ack(semantic_output_seq(initial))
  let input_id = event_id_from_json(initial, "input")
  @shell.semantic_event(input_id, "a")
  @shell.semantic_event(input_id, "")
  assert_eq(fixture.draft.val, "")
  assert_eq(@shell.is_dirty(), 1)
  let pulled = @shell.semantic_ops_json()
  assert_true(pulled.contains("\"ops\":[]"))
  assert_true(pulled.contains("\"input_seq\":2"))
  assert_eq(@shell.is_dirty(), 0)
  @shell.draw_ack(semantic_output_seq(pulled))
}

///|
test "semantic key and input focus route to app policy" {
  let fixture = semantic_fixture()
  @shell.semantic_key("escape")
  @shell.semantic_input_focused()
  assert_eq(fixture.keys.val, ["escape"])
  assert_eq(fixture.focuses.val, 1)
  assert_eq(@shell.is_dirty(), 1)
}

///|
test "semantic scroll event round trip preserves numeric position" {
  let fixture = semantic_fixture()
  let initial = @shell.semantic_ops_json()
  @shell.draw_ack(semantic_output_seq(initial))
  let scroll_id = event_id_from_json(initial, "scroll")
  @shell.semantic_event(scroll_id, "42.5")
  let response = @shell.handle_debug_command(
    "{\"cmd\":\"ui_scroll\",\"test_id\":\"composer\",\"offset\":7.25}",
  )
  assert_true(response.contains("\"ok\":true"))
  assert_eq(fixture.scroll_positions.val, [42.5, 7.25])
  assert_eq(@shell.is_dirty(), 1)
  let pulled = @shell.semantic_ops_json()
  @shell.draw_ack(semantic_output_seq(pulled))
}

///|
test "semantic viewport event round trip preserves numeric height" {
  let fixture = semantic_fixture()
  let initial = @shell.semantic_ops_json()
  @shell.draw_ack(semantic_output_seq(initial))
  let viewport_id = event_id_from_json(initial, "viewport")
  @shell.semantic_event(viewport_id, "613.5")
  assert_eq(fixture.viewport_heights.val, [613.5])
  assert_eq(@shell.is_dirty(), 1)
  let pulled = @shell.semantic_ops_json()
  @shell.draw_ack(semantic_output_seq(pulled))
}

///|
test "debug ui_tree exposes semantic automation projection" {
  let fixture = semantic_fixture()
  let response = @shell.handle_debug_command("{\"cmd\":\"ui_tree\"}")
  assert_true(response.contains("\"ok\":true"))
  assert_true(response.contains("\"backend\":\"semantic\""))
  assert_true(response.contains("\"test_id\":\"composer\""))
  assert_true(
    response.contains(
      "\"events\":[\"input\",\"submit\",\"hover\",\"scroll\",\"viewport\"]",
    ),
  )
  ignore(fixture)
}

///|
test "automation tree queries reuse the invalidation generation cache" {
  let draft : Ref[String] = { val: "", }
  let renders : Ref[Int32] = { val: 0, }
  ignore(
    @shell.register_semantic_app(
      fn() {
        renders.val = renders.val + 1
        [
          @core.text_input(
            draft.val,
            fn(s) { SemanticTestMsg::Edit(s) },
            key="composer",
          ).test_id("composer"),
        ]
      },
      fn(msg) {
        match msg {
          SemanticTestMsg::Edit(s) => draft.val = s
          SemanticTestMsg::Submit => draft.val = ""
          SemanticTestMsg::Hover(_) => ()
          SemanticTestMsg::Scrolled(_) => ()
          SemanticTestMsg::ViewportChanged(_) => ()
        }
      },
    ),
  )
  ignore(@shell.handle_debug_command("{\"cmd\":\"ui_tree\"}"))
  assert_eq(renders.val, 1)
  ignore(@shell.handle_debug_command("{\"cmd\":\"ui_tree\"}"))
  ignore(
    @shell.handle_debug_command(
      "{\"cmd\":\"ui_tree\",\"test_id\":\"composer\",\"depth\":0}",
    ),
  )
  assert_eq(renders.val, 1)
  ignore(
    @shell.handle_debug_command(
      "{\"cmd\":\"ui_input\",\"test_id\":\"composer\",\"text\":\"fresh\"}",
    ),
  )
  let response = @shell.handle_debug_command("{\"cmd\":\"ui_tree\"}")
  assert_eq(renders.val, 2)
  assert_true(response.contains("fresh"))
}


///|
priv enum CanvasAutomationMsg {
  Noop
}

///|
test "canvas automation provider projects the same semantic tree" {
  let app : @core.CanvasApp[Unit, CanvasAutomationMsg] = @core.CanvasApp::new(
    (),
    fn(_msg, model) { model },
    fn(_model) {
      [@core.text("canvas text").test_id("canvas.root").keyed("root")]
    },
  )
  @shell.register_canvas_automation(app)
  @shell.set_platform_info("{\"os\":\"test\",\"backend\":\"canvas\"}")
  let response = @shell.handle_debug_command("{\"cmd\":\"ui_tree\"}")
  assert_true(response.contains("\"backend\":\"canvas\""))
  assert_true(response.contains("\"test_id\":\"canvas.root\""))
  let first_diff = @shell.handle_debug_command("{\"cmd\":\"ui_diff\"}")
  assert_true(first_diff.contains("\"change\":\"added\""))
  let quiet_diff = @shell.handle_debug_command("{\"cmd\":\"ui_diff\"}")
  assert_true(quiet_diff.contains("\"changes\":[]"))
  @shell.set_platform_info("{\"os\":\"test\",\"backend\":\"semantic\"}")
  ignore(CanvasAutomationMsg::Noop)
}

///|
test "debug ui_hover drives typed enter and leave intent" {
  let fixture = semantic_fixture()
  let enter = @shell.handle_debug_command(
    "{\"cmd\":\"ui_hover\",\"test_id\":\"composer\",\"hovered\":true}",
  )
  assert_true(enter.contains("\"ok\":true"))
  let leave = @shell.handle_debug_command(
    "{\"cmd\":\"ui_hover\",\"test_id\":\"composer\",\"hovered\":false}",
  )
  assert_true(leave.contains("\"ok\":true"))
  assert_eq(fixture.hovers.val, [true, false])
}

///|
test "debug semantic input and submit drive app intent by test id" {
  let fixture = semantic_fixture()
  let input_response = @shell.handle_debug_command(
    "{\"cmd\":\"ui_input\",\"test_id\":\"composer\",\"text\":\"hello agent\"}",
  )
  assert_true(input_response.contains("\"ok\":true"))
  assert_eq(fixture.draft.val, "hello agent")
  let submit_response = @shell.handle_debug_command(
    "{\"cmd\":\"ui_submit\",\"test_id\":\"composer\"}",
  )
  assert_true(submit_response.contains("\"ok\":true"))
  assert_eq(fixture.draft.val, "")
  let report = @shell.paint_report()
  assert_true(report.contains("shell_enter:ui_action:input"))
  assert_true(report.contains("shell_exit:ui_action:submit"))
}

///|
test "debug wait_for is a nonblocking semantic matcher" {
  let fixture = semantic_fixture()
  let before = @shell.handle_debug_command(
    "{\"cmd\":\"wait_for\",\"test_id\":\"composer\",\"text\":\"hello\"}",
  )
  assert_true(before.contains("\"matched\":false"))
  ignore(
    @shell.handle_debug_command(
      "{\"cmd\":\"ui_input\",\"test_id\":\"composer\",\"text\":\"hello\"}",
    ),
  )
  let after = @shell.handle_debug_command(
    "{\"cmd\":\"wait_for\",\"test_id\":\"composer\",\"text\":\"hello\"}",
  )
  assert_true(after.contains("\"matched\":true"))
  assert_true(after.contains("\"test_id\":\"composer\""))
  ignore(fixture)
}

///|
test "debug settle follows dirty consumption without observation side effects" {
  let fixture = semantic_fixture()
  ignore(fixture)
  let dirty_response = @shell.handle_debug_command("{\"cmd\":\"settle\"}")
  assert_true(dirty_response.contains("\"settled\":false"))
  assert_true(dirty_response.contains("\"dirty\":true"))
  let pulled = @shell.semantic_ops_json()
  let unacked_response = @shell.handle_debug_command("{\"cmd\":\"settle\"}")
  assert_true(unacked_response.contains("\"settled\":false"))
  assert_true(unacked_response.contains("\"dirty\":false"))
  assert_true(unacked_response.contains("\"pending_output\":1"))
  @shell.draw_ack(semantic_output_seq(pulled))
  let settled_response = @shell.handle_debug_command("{\"cmd\":\"settle\"}")
  assert_true(settled_response.contains("\"settled\":true"))
  assert_true(settled_response.contains("\"dirty\":false"))
  assert_true(settled_response.contains("\"pending_output\":0"))
}

///|
test "debug reports registered state and platform facts" {
  let fixture = semantic_fixture()
  ignore(fixture)
  @shell.register_state_provider(fn() { "{\"demo\":\"fixture\",\"count\":1}" })
  @shell.set_platform_info("{\"os\":\"test\",\"backend\":\"semantic\"}")
  let state = @shell.handle_debug_command("{\"cmd\":\"state\"}")
  assert_true(state.contains("\"demo\":\"fixture\""))
  let platform = @shell.handle_debug_command("{\"cmd\":\"platform\"}")
  assert_true(platform.contains("\"os\":\"test\""))
  assert_true(platform.contains("\"backend\":\"semantic\""))
}

///|
test "debug trace records and replays input intent" {
  let fixture = semantic_fixture()
  ignore(@shell.handle_debug_command("{\"cmd\":\"trace_start\"}"))
  ignore(
    @shell.handle_debug_command(
      "{\"cmd\":\"ui_input\",\"test_id\":\"composer\",\"text\":\"traced\"}",
    ),
  )
  ignore(
    @shell.handle_debug_command(
      "{\"cmd\":\"ui_hover\",\"test_id\":\"composer\",\"hovered\":true}",
    ),
  )
  ignore(
    @shell.handle_debug_command(
      "{\"cmd\":\"ui_scroll\",\"test_id\":\"composer\",\"offset\":7.25}",
    ),
  )
  let stopped = @shell.handle_debug_command("{\"cmd\":\"trace_stop\"}")
  assert_true(stopped.contains("\"ok\":true"))
  assert_true(stopped.contains("ui_input"))
  assert_true(stopped.contains("\"request\""))
  assert_true(stopped.contains("\"ok\":true"))
  fixture.draft.val = ""
  fixture.hovers.val = []
  fixture.scroll_positions.val = []
  let replayed = @shell.handle_debug_command("{\"cmd\":\"trace_replay\"}")
  assert_true(replayed.contains("\"replayed\":3"))
  assert_eq(fixture.draft.val, "traced")
  assert_eq(fixture.hovers.val, [true])
  assert_eq(fixture.scroll_positions.val, [7.25])
  fixture.draft.val = ""
  let saved_replay = @shell.handle_debug_command(
    "{\"cmd\":\"trace_replay\",\"events\":[{\"cmd\":\"ui_input\",\"request\":{\"cmd\":\"ui_input\",\"test_id\":\"composer\",\"text\":\"persisted\"}}]}",
  )
  assert_true(saved_replay.contains("\"replayed\":1"))
  assert_eq(fixture.draft.val, "persisted")
  let mismatched_replay = @shell.handle_debug_command(
    "{\"cmd\":\"trace_replay\",\"events\":[{\"cmd\":\"ui_input\",\"request\":{\"cmd\":\"key\",\"key\":\"escape\"}}]}",
  )
  assert_true(mismatched_replay.contains("\"replayed\":0"))
  assert_true(mismatched_replay.contains("\"failed\":1"))
  assert_eq(fixture.keys.val, [])
  fixture.draft.val = ""
  let malformed_replay = @shell.handle_debug_command(
    "{\"cmd\":\"trace_replay\",\"events\":{}}",
  )
  assert_true(malformed_replay.contains("\"replayed\":0"))
  assert_eq(fixture.draft.val, "")
}

///|
test "debug responses carry command sequence and client request id" {
  let first = @shell.handle_debug_command(
    "{\"cmd\":\"ping\",\"request_id\":\"corr-1\"}",
  )
  assert_true(first.contains("\"command_seq\""))
  assert_true(first.contains("\"request_id\":\"corr-1\""))
  let second = @shell.handle_debug_command(
    "{\"cmd\":\"ping\",\"request_id\":\"corr-2\"}",
  )
  assert_true(second.contains("\"request_id\":\"corr-2\""))
}

///|
test "debug layout exposes semantic geometry projection" {
  let fixture = semantic_fixture()
  ignore(fixture)
  let response = @shell.handle_debug_command(
    "{\"cmd\":\"layout\",\"width\":320,\"height\":480}",
  )
  assert_true(response.contains("\"ok\":true"))
  assert_true(response.contains("\"kind\":\"text-input\""))
  assert_true(response.contains("\"test_id\":\"composer\""))
  assert_true(response.contains("\"w\":320"))
  assert_true(response.contains("\"viewport\":{\"width\":320,\"height\":480}"))
  assert_true(response.contains("host_when_linked_or_stub_in_headless_tests"))
}

///|
test "debug native layout host fact is exposed with explicit staleness" {
  let response = @shell.handle_debug_command(
    "{\"cmd\":\"host_native_layout\",\"coordinate_space\":\"root_view_logical_points\",\"revision\":2,\"frames\":[{\"test_id\":\"composer\",\"x\":1.0,\"y\":2.0,\"w\":3.0,\"h\":4.0}]}",
  )
  assert_true(response.contains("\"ok\":true"))
  assert_true(
    response.contains("\"coordinate_space\":\"root_view_logical_points\""),
  )
  assert_true(response.contains("\"revision\":2"))
  assert_true(response.contains("preference_revision_reported"))
  assert_true(response.contains("\"test_id\":\"composer\""))
}

///|
test "ui_tree supports test id scoping and depth limits" {
  let fixture = semantic_fixture()
  ignore(fixture)
  let full = @shell.handle_debug_command("{\"cmd\":\"ui_tree\"}")
  assert_true(full.contains("composer"))
  let scoped = @shell.handle_debug_command(
    "{\"cmd\":\"ui_tree\",\"test_id\":\"composer\"}",
  )
  assert_true(scoped.contains("\"ok\":true"))
  assert_true(scoped.contains("composer"))
  let missing = @shell.handle_debug_command(
    "{\"cmd\":\"ui_tree\",\"test_id\":\"absent\"}",
  )
  assert_true(missing.contains("\"tree\":[]"))
  let shallow = @shell.handle_debug_command("{\"cmd\":\"ui_tree\",\"depth\":0}")
  assert_true(shallow.contains("\"ok\":true"))
}

///|
test "ui_diff answers what changed since the previous diff query" {
  let fixture = semantic_fixture()
  let first = @shell.handle_debug_command("{\"cmd\":\"ui_diff\"}")
  assert_true(first.contains("\"ok\":true"))
  // First diff after registration: everything is newly added.
  assert_true(first.contains("\"change\":\"added\""))
  // No intervening action: the next diff is empty.
  let quiet = @shell.handle_debug_command("{\"cmd\":\"ui_diff\"}")
  assert_true(quiet.contains("\"changes\":[]"))
  // Type into the composer: exactly the input text change surfaces.
  let initial = @shell.semantic_ops_json()
  @shell.draw_ack(semantic_output_seq(initial))
  let input_id = event_id_from_json(initial, "input")
  @shell.semantic_event(input_id, "draft text")
  let pulled = @shell.semantic_ops_json()
  @shell.draw_ack(semantic_output_seq(pulled))
  assert_true(fixture.draft.val == "draft text")
  let changed = @shell.handle_debug_command("{\"cmd\":\"ui_diff\"}")
  assert_true(changed.contains("\"change\":\"modified\""))
  assert_true(changed.contains("draft text"))
  assert_false(changed.contains("\"change\":\"added\""))
}

///|
priv struct ObservedViewportShellApp {
  canvas : @core.CanvasApp[Double, SemanticTestMsg]
}

///|
impl @shell.ShellApp for ObservedViewportShellApp with fn tap(_self, _x, _y) {

}

///|
impl @shell.ShellApp for ObservedViewportShellApp with fn wheel(_self, _x, _y, _dx, _dy) {

}

///|
impl @shell.ShellApp for ObservedViewportShellApp with fn pointer_move(_self, _x, _y) {
  false
}

///|
impl @shell.ShellApp for ObservedViewportShellApp with fn input(_self, _text) {

}

///|
impl @shell.ShellApp for ObservedViewportShellApp with fn submit(_self) {

}

///|
impl @shell.ShellApp for ObservedViewportShellApp with fn key(_self, _name) {

}

///|
impl @shell.ShellApp for ObservedViewportShellApp with fn input_focused(_self) {

}

///|
impl @shell.ShellApp for ObservedViewportShellApp with fn render(
  self,
  width,
  height,
  measure,
) {
  @shell.render_canvas_frame(self.canvas, width, height, measure)
}

///|
test "debug canvas frame observation does not apply viewport facts" {
  let shell_app = ObservedViewportShellApp::{
    canvas: @core.CanvasApp::new(
      80.0,
      fn(msg, model) {
        match msg {
          SemanticTestMsg::ViewportChanged(height) => height
          _ => model
        }
      },
      fn(_model) {
        let row : @core.Node[SemanticTestMsg] = @core.text("row")
        [
          @core.scroll(
            row,
            key="observed.list",
            props=[
              @core.Height(@core.Size::Fill),
              @core.Width(@core.Size::Fill),
            ],
          ).on_viewport(fn(height) { SemanticTestMsg::ViewportChanged(height) }),
        ]
      },
    ),
  }
  @shell.register(shell_app)
  ignore(@shell.handle_frame(400.0, 700.0))
  shell_app.canvas.dispatch(SemanticTestMsg::ViewportChanged(657.0))
  let response = @shell.handle_debug_command("{\"cmd\":\"frame\"}")
  assert_true(response.contains("\"ok\":true"))
  assert_eq(shell_app.canvas.get_model(), 657.0)
  assert_false(shell_app.canvas.drain_viewport_events())
}
