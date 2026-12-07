///|
using @lib {
  field,
  string_field,
  num_field,
  fixed,
  run_capture,
  run_capture_allow_failure,
}

///|
struct BenchArgs {
  rows : Array[Int32]
  iterations : Int32
  inner : Int32
  out : String
  json_output : Bool
}

///|
fn parse_args(args : Array[String]) -> BenchArgs raise {
  let rows = []
  let mut iterations = 15
  let mut inner = 3
  let mut out = "dist/bench"
  let mut json_output = false
  let mut i = 1
  while i < args.length() {
    let arg = args[i]
    if arg == "--rows" {
      i = i + 1
      let mut saw_row = false
      while i < args.length() && !args[i].has_prefix("--") {
        rows.push(@string.parse_int(args[i]))
        saw_row = true
        i = i + 1
      }
      if !saw_row {
        fail("--rows requires at least one value")
      }
    } else if arg == "--iterations" {
      i = i + 1
      if i >= args.length() {
        fail("--iterations requires a value")
      }
      iterations = @string.parse_int(args[i])
      i = i + 1
    } else if arg == "--inner" {
      i = i + 1
      if i >= args.length() {
        fail("--inner requires a value")
      }
      inner = @string.parse_int(args[i])
      i = i + 1
    } else if arg == "--out" {
      i = i + 1
      if i >= args.length() {
        fail("--out requires a value")
      }
      out = args[i]
      i = i + 1
    } else if arg == "--json" {
      json_output = true
      i = i + 1
    } else {
      fail("unknown argument: \{arg}")
    }
  }
  if rows.length() == 0 {
    for default_rows in [100, 500, 1000, 2000] {
      rows.push(default_rows)
    }
  }
  { rows, iterations, inner, out, json_output, }
}

///|
fn load_jsonl_text(text : String) -> Array[Json] raise {
  let rows = []
  for line in text.split("\n") {
    if line.trim().length() > 0 {
      rows.push(@json.parse(line))
    }
  }
  rows
}

///|
fn metadata_item(item : Json) -> Json {
  let obj = Map([])
  for
    key in [
      "payload_bytes", "ops", "op_create", "op_update", "op_move", "commands",
    ] {
    match field(item, key) {
      Null => ()
      value => obj[key] = value
    }
  }
  Json::object(obj)
}

///|
fn pad2(value : Int64) -> String {
  if value < 10 {
    "0" + value.to_string()
  } else {
    value.to_string()
  }
}

///|
fn civil_from_days(days0 : Int64) -> (Int64, Int64, Int64) {
  let days = days0 + 719468L
  let era = days / 146097L
  let doe = days - era * 146097L
  let yoe = (doe - doe / 1460L + doe / 36524L - doe / 146096L) / 365L
  let doy = doe - (365L * yoe + yoe / 4L - yoe / 100L)
  let mp = (5L * doy + 2L) / 153L
  let day = doy - (153L * mp + 2L) / 5L + 1L
  let month = mp + (if mp < 10 { 3 } else { -9 })
  let year = yoe + era * 400 + (if month <= 2 { 1 } else { 0 })
  (year, month, day)
}

///|
fn timestamp_stamp() -> String {
  let total_seconds = (@env.now() / 1000).reinterpret_as_int64()
  let days = total_seconds / 86400
  let seconds_of_day = total_seconds % 86400
  let (year, month, day) = civil_from_days(days)
  year.to_string() +
  pad2(month) +
  pad2(day) +
  "-" +
  pad2(seconds_of_day / 3600) +
  pad2(seconds_of_day / 60 % 60) +
  pad2(seconds_of_day % 60)
}

