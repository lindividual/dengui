///|
using @lib {
  type AgentClient,
  connect_agent,
  free_port,
  launch_android_demo,
  stop_android_demo,
  require,
  field,
  bool_field,
  num_field,
  run_capture,
  run_ok,
  parse_wm_size,
}

///|
fn one_value(matches : @argparse.Matches, name : String) -> String {
  match matches.values.get(name) {
    Some(values) if values.length() > 0 => values[0]
    _ => ""
  }
}

///|
fn stats_json(perf : Json, name : String) -> Json {
  field(field(perf, "performance"), name)
}

///|
fn stats_mean(stats : Json) -> Double {
  num_field(stats, "mean_ms")
}

///|
fn stats_p95(stats : Json) -> Double {
  num_field(stats, "p95_ms")
}

///|
fn perf_summary(perf : Json) -> Json {
  let counters = field(perf, "counters")
  let pull = stats_json(perf, "frame_pull_duration")
  let ack = stats_json(perf, "output_ack_latency")
  {
    "invalidation_requests": num_field(counters, "invalidationRequests"),
    "dirty_marks": num_field(counters, "dirtyMarks"),
    "frame_pulls": num_field(counters, "framePulls"),
    "draw_acks": num_field(counters, "drawAcks"),
    "pending_outputs": num_field(counters, "pendingOutputs"),
    "frame_pull_mean_ms": stats_mean(pull),
    "frame_pull_p95_ms": stats_p95(pull),
    "output_ack_mean_ms": stats_mean(ack),
    "output_ack_p95_ms": stats_p95(ack),
    "payload_bytes_max": num_field(
      field(field(perf, "performance"), "payload_bytes"),
      "max",
    ),
    "output_items_max": num_field(
      field(field(perf, "performance"), "output_items"),
      "max",
    ),
  }
}

///|
fn split_owned(text : String, separator : String) -> Array[String] {
  let parts = []
  for part in text.split(separator) {
    parts.push(part.trim().to_owned())
  }
  parts
}

///|
fn gfx_metric(text : String, label : String) -> Double raise {
  for raw_line in text.split("\n") {
    let line = raw_line.trim().to_owned()
    if line.has_prefix(label) {
      let sections = split_owned(line, ":")
      if sections.length() > 1 {
        for token in sections[1].split(" ") {
          let trimmed = token.trim().to_owned()
          if trimmed != "" {
            return @string.parse_int(trimmed).to_double()
          }
        }
      }
    }
  }
  0.0
}

///|
fn gfx_summary(text : String) -> Json raise {
  let rendered = gfx_metric(text, "Total frames rendered")
  let janky = gfx_metric(text, "Janky frames")
  {
    "frames_rendered": rendered,
    "janky_frames": janky,
    "janky_percent": if rendered > 0.0 {
      janky * 100.0 / rendered
    } else {
      0.0
    },
    "slow_ui_thread": gfx_metric(text, "Number Slow UI thread"),
    "frame_deadline_missed": gfx_metric(text, "Number Frame deadline missed"),
  }
}

///|
fn require_complete_perf(perf : Json, context : String) -> Unit raise {
  let dropped = num_field(field(perf, "counters"), "droppedPaintEvents")
  require(
    dropped == 0.0,
    "paint event history truncated during \{context}; rerun with fewer swipes rather than comparing cumulative counters with partial latency statistics",
  )
}

///|
async fn scroll_event_count(client : AgentClient) -> Double {
  let state = field(client.cmd({ "cmd": "state" }), "state")
  num_field(state, "scroll_events")
}

///|
/// Wait until the platform scroller has been quiet for consecutive polls.
/// `wait_settle` only covers framework output ordering; a native fling can
/// still be between scroll updates then. Return the final event count and the
/// elapsed time at which the last count change was observed, so late fling
/// events cannot fall outside the measured window.
async fn wait_scroll_quiet(
  client : AgentClient,
  stream_started : Int64,
) -> (Double, Double) {
  let deadline = @async.now() + 4000L
  let mut last_events = -1.0
  let mut stable_polls = 0
  let mut last_change = @async.now()
  while @async.now() < deadline {
    let events = scroll_event_count(client)
    let now = @async.now()
    if events == last_events {
      stable_polls = stable_polls + 1
    } else {
      stable_polls = 0
      last_events = events
      last_change = now
    }
    if stable_polls >= 2 {
      return (events, (last_change - stream_started).to_double())
    }
    @async.sleep(75)
  }
  fail("native scroll events did not become quiet")
}

