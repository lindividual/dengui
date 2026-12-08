///|
/// Paint probe: the platform-independent part of repaint observability.
///
/// The contract this records is deliberately narrower than "pixels were
/// visible":
///   shell event acknowledged → model invalidated → output pulled →
///   backend output acknowledgement.
/// Canvas output is a display-list frame; semantic output is an op batch.
/// The first facts are identical on every backend. The last one is reported
/// by the backend; on a raster host it means `draw` executed, and on a
/// semantic host it means the mirror batch applied. Neither is a
/// compositor-visible pixel proof. Real pixel proof remains platform
/// validation (window capture / ScreenCaptureKit).
///
/// Events carry epoch milliseconds for compatibility plus monotonic
/// nanoseconds for measurement. Sequence is the correctness ordering;
/// nanoseconds are the performance timeline.
extern "C" fn paint_clock_ns() -> Int64 = "deng_paint_clock_ns"

///|
priv enum PaintEventKind {
  ShellEnter(String)
  ShellExit(String)
  Dirty
  FramePullBegin
  FramePullEnd
  DrawAck(String)
  Mark(String)
}

///|
priv struct PaintEvent {
  seq : Int64
  at_ms : Int64
  at_ns : Int64
  kind : PaintEventKind
  frame_seq : Int64
  payload_bytes : Int32
  output_items : Int32
}

///|
/// One output commit pulled by a backend and not yet acknowledged. `seq`
/// is process-wide across canvas frames and semantic op batches; that is
/// what lets one FFI acknowledgement participate in one ordering domain.
priv struct PendingOutput {
  seq : Int64
  pulled_at_ms : Int64
}

///|
priv struct PaintProbe {
  mut next_event_seq : Int64
  mut frame_seq : Int64
  mut invalidation_requests : Int64
  mut view_generation : Int64
  mut dirty_marks : Int64
  mut frame_pulls : Int64
  mut draw_acks : Int64
  mut duplicate_draw_acks : Int64
  mut unknown_draw_acks : Int64
  mut dropped_events : Int64
  mut last_ack_seq : Int64
  mut last_ack_stage : String
  pending_outputs : Array[PendingOutput]
  acknowledged_outputs : Array[Int64]
  mut events : Array[PaintEvent]
}

///|
let paint_probe : PaintProbe = {
  next_event_seq: 0L,
  frame_seq: 0L,
  invalidation_requests: 0L,
  view_generation: 0L,
  dirty_marks: 0L,
  frame_pulls: 0L,
  draw_acks: 0L,
  duplicate_draw_acks: 0L,
  unknown_draw_acks: 0L,
  dropped_events: 0L,
  last_ack_seq: 0L,
  last_ack_stage: "none",
  pending_outputs: [],
  acknowledged_outputs: [],
  events: [],
}

///|
fn paint_now() -> Int64 {
  @async.now()
}

///|
/// UTF-8 wire size without allocating an encoded copy. MoonBit strings are
/// UTF-16; surrogate pairs contribute four UTF-8 bytes total (two per unit
/// in this loop), while other BMP code units contribute three.
fn utf8_byte_len(s : String) -> Int32 {
  let mut len = 0
  for i in 0..<s.length() {
    let code = s.unsafe_get(i).to_int()
    if code < 0x80 {
      len = len + 1
    } else if code < 0x800 {
      len = len + 2
    } else if code >= 0xD800 && code <= 0xDFFF {
      len = len + 2
    } else {
      len = len + 3
    }
  }
  len
}

///|
fn record_paint_event(
  kind : PaintEventKind,
  frame_seq~ : Int64 = 0L,
  payload_bytes~ : Int32 = 0,
  output_items~ : Int32 = 0,
  at_ns_override~ : Int64 = -1L,
) -> Unit {
  paint_probe.next_event_seq = paint_probe.next_event_seq + 1L
  // Keep a bounded recent history. Dropping half at a time preserves order
  // and avoids making repaint instrumentation a quadratic-memory leak.
  if paint_probe.events.length() >= 512 {
    let kept : Array[PaintEvent] = []
    for i in 256..<paint_probe.events.length() {
      kept.push(paint_probe.events[i])
    }
    paint_probe.dropped_events = paint_probe.dropped_events + 256L
    paint_probe.events = kept
  }
  let at_ns = if at_ns_override >= 0L {
    at_ns_override
  } else {
    paint_clock_ns()
  }
  paint_probe.events.push({
    seq: paint_probe.next_event_seq,
    at_ms: paint_now(),
    at_ns,
    kind,
    frame_seq,
    payload_bytes,
    output_items,
  })
}

///|
fn note_shell_enter(name : String) -> Unit {
  record_paint_event(PaintEventKind::ShellEnter(name))
}

