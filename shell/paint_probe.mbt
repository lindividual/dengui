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
/// Events are epoch milliseconds plus a monotonic sequence. Sequence is
/// the correctness ordering; milliseconds are the performance timeline.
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
  kind : PaintEventKind
  frame_seq : Int64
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
  mut dirty_marks : Int64
  mut frame_pulls : Int64
  mut draw_acks : Int64
  mut duplicate_draw_acks : Int64
  mut unknown_draw_acks : Int64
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
  dirty_marks: 0L,
  frame_pulls: 0L,
  draw_acks: 0L,
  duplicate_draw_acks: 0L,
  unknown_draw_acks: 0L,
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
fn record_paint_event(kind : PaintEventKind, frame_seq~ : Int64 = 0L) -> Unit {
  paint_probe.next_event_seq = paint_probe.next_event_seq + 1L
  // Keep a bounded recent history. Dropping half at a time preserves order
  // and avoids making repaint instrumentation a quadratic-memory leak.
  if paint_probe.events.length() >= 512 {
    let kept : Array[PaintEvent] = []
    for i in 256..<paint_probe.events.length() {
      kept.push(paint_probe.events[i])
    }
    paint_probe.events = kept
  }
  paint_probe.events.push({
    seq: paint_probe.next_event_seq,
    at_ms: paint_now(),
    kind,
    frame_seq,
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
fn note_frame_pull_end(frame_seq : Int64) -> Unit {
  record_paint_event(PaintEventKind::FramePullEnd, frame_seq~)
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
    "kind": paint_kind_name(event.kind),
    "frame": event.frame_seq.to_double(),
  })
}

///|
/// A compact JSON report for tests and for the loopback debug bridge.
/// Counters are process-wide since startup/reset; events are the recent
/// ordered tail. This report itself is observation and does not consume
/// dirty state or frame sequence.
pub fn paint_report() -> String {
  Json::object({
    "counters": Json::object({
      "invalidationRequests": paint_probe.invalidation_requests.to_double(),
      "dirtyMarks": paint_probe.dirty_marks.to_double(),
      "framePulls": paint_probe.frame_pulls.to_double(),
      "frameSeq": paint_probe.frame_seq.to_double(),
      "drawAcks": paint_probe.draw_acks.to_double(),
      "duplicateDrawAcks": paint_probe.duplicate_draw_acks.to_double(),
      "unknownDrawAcks": paint_probe.unknown_draw_acks.to_double(),
      "pendingOutputs": paint_probe.pending_outputs.length(),
      "dirty": is_dirty() == 1,
    }),
    "output": output_status_json(),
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
  paint_probe.events = []
  // Deliberately preserved: frame_seq and pending_outputs are live output
  // ordering state. Resetting them would make acknowledgements ambiguous or
  // falsely settle a batch the backend has not acknowledged.
}