///|
async fn wait_or_fail(client : AgentClient, context : String) -> Unit {
  let settled = client.cmd({
    "cmd": "wait_settle",
    "timeout_ms": 3000,
    "interval_ms": 2,
  })
  require(
    bool_field(settled, "settled"),
    "virtualprobe did not settle during \{context}: \{settled.stringify()}",
  )
}

///|
/// Measure scroll event frequency and output cost separately for typed
/// baseline intents and a real Android swipe stream. This is measurement
/// infrastructure: it does not decide policy by itself, but gives comparable
/// event/frame/ack data before and after scheduler changes.
async fn main {
  let command = @argparse.Command(
    "scroll-probe",
    options=[
      @argparse.OptionArg("port", long="port"),
      @argparse.OptionArg("swipes", long="swipes", default_values=["2"]),
    ],
    about="Measure Android virtualprobe scroll event frequency and output cost",
    arg_required_else_help=true,
  )
  let matches = command.parse()
  let port_text = one_value(matches, "port")
  let root = @env.current_dir().unwrap_or(".")
  require(
    @fs.exists(root + "/core") && @fs.exists(root + "/hosts"),
    "run from the dengui repository root",
  )
  let port = if port_text == "" { 0 } else { @string.parse_int(port_text) }
  let actual_port = if port == 0 { free_port() } else { port }
  let swipes = @string.parse_int(one_value(matches, "swipes"))
  require(swipes > 0, "--swipes must be positive")
  let adb = launch_android_demo(root, "virtualprobe", actual_port)
  defer @async.protect_from_cancel(() => stop_android_demo(adb, root))
  let client : AgentClient = connect_agent(actual_port)
  defer client.close()
  wait_or_fail(client, "initial launch")

  // Warm the Compose/runtime rendering path before resetting gfxinfo. Without
  // this, first-use shader/layout costs are misattributed to the scroll stream.
  let (width, height) = parse_wm_size(
    run_capture(adb, ["shell", "wm", "size"], root),
  )
  // wm size can describe the unrotated panel on some devices. Using the
  // smaller dimension for both axes keeps the gesture inside the visible
  // screen in either orientation. The upper endpoint stays near the middle:
  // on narrow/high-density devices extent/5 can still be inside the probe
  // header in physical pixels, so reverse swipes would miss the list.
  let extent = if width < height { width } else { height }
  let x = extent / 2
  let start_y = extent * 4 / 5
  let end_y = extent * 2 / 5
  for _ in 0..<2 {
    run_ok(
      adb,
      [
        "shell",
        "input",
        "swipe",
        x.to_string(),
        start_y.to_string(),
        x.to_string(),
        end_y.to_string(),
        "300",
      ],
      root,
    )
  }
  wait_or_fail(client, "warmup scroll")
  // Extra reverse swipes deliberately overshoot the top edge; edge clamping
  // makes that safe and leaves the platform scroller near zero before measurement.
  for _ in 0..<4 {
    run_ok(
      adb,
      [
        "shell",
        "input",
        "swipe",
        x.to_string(),
        end_y.to_string(),
        x.to_string(),
        start_y.to_string(),
        "300",
      ],
      root,
    )
  }
  wait_or_fail(client, "warmup return")
  // Native fling animation can outlive framework dirty/output settling. Give
  // the platform scroller a quiet period so the baseline is not charged for it.
  @async.sleep(500)
  let warmup_state = field(client.cmd({ "cmd": "state" }), "state")
  require(
    num_field(warmup_state, "scroll_offset") <= 1.0,
    "warmup did not return the platform scroller to the top: \{warmup_state.stringify()}",
  )

  // Separated typed scroll intents establish the no-contention baseline.
  // Small offsets avoid row-window turnover, isolating the readback/update cost.
  client.cmd({ "cmd": "paint_reset" }) |> ignore
  for index in 1..<=5 {
    client.cmd({ "cmd": "ui_scroll", "test_id": "probe.list", "offset": index })
    |> ignore
    wait_or_fail(client, "typed baseline")
  }
  let baseline_perf = field(client.cmd({ "cmd": "perf" }), "perf")
  require_complete_perf(baseline_perf, "typed baseline")

  let before_state = field(client.cmd({ "cmd": "state" }), "state")
  let before_events = num_field(before_state, "scroll_events")
  client.cmd({ "cmd": "paint_reset" }) |> ignore
  run_ok(
    adb,
    ["shell", "dumpsys", "gfxinfo", "ai.dengui.compose", "reset"],
    root,
  )
  let started = @async.now()
  for _ in 0..<swipes {
    run_ok(
      adb,
      [
        "shell",
        "input",
        "swipe",
        x.to_string(),
        start_y.to_string(),
        x.to_string(),
        end_y.to_string(),
        "300",
      ],
      root,
    )
  }
  let input_wall_ms = (@async.now() - started).to_double()
  wait_or_fail(client, "native swipe stream")
  let (quiet_event_count, scroll_stream_ms) = wait_scroll_quiet(client, started)
  let total_wall_ms = (@async.now() - started).to_double()
  let native_perf = field(client.cmd({ "cmd": "perf" }), "perf")
  require_complete_perf(native_perf, "native swipe stream")
  let native_gfx = gfx_summary(
    run_capture(adb, ["shell", "dumpsys", "gfxinfo", "ai.dengui.compose"], root),
  )
  let after_state = field(client.cmd({ "cmd": "state" }), "state")
  let event_count = num_field(after_state, "scroll_events") - before_events
  require(
    num_field(after_state, "scroll_events") == quiet_event_count,
    "scroll events continued after the quiet window closed",
  )
  require(
    event_count > 0.0,
    "native swipes produced no scroll events; refusing to publish a missed-input measurement",
  )
  require(
    num_field(after_state, "scroll_offset") > 0.0,
    "native swipes did not move the scroller; refusing to publish a missed-input measurement",
  )
  let counters = field(native_perf, "counters")
  let frame_pulls = num_field(counters, "framePulls")
  // adb input time excludes the fling tail, while the quiet-window poll
  // records when the last count change was observed. Use that active stream
  // window rather than either the injection window or the settle/quiet tail.
  let events_per_second = if scroll_stream_ms > 0.0 {
    event_count / (scroll_stream_ms / 1000.0)
  } else {
    0.0
  }
  let frames_per_event = if event_count > 0.0 {
    frame_pulls / event_count
  } else {
    0.0
  }
  let native_ack_p95 = stats_p95(stats_json(native_perf, "output_ack_latency"))
  let baseline_ack_p95 = stats_p95(
    stats_json(baseline_perf, "output_ack_latency"),
  )
  let report : Json = {
    "type": "dengui_scroll_probe",
    "version": 1,
    "target": "android-compose",
    "swipes": swipes,
    "input_wall_ms": input_wall_ms,
    "scroll_stream_ms": scroll_stream_ms,
    "total_wall_ms": total_wall_ms,
    "scroll_events": event_count,
    "scroll_events_per_second": events_per_second,
    "frames_per_scroll_event": frames_per_event,
    "scroll_offset": num_field(after_state, "scroll_offset"),
    "baseline": perf_summary(baseline_perf),
    "native": perf_summary(native_perf),
    "native_gfx": native_gfx,
    "ack_p95_ratio_to_baseline": if baseline_ack_p95 > 0.0 {
      native_ack_p95 / baseline_ack_p95
    } else {
      0.0
    },
    // Coarse decision aid, not a hard failure. Ack latency is only a queueing
    // signal; event coalescing is justified when the platform also misses a
    // substantial fraction of frame deadlines. Controlled warm emulator runs
    // currently stay below this threshold at roughly 50 end-to-end events/s.
    "coalescing_indicated": frames_per_event > 0.8 &&
    num_field(native_gfx, "janky_percent") > 20.0,
  }
  println(report.stringify())
  stop_android_demo(adb, root)
}