///|
fn note_shell_exit(name : String) -> Unit {
  record_paint_event(PaintEventKind::ShellExit(name))
}

///|
/// Every invalidation request is counted; a Dirty event is recorded only
/// for the false→true transition. Repeated invalidations while already
/// dirty are coalesced by the repaint contract and must not look like
/// multiple required frame pulls.
fn note_invalidate(was_dirty : Bool) -> Unit {
  paint_probe.invalidation_requests = paint_probe.invalidation_requests + 1L
  // Unlike observability counters, this generation never resets. Automation
  // snapshots use it as their correctness key; resetting it could make a
  // stale cache entry look current after a probe reset.
  paint_probe.view_generation = paint_probe.view_generation + 1L
  if !was_dirty {
    paint_probe.dirty_marks = paint_probe.dirty_marks + 1L
    record_paint_event(PaintEventKind::Dirty)
  }
}

///|
/// Allocate the output sequence at pull begin. Canvas display-list frames
/// and semantic op batches share this process-wide sequence, so every real
/// backend acknowledgement names exactly one output commit. The sequence is
/// monotonic for the process lifetime; resetting observability counters must
/// never make two live commits share the same correlation id.
fn note_frame_pull_begin() -> Int64 {
  paint_probe.frame_pulls = paint_probe.frame_pulls + 1L
  paint_probe.frame_seq = paint_probe.frame_seq + 1L
  let seq = paint_probe.frame_seq
  paint_probe.pending_outputs.push({ seq, pulled_at_ms: paint_now(), })
  record_paint_event(PaintEventKind::FramePullBegin, frame_seq=seq)
  seq
}

///|
fn note_frame_pull_end(
  frame_seq : Int64,
  payload~ : String,
  output_items~ : Int32,
) -> Unit {
  // Capture the framework-output boundary before measuring payload size. The
  // byte count is observability metadata and must not inflate the measured
  // pull duration itself.
  let end_ns = paint_clock_ns()
  let payload_bytes = utf8_byte_len(payload)
  record_paint_event(
    PaintEventKind::FramePullEnd,
    frame_seq~,
    payload_bytes~,
    output_items~,
    at_ns_override=end_ns,
  )
}

///|
/// Backends call this after executing the command list for a frame. It is
/// public because platform shells own pixels; the framework owns only the
/// contract and its timestamps. Duplicate acknowledgements are kept: the
/// first one for a frame is the latency boundary, later ones expose extra
/// or partial redraws rather than being silently hidden.
pub fn output_ack(frame_seq : Int64, stage : String) -> Unit {
  let mut remove_index = -1
  for i, pending in paint_probe.pending_outputs {
    if pending.seq == frame_seq && remove_index < 0 {
      remove_index = i
    }
  }
  if remove_index >= 0 {
    ignore(paint_probe.pending_outputs.remove(remove_index))
    paint_probe.draw_acks = paint_probe.draw_acks + 1L
    paint_probe.acknowledged_outputs.push(frame_seq)
    // A bounded acknowledgement history lets repeated canvas redraws remain
    // visible as duplicates without being misclassified as protocol errors.
    if paint_probe.acknowledged_outputs.length() > 128 {
      ignore(paint_probe.acknowledged_outputs.remove(0))
    }
  } else {
    let mut already_acknowledged = false
    for acknowledged in paint_probe.acknowledged_outputs {
      if acknowledged == frame_seq {
        already_acknowledged = true
      }
    }
    if already_acknowledged {
      paint_probe.duplicate_draw_acks = paint_probe.duplicate_draw_acks + 1L
    } else {
      // Unknown acknowledgements are visible rather than silently satisfying
      // settle: a host acknowledged a batch this runtime does not know about.
      paint_probe.unknown_draw_acks = paint_probe.unknown_draw_acks + 1L
    }
  }
  paint_probe.last_ack_seq = frame_seq
  paint_probe.last_ack_stage = stage
  record_paint_event(PaintEventKind::DrawAck(stage), frame_seq~)
}

///|
/// Compatibility entry for older hosts. New hosts should name the precise
/// stage they can truthfully report.
pub fn draw_ack(frame_seq : Int64) -> Unit {
  output_ack(frame_seq, "backend_output")
}

///|
/// Numeric FFI-friendly stage entry: 1=mirror_applied, 2=raster_draw,
/// 3=presented. Zero/unknown values are explicit rather than silently upgraded.
pub fn output_ack_stage(frame_seq : Int64, stage : Int32) -> Unit {
  let name = match stage {
    1 => "mirror_applied"
    2 => "raster_draw"
    3 => "presented"
    _ => "unknown"
  }
  output_ack(frame_seq, name)
}

