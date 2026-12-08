///|
/// Core pipeline microbenchmarks.
///
/// These benchmarks deliberately measure the pure MoonBit framework layers
/// before any host painter is involved: tree construction, layout, display-list
/// lowering, wire serialization, and semantic reconciliation. Host draw/apply
/// time is a separate measurement owned by each shell.
extern "C" fn clock_ns() -> Int64 = "deng_bench_clock_ns"

///|
priv struct BenchMeta {
  nodes : Int32
  commands : Int32
  payload_bytes : Int32
  creates : Int32
  updates : Int32
  removes : Int32
  moves : Int32
  ops : Int32
}

///|
fn deterministic_measure(
  text : String,
  size : Double,
  bold : Bool,
  max_w : Double,
) -> (Double, Double) {
  let factor = if bold { 0.56 } else { 0.5 }
  let natural = text.length().to_double() * size * factor
  let line_h = size * 1.2
  if natural > max_w && max_w > 0.0 {
    let lines = (natural / max_w).ceil()
    (max_w, line_h * lines)
  } else {
    (natural, line_h)
  }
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
fn label(text : String, size : Double, color : UInt32) -> @core.Node[Unit] {
  @core.text(text, props=[@core.FontSize(size), @core.Color(color)])
}

///|
/// A deterministic list-shaped workload: rows of mixed text plus a few
/// buttons. Keys are stable so reconciliation exercises the reuse path rather
/// than accidental positional destroy/create behavior.
fn bench_tree(
  rows : Int32,
  variant : Int32,
  keyed~ : Bool = true,
  rotate~ : Int32 = 0,
) -> @core.Node[Unit] {
  let children : Array[@core.Node[Unit]] = []
  for i in 0..<rows {
    let row_children : Array[@core.Node[Unit]] = []
    row_children.push(
      label("Row \{i}: stable benchmark title", 14.0, @core.rgb(30, 30, 30)),
    )
    row_children.push(
      label(
        "metadata \{i % 7} · secondary text",
        12.0,
        @core.rgb(110, 110, 115),
      ),
    )
    let state_text = if i == 0 && variant != 0 {
      "updated \{variant}"
    } else {
      "stable"
    }
    row_children.push(label(state_text, 12.0, @core.rgb(90, 90, 95)))
    if i % 10 == 0 {
      row_children.push(
        @core.button("Open \{i}", (), props=[
          @core.FontSize(12.0),
          @core.CornerRadius(6.0),
          @core.TestId("bench.row.\{i}.open"),
        ]),
      )
    }
    let row = @core.hstack(row_children, spacing=8.0, props=[
      @core.Padding(4.0),
      @core.Width(@core.Fill),
      @core.Background(@core.rgb(245, 245, 247)),
    ])
    children.push(if keyed { row.keyed("bench.row.\{i}") } else { row })
  }
  if rotate != 0 && children.length() > 0 {
    let rotations = rotate % children.length()
    for _ in 0..<rotations {
      let first = children.remove(0)
      children.push(first)
    }
  }
  @core.vstack(children, spacing=2.0, props=[
    @core.Padding(12.0),
    @core.Width(@core.Fill),
  ])
}

///|
/// Fixed-pitch rows for the virtualization benchmark. Unlike the variable
/// content in bench_tree, these rows satisfy the v0 virtual-list contract:
/// every row slot is exactly 44 logical pixels tall and keyed by stable row
/// identity.
fn fixed_bench_row(index : Int32) -> @core.Node[Unit] {
  @core.hstack(
    [
      label("Row \{index}: fixed virtual row", 14.0, @core.rgb(30, 30, 30)),
      label(
        "metadata \{index % 7} · fixed pitch",
        12.0,
        @core.rgb(110, 110, 115),
      ),
    ],
    spacing=8.0,
    props=[
      @core.Padding(4.0),
      @core.Width(@core.Fill),
      @core.Height(@core.Size::Px(44.0)),
      @core.Background(@core.rgb(245, 245, 247)),
    ],
  ).keyed("bench.fixed-row.\{index}")
}

///|
fn fixed_virtual_scroll_tree(
  rows : Int32,
  scroll_offset : Double,
) -> @core.Node[Unit] {
  let content = @core.virtual_list(
    rows,
    44.0,
    scroll_offset,
    480.0,
    fixed_bench_row,
    overscan=120.0,
    key="bench.virtual-rows",
    props=[@core.Width(@core.Fill)],
  )
  @core.scroll(content, key="bench.scroll", props=[
    @core.Width(@core.Fill),
    @core.Height(@core.Size::Px(480.0)),
  ])
}

///|
fn fixed_scroll_tree(rows : Int32, virtualized : Bool) -> @core.Node[Unit] {
  if virtualized {
    // The raw layout/render benchmark has no CanvasApp scroll-state pass.
    // Measure the top window so virtual rows are positioned exactly where
    // the unshifted box tree will paint them; window size is independent of
    // scroll position, and movement correctness is covered by core tests.
    return fixed_virtual_scroll_tree(rows, 0.0)
  }
  let children : Array[@core.Node[Unit]] = []
  for i in 0..<rows {
    children.push(fixed_bench_row(i))
  }
  let content = @core.column(children, props=[@core.Width(@core.Fill)])
  @core.scroll(content, key="bench.scroll", props=[
    @core.Width(@core.Fill),
    @core.Height(@core.Size::Px(480.0)),
  ])
}

///|
fn count_nodes(node : @core.Node[Unit]) -> Int32 {
  let mut total = 1
  for child in node.children {
    total = total + count_nodes(child)
  }
  total
}

///|
fn count_ops(ops : Array[@core.Op]) -> (Int32, Int32, Int32, Int32) {
  let mut creates = 0
  let mut updates = 0
  let mut removes = 0
  let mut moves = 0
  for op in ops {
    match op {
      @core.Create(..) => creates = creates + 1
      @core.Update(..) => updates = updates + 1
      @core.Remove(..) => removes = removes + 1
      @core.Move(..) => moves = moves + 1
    }
  }
  (creates, updates, removes, moves)
}

///|
fn percentile(sorted : Array[Double], pct : Int32) -> Double {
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
fn run_case(
  name : String,
  rows : Int32,
  iterations : Int32,
  inner : Int32,
  meta : BenchMeta,
  f : () -> Unit,
) -> Unit {
  for _ in 0..<3 {
    f()
  }
  let samples : Array[Double] = []
  for _ in 0..<iterations {
    let start = clock_ns()
    for _ in 0..<inner {
      f()
    }
    let elapsed = clock_ns() - start
    samples.push(elapsed.to_double() / inner.to_double())
  }
  samples.sort()
  let mut total = 0.0
  for sample in samples {
    total = total + sample
  }
  let mean = total / samples.length().to_double()
  println(
    @json.Json::object({
      "type": "result",
      "suite": "core",
      "case": name,
      "rows": rows,
      "iterations": iterations,
      "inner_iterations": inner,
      "nodes": meta.nodes,
      "commands": meta.commands,
      "payload_bytes": meta.payload_bytes,
      "ops": meta.ops,
      "op_create": meta.creates,
      "op_update": meta.updates,
      "op_remove": meta.removes,
      "op_move": meta.moves,
      "mean_ns": mean,
      "p50_ns": percentile(samples, 50),
      "p95_ns": percentile(samples, 95),
      "max_ns": samples[samples.length() - 1],
      "mean_ms": mean / 1000000.0,
      "p50_ms": percentile(samples, 50) / 1000000.0,
      "p95_ms": percentile(samples, 95) / 1000000.0,
    }).stringify(),
  )
}

///|
fn empty_meta() -> BenchMeta {
  {
    nodes: 0,
    commands: 0,
    payload_bytes: 0,
    creates: 0,
    updates: 0,
    removes: 0,
    moves: 0,
    ops: 0,
  }
}

///|
fn arg_int(args : Array[String], name : String, default_value : Int32) -> Int32 {
  let mut i = 1
  while i < args.length() {
    if args[i] == name && i + 1 < args.length() {
      return @string.parse_int(args[i + 1]) catch { _ => default_value }
    }
    i = i + 1
  }
  default_value
}

///|
fn print_config(rows : Int32, iterations : Int32, inner : Int32) -> Unit {
  println(
    @json.Json::object({
      "type": "config",
      "suite": "core",
      "version": 1,
      "clock": "clock_gettime(CLOCK_MONOTONIC)",
      "rows": rows,
      "iterations": iterations,
      "inner_iterations": inner,
      "note": "jsonl; host draw/apply time is intentionally out of scope",
    }).stringify(),
  )
}

///|
fn run_suite(rows : Int32, iterations : Int32, inner : Int32) -> Unit {
  print_config(rows, iterations, inner)
  run_case("clock_overhead", rows, iterations, inner, empty_meta(), fn() { () })

  let tree = bench_tree(rows, 0)
  let changed_tree = bench_tree(rows, 1)
  let node_count = count_nodes(tree)
  let base_meta = { ..empty_meta(), nodes: node_count, }

  run_case("tree_build", rows, iterations, inner, base_meta, fn() {
    ignore(bench_tree(rows, 0))
  })

  let laid_out = @core.layout(tree, 0.0, 0.0, 800.0, deterministic_measure)
  let frame = @core.render_frame([laid_out])
  let frame_wire = @core.frame_json(frame, seq=0L)
  let frame_meta = {
    ..base_meta,
    commands: frame.commands.length(),
    payload_bytes: utf8_byte_len(frame_wire),
  }

  run_case("layout", rows, iterations, inner, frame_meta, fn() {
    ignore(@core.layout(tree, 0.0, 0.0, 800.0, deterministic_measure))
  })
  run_case("display_list_render", rows, iterations, inner, frame_meta, fn() {
    ignore(@core.render_frame([laid_out]))
  })
  run_case("frame_json_encode", rows, iterations, inner, frame_meta, fn() {
    ignore(@core.frame_json(frame, seq=0L))
  })
  run_case("canvas_pipeline_e2e", rows, iterations, inner, frame_meta, fn() {
    let next_tree = bench_tree(rows, 0)
    let next_layout = @core.layout(
      next_tree, 0.0, 0.0, 800.0, deterministic_measure,
    )
    let next_frame = @core.render_frame([next_layout])
    ignore(@core.frame_json(next_frame, seq=0L))
  })

  let plain_scroll_tree = fixed_scroll_tree(rows, false)
  let virtual_scroll_tree = fixed_scroll_tree(rows, true)
  let plain_scroll_nodes = count_nodes(plain_scroll_tree)
  let virtual_scroll_nodes = count_nodes(virtual_scroll_tree)
  let plain_scroll_base = { ..empty_meta(), nodes: plain_scroll_nodes, }
  let virtual_scroll_base = { ..empty_meta(), nodes: virtual_scroll_nodes, }

  run_case("scroll_tree_build", rows, iterations, inner, plain_scroll_base, fn() {
    ignore(fixed_scroll_tree(rows, false))
  })
  run_case(
    "virtual_scroll_tree_build",
    rows,
    iterations,
    inner,
    virtual_scroll_base,
    fn() { ignore(fixed_scroll_tree(rows, true)) },
  )

  let plain_scroll_layout = @core.layout(
    plain_scroll_tree, 0.0, 0.0, 800.0, deterministic_measure,
  )
  let plain_scroll_frame = @core.render_frame([plain_scroll_layout])
  let plain_scroll_wire = @core.frame_json(plain_scroll_frame, seq=0L)
  let plain_scroll_meta = {
    ..plain_scroll_base,
    commands: plain_scroll_frame.commands.length(),
    payload_bytes: utf8_byte_len(plain_scroll_wire),
  }
  let virtual_scroll_layout = @core.layout(
    virtual_scroll_tree, 0.0, 0.0, 800.0, deterministic_measure,
  )
  let virtual_scroll_frame = @core.render_frame([virtual_scroll_layout])
  let virtual_scroll_wire = @core.frame_json(virtual_scroll_frame, seq=0L)
  let virtual_scroll_meta = {
    ..virtual_scroll_base,
    commands: virtual_scroll_frame.commands.length(),
    payload_bytes: utf8_byte_len(virtual_scroll_wire),
  }
  run_case(
    "scroll_canvas_pipeline_e2e",
    rows,
    iterations,
    inner,
    plain_scroll_meta,
    fn() {
      let next_tree = fixed_scroll_tree(rows, false)
      let next_layout = @core.layout(
        next_tree, 0.0, 0.0, 800.0, deterministic_measure,
      )
      let next_frame = @core.render_frame([next_layout])
      ignore(@core.frame_json(next_frame, seq=0L))
    },
  )
  run_case(
    "virtual_scroll_canvas_pipeline_e2e",
    rows,
    iterations,
    inner,
    virtual_scroll_meta,
    fn() {
      let next_tree = fixed_scroll_tree(rows, true)
      let next_layout = @core.layout(
        next_tree, 0.0, 0.0, 800.0, deterministic_measure,
      )
      let next_frame = @core.render_frame([next_layout])
      ignore(@core.frame_json(next_frame, seq=0L))
    },
  )

  let plain_scroll_reconciler : @core.Reconciler[Unit] = @core.Reconciler::new()
  let plain_scroll_ops : Array[@core.Op] = []
  plain_scroll_reconciler.render([plain_scroll_tree], 0, plain_scroll_ops)
  let (plain_creates, plain_updates, plain_removes, plain_moves) = count_ops(
    plain_scroll_ops,
  )
  let plain_scroll_ops_wire = @core.ops_document_json(plain_scroll_ops, 0L)
  let plain_scroll_initial_meta = {
    ..plain_scroll_base,
    payload_bytes: utf8_byte_len(plain_scroll_ops_wire),
    creates: plain_creates,
    updates: plain_updates,
    removes: plain_removes,
    moves: plain_moves,
    ops: plain_scroll_ops.length(),
  }
  let virtual_scroll_reconciler : @core.Reconciler[Unit] = @core.Reconciler::new()
  let virtual_scroll_ops : Array[@core.Op] = []
  virtual_scroll_reconciler.render([virtual_scroll_tree], 0, virtual_scroll_ops)
  let (virtual_creates, virtual_updates, virtual_removes, virtual_moves) = count_ops(
    virtual_scroll_ops,
  )
  let virtual_scroll_ops_wire = @core.ops_document_json(virtual_scroll_ops, 0L)
  let virtual_scroll_initial_meta = {
    ..virtual_scroll_base,
    payload_bytes: utf8_byte_len(virtual_scroll_ops_wire),
    creates: virtual_creates,
    updates: virtual_updates,
    removes: virtual_removes,
    moves: virtual_moves,
    ops: virtual_scroll_ops.length(),
  }
  run_case(
    "scroll_semantic_initial_reconcile",
    rows,
    iterations,
    inner,
    plain_scroll_initial_meta,
    fn() {
      let reconciler : @core.Reconciler[Unit] = @core.Reconciler::new()
      let ops : Array[@core.Op] = []
      reconciler.render([fixed_scroll_tree(rows, false)], 0, ops)
      ignore(ops.length())
    },
  )
  run_case(
    "virtual_scroll_semantic_initial_reconcile",
    rows,
    iterations,
    inner,
    virtual_scroll_initial_meta,
    fn() {
      let reconciler : @core.Reconciler[Unit] = @core.Reconciler::new()
      let ops : Array[@core.Op] = []
      reconciler.render([fixed_scroll_tree(rows, true)], 0, ops)
      ignore(ops.length())
    },
  )

  // Steady-state virtual scrolling: moving one row pitch should reuse all
  // overlapping keyed rows and emit a bounded create/remove/update batch
  // independent of total list length.
  let virtual_step_a = fixed_virtual_scroll_tree(rows, 200.0)
  let virtual_step_b = fixed_virtual_scroll_tree(rows, 244.0)
  let virtual_step_reconciler : @core.Reconciler[Unit] = @core.Reconciler::new()
  let virtual_step_warmup : Array[@core.Op] = []
  virtual_step_reconciler.render([virtual_step_a], 0, virtual_step_warmup)
  let virtual_step_ops : Array[@core.Op] = []
  virtual_step_reconciler.render([virtual_step_b], 0, virtual_step_ops)
  let (step_creates, step_updates, step_removes, step_moves) = count_ops(
    virtual_step_ops,
  )
  let virtual_step_wire = @core.ops_document_json(virtual_step_ops, 0L)
  let virtual_step_meta = {
    ..virtual_scroll_base,
    nodes: count_nodes(virtual_step_b),
    payload_bytes: utf8_byte_len(virtual_step_wire),
    creates: step_creates,
    updates: step_updates,
    removes: step_removes,
    moves: step_moves,
    ops: virtual_step_ops.length(),
  }
  let mut virtual_step_alternate = false
  run_case(
    "virtual_scroll_reconcile_step",
    rows,
    iterations,
    inner,
    virtual_step_meta,
    fn() {
      virtual_step_alternate = !virtual_step_alternate
      let next = if virtual_step_alternate {
        virtual_step_a
      } else {
        virtual_step_b
      }
      let ops : Array[@core.Op] = []
      virtual_step_reconciler.render([next], 0, ops)
      ignore(ops.length())
    },
  )

  let automation_wire = @core.automation_tree_json([tree])
  let automation_meta = {
    ..base_meta,
    payload_bytes: utf8_byte_len(automation_wire),
  }
  run_case(
    "agent_automation_tree_json",
    rows,
    iterations,
    inner,
    automation_meta,
    fn() { ignore(@core.automation_tree_json([tree])) },
  )

  let initial_reconciler : @core.Reconciler[Unit] = @core.Reconciler::new()
  let initial_ops : Array[@core.Op] = []
  initial_reconciler.render([tree], 0, initial_ops)
  let (creates, updates, removes, moves) = count_ops(initial_ops)
  let initial_wire = @core.ops_document_json(initial_ops, 0L)
  let initial_meta = {
    ..base_meta,
    payload_bytes: utf8_byte_len(initial_wire),
    creates,
    updates,
    removes,
    moves,
    ops: initial_ops.length(),
  }
  run_case(
    "semantic_initial_reconcile",
    rows,
    iterations,
    inner,
    initial_meta,
    fn() {
      let reconciler : @core.Reconciler[Unit] = @core.Reconciler::new()
      let ops : Array[@core.Op] = []
      reconciler.render([tree], 0, ops)
      ignore(ops.length())
    },
  )

  let steady_reconciler : @core.Reconciler[Unit] = @core.Reconciler::new()
  let warmup_ops : Array[@core.Op] = []
  steady_reconciler.render([tree], 0, warmup_ops)
  let steady_ops : Array[@core.Op] = []
  steady_reconciler.render([tree], 0, steady_ops)
  let (steady_creates, steady_updates, steady_removes, steady_moves) = count_ops(
    steady_ops,
  )
  let steady_wire = @core.ops_document_json(steady_ops, 0L)
  let steady_meta = {
    ..base_meta,
    payload_bytes: utf8_byte_len(steady_wire),
    creates: steady_creates,
    updates: steady_updates,
    removes: steady_removes,
    moves: steady_moves,
    ops: steady_ops.length(),
  }
  run_case(
    "semantic_reconcile_identical_tree",
    rows,
    iterations,
    inner,
    steady_meta,
    fn() {
      let ops : Array[@core.Op] = []
      steady_reconciler.render([tree], 0, ops)
      ignore(ops.length())
    },
  )
  // Encode cost is measured against the initial create batch: a large,
  // non-empty op payload independent of what steady-state reconciliation
  // happens to emit.
  run_case(
    "semantic_ops_json_encode_only",
    rows,
    iterations,
    inner,
    initial_meta,
    fn() { ignore(@core.ops_document_json(initial_ops, 0L)) },
  )
  run_case(
    "semantic_reconcile_plus_ops_json_identical",
    rows,
    iterations,
    inner,
    steady_meta,
    fn() {
      let ops : Array[@core.Op] = []
      steady_reconciler.render([tree], 0, ops)
      ignore(@core.ops_document_json(ops, 0L))
    },
  )

  let unkeyed_tree = bench_tree(rows, 0, keyed=false)
  let unkeyed_reconciler : @core.Reconciler[Unit] = @core.Reconciler::new()
  let unkeyed_warmup : Array[@core.Op] = []
  unkeyed_reconciler.render([unkeyed_tree], 0, unkeyed_warmup)
  let unkeyed_probe_ops : Array[@core.Op] = []
  unkeyed_reconciler.render([unkeyed_tree], 0, unkeyed_probe_ops)
  let (unkeyed_creates, unkeyed_updates, unkeyed_removes, unkeyed_moves) = count_ops(
    unkeyed_probe_ops,
  )
  let unkeyed_wire = @core.ops_document_json(unkeyed_probe_ops, 0L)
  let unkeyed_meta = {
    ..base_meta,
    payload_bytes: utf8_byte_len(unkeyed_wire),
    creates: unkeyed_creates,
    updates: unkeyed_updates,
    removes: unkeyed_removes,
    moves: unkeyed_moves,
    ops: unkeyed_probe_ops.length(),
  }
  run_case(
    "semantic_reconcile_identical_unkeyed",
    rows,
    iterations,
    inner,
    unkeyed_meta,
    fn() {
      let ops : Array[@core.Op] = []
      unkeyed_reconciler.render([unkeyed_tree], 0, ops)
      ignore(ops.length())
    },
  )

  let alternating_reconciler : @core.Reconciler[Unit] = @core.Reconciler::new()
  let alternating_warmup : Array[@core.Op] = []
  alternating_reconciler.render([tree], 0, alternating_warmup)
  let change_probe_ops : Array[@core.Op] = []
  alternating_reconciler.render([changed_tree], 0, change_probe_ops)
  let (change_creates, change_updates, change_removes, change_moves) = count_ops(
    change_probe_ops,
  )
  let change_wire = @core.ops_document_json(change_probe_ops, 0L)
  let change_meta = {
    ..base_meta,
    payload_bytes: utf8_byte_len(change_wire),
    creates: change_creates,
    updates: change_updates,
    removes: change_removes,
    moves: change_moves,
    ops: change_probe_ops.length(),
  }
  let mut alternate = false
  run_case(
    "semantic_reconcile_one_text_change",
    rows,
    iterations,
    inner,
    change_meta,
    fn() {
      alternate = !alternate
      let next = if alternate { changed_tree } else { tree }
      let ops : Array[@core.Op] = []
      alternating_reconciler.render([next], 0, ops)
      ignore(ops.length())
    },
  )

  let rotated_tree = bench_tree(rows, 0, rotate=1)
  let reorder_reconciler : @core.Reconciler[Unit] = @core.Reconciler::new()
  let reorder_warmup : Array[@core.Op] = []
  reorder_reconciler.render([tree], 0, reorder_warmup)
  let reorder_probe_ops : Array[@core.Op] = []
  reorder_reconciler.render([rotated_tree], 0, reorder_probe_ops)
  let (reorder_creates, reorder_updates, reorder_removes, reorder_moves) = count_ops(
    reorder_probe_ops,
  )
  let reorder_wire = @core.ops_document_json(reorder_probe_ops, 0L)
  let reorder_meta = {
    ..base_meta,
    payload_bytes: utf8_byte_len(reorder_wire),
    creates: reorder_creates,
    updates: reorder_updates,
    removes: reorder_removes,
    moves: reorder_moves,
    ops: reorder_probe_ops.length(),
  }
  let mut reorder_alternate = false
  run_case(
    "semantic_reconcile_keyed_rotate_one",
    rows,
    iterations,
    inner,
    reorder_meta,
    fn() {
      reorder_alternate = !reorder_alternate
      let next = if reorder_alternate { rotated_tree } else { tree }
      let ops : Array[@core.Op] = []
      reorder_reconciler.render([next], 0, ops)
      ignore(ops.length())
    },
  )
}

///|
fn main {
  let args = @env.args()
  let rows = arg_int(args, "--rows", 1000)
  let iterations = arg_int(args, "--iterations", 25)
  let inner = arg_int(args, "--inner", 3)
  run_suite(rows, iterations, inner)
}