///|
async fn main {
  let root = @env.current_dir().unwrap_or(".")
  if !(@fs.exists(root + "/bench") && @fs.exists(root + "/core")) {
    fail("run from the dengui repository root")
  }
  let args = parse_args(@env.args())
  @fs.mkdir(args.out, recursive=true, allow_existing=true)
  let stamp = timestamp_stamp()
  let all_results : Map[Int32, Map[String, Json]] = Map([])
  let case_order = []
  let run_files = []

  for rows in args.rows {
    let out_file = args.out + "/core-\{stamp}-r\{rows}.jsonl"
    let raw = run_capture(
      "moon",
      [
        "run",
        "bench",
        "--target",
        "native",
        "--release",
        "--rows",
        rows.to_string(),
        "--iterations",
        args.iterations.to_string(),
        "--inner",
        args.inner.to_string(),
      ],
      root,
    )
    @fs.write_text(out_file, raw, create_mode=@fs.CreateMode::CreateOrTruncate)
    run_files.push(out_file)
    let results = Map([])
    for item in load_jsonl_text(raw) {
      if string_field(item, "type") == "result" {
        let case_name = string_field(item, "case")
        results[case_name] = item
        if !case_order.contains(case_name) {
          case_order.push(case_name)
        }
      }
    }
    all_results[rows] = results
  }

  let cases_obj = Map([])
  for case_name in case_order {
    let by_rows = Map([])
    for rows in args.rows {
      match all_results.get(rows) {
        Some(results) =>
          match results.get(case_name) {
            Some(item) => by_rows[rows.to_string()] = item
            None => ()
          }
        None => ()
      }
    }
    cases_obj[case_name] = Json::object(by_rows)
  }

  let summary : Json = {
    "type": "dengui_core_benchmark_summary",
    "version": 1,
    "created_at": stamp,
    "system": run_capture_allow_failure("uname", ["-a"], root),
    "machine": run_capture_allow_failure("uname", ["-m"], root),
    "moon_version": run_capture_allow_failure("moon", ["version"], root),
    "rows": args.rows,
    "iterations": args.iterations,
    "inner_iterations": args.inner,
    "raw_files": run_files,
    "cases": Json::object(cases_obj),
  }
  let summary_path = args.out + "/core-\{stamp}-summary.json"
  @fs.write_text(
    summary_path,
    summary.stringify(indent=2) + "\n",
    create_mode=@fs.CreateMode::CreateOrTruncate,
  )

  if args.json_output {
    println(summary.stringify())
    return
  }

  println("raw files: \{run_files.join(", ")}")
  println("summary: \{summary_path}")
  println("")
  let header_rows = args.rows
    .iter()
    .map(rows => " \{rows} rows p50 ms |")
    .join("")
  println("| case | nodes@max |\{header_rows}")
  println("|---|---:|" + "---:|".repeat(args.rows.length()))
  let max_rows = args.rows[args.rows.length() - 1]
  for case_name in case_order {
    if case_name == "clock_overhead" {
      continue
    }
    let max_case = all_results
      .get(max_rows)
      .unwrap_or(Map([]))
      .get(case_name)
      .unwrap_or(Json::empty_object())
    let nodes = num_field(max_case, "nodes")
    let values = []
    for rows in args.rows {
      match all_results.get(rows).unwrap_or(Map([])).get(case_name) {
        Some(item) => values.push(fixed(num_field(item, "p50_ms"), 3))
        None => values.push("")
      }
    }
    let nodes_text = if nodes == 0.0 { "" } else { nodes.to_int().to_string() }
    println("| `\{case_name}` | \{nodes_text} | " + values.join(" | ") + " |")
  }

  if args.rows.length() >= 2 {
    let a = args.rows[args.rows.length() - 2]
    let b = args.rows[args.rows.length() - 1]
    println("\nscaling ratios (\{b}/\{a}, by p50):")
    for case_name in case_order {
      let first = all_results.get(a).unwrap_or(Map([])).get(case_name)
      let second = all_results.get(b).unwrap_or(Map([])).get(case_name)
      match (first, second) {
        (Some(first_item), Some(second_item)) => {
          let first_p50 = num_field(first_item, "p50_ms")
          if first_p50 != 0.0 {
            println(
              "- `\{case_name}`: \{fixed(num_field(second_item, "p50_ms") / first_p50, 2)}x",
            )
          }
        }
        _ => ()
      }
    }
  }

  println("\nmetadata at \{max_rows} rows:")
  for case_name in case_order {
    if case_name == "clock_overhead" {
      continue
    }
    let item = all_results
      .get(max_rows)
      .unwrap_or(Map([]))
      .get(case_name)
      .unwrap_or(Json::empty_object())
    println("- `\{case_name}`: \{metadata_item(item).stringify()}")
  }
}