///|
fn pending_output_json(pending : PendingOutput) -> Json {
  Json::object({
    "seq": pending.seq.to_double(),
    "age_ms": (paint_now() - pending.pulled_at_ms).to_double(),
  })
}

///|
/// Machine-readable output pipeline status used by settle. `pulled` and
/// `acknowledged` are counters since the last probe reset; `seq` and the
/// pending list are live ordering state and are never reset underneath a
/// running shell.
fn output_status_json() -> Json {
  Json::object({
    "seq": paint_probe.frame_seq.to_double(),
    "pulled": paint_probe.frame_pulls.to_double(),
    "acknowledged": paint_probe.draw_acks.to_double(),
    "duplicate_acknowledged": paint_probe.duplicate_draw_acks.to_double(),
    "unknown_acknowledged": paint_probe.unknown_draw_acks.to_double(),
    "last_ack_seq": paint_probe.last_ack_seq.to_double(),
    "last_ack_stage": paint_probe.last_ack_stage,
    "pending": paint_probe.pending_outputs.length(),
    "pending_outputs": Json::array(
      paint_probe.pending_outputs.map(pending_output_json),
    ),
  })
}

///|
fn output_status_string() -> String {
  output_status_json().stringify()
}

///|
fn output_pending_count() -> Int32 {
  paint_probe.pending_outputs.length()
}

///|
fn output_latest_seq() -> Int64 {
  paint_probe.frame_seq
}

///|
/// App-owned semantic marker inside the framework-owned timeline. The
/// framework must not know what "user item appended" means; the app can
/// still place that fact at the exact micro-ordering point where its state
/// machine changed. Keep labels stable and low-cardinality.
pub fn paint_mark(label : String) -> Unit {
  record_paint_event(PaintEventKind::Mark(label))
}

///|
fn paint_kind_name(kind : PaintEventKind) -> String {
  match kind {
    ShellEnter(name) => "shell_enter:" + name
    ShellExit(name) => "shell_exit:" + name
    Dirty => "dirty"
    FramePullBegin => "frame_pull_begin"
    FramePullEnd => "frame_pull_end"
    DrawAck(stage) => "draw_ack:" + stage
    Mark(label) => "mark:" + label
  }
}

///|
fn paint_event_json(event : PaintEvent) -> Json {
  Json::object({
    "seq": event.seq.to_double(),
    "t": event.at_ms.to_double(),
    "t_ns": event.at_ns.to_double(),
    "kind": paint_kind_name(event.kind),
    "frame": event.frame_seq.to_double(),
    "payload_bytes": event.payload_bytes,
    "output_items": event.output_items,
  })
}

///|
fn lookup_frame_start(
  starts : Array[(Int64, Int64)],
  frame_seq : Int64,
) -> Int64? {
  let mut result : Int64? = None
  for pair in starts {
    if pair.0 == frame_seq {
      result = Some(pair.1)
    }
  }
  result
}

///|
fn int64_array_contains(values : Array[Int64], needle : Int64) -> Bool {
  for value in values {
    if value == needle {
      return true
    }
  }
  false
}

///|
fn percentile_ns(sorted : Array[Double], pct : Int32) -> Double {
  let n = sorted.length()
  let mut index = (n * pct + 99) / 100 - 1
  if index < 0 {
    index = 0
  }
  if index >= n {
    index = n - 1
  }
  sorted[index]
}

///|
/// Duration statistics in milliseconds. Input samples are nanoseconds so
/// agents do not need to know which platform clock produced the raw events.
fn duration_stats_json(samples : Array[Double]) -> Json {
  let count = samples.length()
  if count == 0 {
    return Json::object({ "count": 0 })
  }
  let sorted = samples.copy()
  sorted.sort()
  let mut total = 0.0
  for sample in samples {
    total = total + sample
  }
  Json::object({
    "count": count,
    "mean_ms": total / count.to_double() / 1000000.0,
    "p50_ms": percentile_ns(sorted, 50) / 1000000.0,
    "p95_ms": percentile_ns(sorted, 95) / 1000000.0,
    "max_ms": sorted[count - 1] / 1000000.0,
  })
}

