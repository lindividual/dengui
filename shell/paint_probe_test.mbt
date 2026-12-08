///|
/// Linux/headless verification of the platform-independent repaint
/// contract. This does not claim pixels appeared; it proves the ordering
/// and consumption semantics every backend must preserve before pixels
/// can be honestly validated platform-side.
priv struct FakeApp {
  mut submitted : Bool
}

///|
fn fake_text(submitted : Bool) -> String {
  if submitted {
    "BURST12345"
  } else {
    "idle"
  }
}

///|
fn fake_frame(submitted : Bool) -> @core.Frame {
  {
    commands: [
      @core.DrawCmd::TextCmd(
        x=0.0,
        y=0.0,
        text=fake_text(submitted),
        size=15.0,
        bold=false,
        color=0xff000000U,
        max_w=300.0,
      ),
    ],
    input: None,
  }
}

///|
impl @shell.ShellApp for FakeApp with fn tap(_self, _x, _y) {

}

///|
impl @shell.ShellApp for FakeApp with fn wheel(_self, _x, _y, _dx, _dy) {

}

///|
impl @shell.ShellApp for FakeApp with fn pointer_move(_self, _x, _y) {
  false
}

///|
impl @shell.ShellApp for FakeApp with fn input(_self, _text) {

}

///|
impl @shell.ShellApp for FakeApp with fn submit(self) {
  self.submitted = true
}

///|
impl @shell.ShellApp for FakeApp with fn key(_self, _name) {

}

///|
impl @shell.ShellApp for FakeApp with fn input_focused(_self) {

}

///|
impl @shell.ShellApp for FakeApp with fn render(self, _w, _h, _measure) {
  fake_frame(self.submitted)
}

///|
fn must_pos(haystack : String, needle : String) -> Int32 raise {
  guard haystack.find(needle) is Some(i) else {
    fail("missing " + needle + " in " + haystack)
  }
  i
}

///|
fn output_seq(text : String) -> Int64 raise {
  let parsed = @json.parse(text) catch { _ => fail("bad output json") }
  guard parsed is Object(obj) else { fail("output is not an object") }
  match obj.get("seq") {
    Some(Number(n, ..)) => n.to_int64()
    _ => fail("missing numeric output seq")
  }
}

///|
test "paint probe records submit-to-frame ordering and dirty consumption" {
  @shell.reset_paint_probe()
  let app = FakeApp::{ submitted: false, }
  @shell.register(app)

  // Initial consumption establishes the clean baseline: dirty false,
  // frame sequence allocated only by real pulls.
  let initial = @shell.handle_frame(520.0, 680.0)
  let initial_seq = output_seq(initial)
  assert_true(initial_seq > 0L)
  assert_eq(@shell.is_dirty(), 0)
  @shell.draw_ack(initial_seq)
  // Measurement starts after the clean baseline. Resetting the probe does
  // not reset dirty state; it only resets observability counters/history.
  @shell.reset_paint_probe()

  // Submit is acknowledged synchronously; the model mutation marks dirty.
  @shell.handle_submit()
  assert_eq(@shell.is_dirty(), 1)

  // A debug frame query may observe the would-be display list, but it is
  // not consumption: dirty remains set and its frame sequence is zero.
  let observed = @shell.render_frame_cached()
  assert_true(observed.contains("BURST12345"))
  assert_true(observed.contains("\"seq\":0"))
  assert_eq(@shell.is_dirty(), 1)

  // The backend's real pull consumes dirty exactly once and produces the
  // next sequenced display list containing the submitted text.
  let pulled = @shell.handle_frame(520.0, 680.0)
  let pulled_seq = output_seq(pulled)
  assert_true(pulled.contains("BURST12345"))
  assert_true(pulled_seq > initial_seq)
  assert_eq(@shell.is_dirty(), 0)
  @shell.draw_ack(pulled_seq)

  let report = @shell.paint_report()
  let enter = must_pos(report, "shell_enter:submit")
  let dirty = must_pos(report, "\"kind\":\"dirty\"")
  let exit = must_pos(report, "shell_exit:submit")
  let pull_begin = must_pos(report, "frame_pull_begin")
  let pull_end = must_pos(report, "frame_pull_end")
  let ack = must_pos(report, "draw_ack")
  assert_true(enter < dirty)
  assert_true(dirty < exit)
  assert_true(exit < pull_begin)
  assert_true(pull_begin < pull_end)
  assert_true(pull_end < ack)

  // Repeated invalidations while already dirty are requests, not extra
  // required frames: exactly one new Dirty transition and one later pull.
  @shell.invalidate()
  @shell.invalidate()
  assert_eq(@shell.is_dirty(), 1)
  let second = @shell.handle_frame(520.0, 680.0)
  @shell.draw_ack(output_seq(second))
  assert_eq(@shell.is_dirty(), 0)
  let final_report = @shell.paint_report()
  assert_true(final_report.contains("\"invalidationRequests\":3"))
  assert_true(final_report.contains("\"dirtyMarks\":2"))
  assert_true(final_report.contains("\"framePulls\":2"))
  assert_true(final_report.contains("\"drawAcks\":2"))
  assert_true(final_report.contains("\"performance\""))
  assert_true(final_report.contains("\"frame_pull_duration\""))
  assert_true(final_report.contains("\"output_ack_latency\""))
  assert_true(final_report.contains("\"payload_bytes\""))
  assert_true(final_report.contains("\"output_items\""))
  assert_true(final_report.contains("\"t_ns\""))

  let parsed_report = @json.parse(final_report) catch {
    _ => fail("paint report is not valid json")
  }
  guard parsed_report is Object(report_obj) else {
    fail("paint report is not an object")
  }
  guard report_obj.get("performance") is Some(Object(performance)) else {
    fail("paint report missing performance object")
  }
  guard performance.get("frame_pull_duration") is Some(Object(pull_stats)) else {
    fail("performance missing frame pull stats")
  }
  match pull_stats.get("count") {
    Some(Number(count, ..)) => assert_true(count >= 2.0)
    _ => fail("frame pull stats missing numeric count")
  }
  guard performance.get("last_frame") is Some(Object(last_frame)) else {
    fail("performance missing last frame")
  }
  match last_frame.get("payload_bytes") {
    Some(Number(bytes, ..)) => assert_true(bytes > 0.0)
    _ => fail("last frame missing numeric payload bytes")
  }
  match last_frame.get("output_items") {
    Some(Number(items, ..)) => assert_eq(items.to_int(), 1)
    _ => fail("last frame missing numeric output items")
  }

  let perf = @shell.handle_debug_command("{\"cmd\":\"perf\"}")
  assert_true(perf.contains("\"ok\":true"))
  assert_true(perf.contains("\"frame_pull_duration\""))
  assert_true(perf.contains("\"output_ack_latency\""))
  assert_true(!perf.contains("\"events\""))
}