///|
/// Derived frame health metrics. The detailed event tail remains available
/// from `paint_report`; this summary is the low-token interface agents should
/// poll during performance investigations.
fn paint_performance_json() -> Json {
  let frame_starts : Array[(Int64, Int64)] = []
  let first_acks : Array[Int64] = []
  let pull_durations : Array[Double] = []
  let ack_latencies : Array[Double] = []
  let mut empty_output_pulls = 0
  let mut max_payload_bytes = 0
  let mut max_output_items = 0
  let mut last_frame_seq = 0L
  let mut last_pull_duration_ns = 0.0
  let mut last_ack_latency_ns = 0.0
  let mut last_payload_bytes = 0
  let mut last_output_items = 0
  for event in paint_probe.events {
    match event.kind {
      FramePullBegin => frame_starts.push((event.frame_seq, event.at_ns))
      FramePullEnd => {
        match lookup_frame_start(frame_starts, event.frame_seq) {
          Some(start_ns) => {
            let duration = (event.at_ns - start_ns).to_double()
            pull_durations.push(duration)
            last_pull_duration_ns = duration
          }
          None => ()
        }
        if event.output_items == 0 {
          empty_output_pulls = empty_output_pulls + 1
        }
        if event.payload_bytes > max_payload_bytes {
          max_payload_bytes = event.payload_bytes
        }
        if event.output_items > max_output_items {
          max_output_items = event.output_items
        }
        last_frame_seq = event.frame_seq
        last_payload_bytes = event.payload_bytes
        last_output_items = event.output_items
        last_ack_latency_ns = 0.0
      }
      DrawAck(_) =>
        if !int64_array_contains(first_acks, event.frame_seq) {
          first_acks.push(event.frame_seq)
          match lookup_frame_start(frame_starts, event.frame_seq) {
            Some(start_ns) => {
              let latency = (event.at_ns - start_ns).to_double()
              ack_latencies.push(latency)
              if event.frame_seq == last_frame_seq {
                last_ack_latency_ns = latency
              }
            }
            None => ()
          }
        }
      _ => ()
    }
  }
  Json::object({
    "frame_pull_duration": duration_stats_json(pull_durations),
    "output_ack_latency": duration_stats_json(ack_latencies),
    "empty_output_pulls": empty_output_pulls,
    "payload_bytes": { "last": last_payload_bytes, "max": max_payload_bytes },
    "output_items": { "last": last_output_items, "max": max_output_items },
    "last_frame": {
      "seq": last_frame_seq.to_double(),
      "pull_duration_ms": last_pull_duration_ns / 1000000.0,
      "ack_latency_ms": last_ack_latency_ns / 1000000.0,
      "payload_bytes": last_payload_bytes,
      "output_items": last_output_items,
    },
  })
}

///|
fn paint_counters_json() -> Json {
  Json::object({
    "invalidationRequests": paint_probe.invalidation_requests.to_double(),
    "dirtyMarks": paint_probe.dirty_marks.to_double(),
    "framePulls": paint_probe.frame_pulls.to_double(),
    "frameSeq": paint_probe.frame_seq.to_double(),
    "drawAcks": paint_probe.draw_acks.to_double(),
    "duplicateDrawAcks": paint_probe.duplicate_draw_acks.to_double(),
    "unknownDrawAcks": paint_probe.unknown_draw_acks.to_double(),
    "droppedPaintEvents": paint_probe.dropped_events.to_double(),
    "pendingOutputs": paint_probe.pending_outputs.length(),
    "dirty": is_dirty() == 1,
  })
}

///|
/// Low-token performance report for agents. Unlike `paint_report`, it omits
/// the raw event tail and returns only derived timing/size health.
pub fn perf_report() -> String {
  Json::object({
    "counters": paint_counters_json(),
    "output": output_status_json(),
    "performance": paint_performance_json(),
  }).stringify()
}

///|
/// A compact JSON report for tests and for the loopback debug bridge.
/// Counters are process-wide since startup/reset; events are the recent
/// ordered tail. This report itself is observation and does not consume
/// dirty state or frame sequence.
pub fn paint_report() -> String {
  Json::object({
    "counters": paint_counters_json(),
    "output": output_status_json(),
    "performance": paint_performance_json(),
    "events": Json::array(paint_probe.events.map(paint_event_json)),
  }).stringify()
}

///|
/// Reset observability counters for a measurement run. This deliberately
/// does not mutate application state, output ordering state, or the dirty
/// bit: it is a probe reset, not a repaint. Output sequence remains monotonic
/// because backends use it as a correlation cookie for live commits.
pub fn reset_paint_probe() -> Unit {
  paint_probe.next_event_seq = 0L
  paint_probe.invalidation_requests = 0L
  paint_probe.dirty_marks = 0L
  paint_probe.frame_pulls = 0L
  paint_probe.draw_acks = 0L
  paint_probe.duplicate_draw_acks = 0L
  paint_probe.unknown_draw_acks = 0L
  paint_probe.dropped_events = 0L
  paint_probe.events = []
  // Deliberately preserved: frame_seq and pending_outputs are live output
  // ordering state. Resetting them would make acknowledgements ambiguous or
  // falsely settle a batch the backend has not acknowledged.
}
