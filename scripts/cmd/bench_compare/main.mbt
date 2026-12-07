///|
using @lib {field, fixed}

///|
fn num_value(json : Json) -> Double? {
  match json {
    Number(n, ..) => Some(n)
    _ => None
  }
}

///|
fn p50(summary : Json, case_name : String, rows : Int32) -> Double? {
  let item = field(field(field(summary, "cases"), case_name), rows.to_string())
  num_value(field(item, "p50_ms"))
}

///|
fn object_keys(json : Json) -> Array[String] {
  match json {
    Object(obj) => {
      let keys = []
      for key, _ in obj.iter2() {
        keys.push(key)
      }
      keys
    }
    _ => []
  }
}

///|
fn rows_values(summary : Json) -> Array[Int32] {
  let rows = []
  match field(summary, "rows") {
    Array(items) =>
      for item in items {
        match item {
          Number(n, ..) => rows.push(n.to_int())
          _ => ()
        }
      }
    _ => ()
  }
  rows
}

///|
fn one_value(matches : @argparse.Matches, name : String) -> String {
  match matches.values.get(name) {
    Some(values) if values.length() > 0 => values[0]
    _ => ""
  }
}

///|
async fn main {
  let command = @argparse.Command(
    "bench-compare",
    flags=[@argparse.FlagArg("json", long="json")],
    options=[
      @argparse.OptionArg("threshold", long="threshold", default_values=["1.1"]),
    ],
    positionals=[
      @argparse.PositionArg("baseline"),
      @argparse.PositionArg("candidate"),
    ],
    about="Compare two dengui benchmark summary files",
    arg_required_else_help=true,
  )
  let matches = command.parse()
  let threshold = @string.parse_double(one_value(matches, "threshold"))
  let baseline = @json.parse(@fs.read_text(one_value(matches, "baseline")))
  let candidate = @json.parse(@fs.read_text(one_value(matches, "candidate")))

  let case_map = Map([])
  for key in object_keys(field(baseline, "cases")) {
    case_map[key] = ()
  }
  for key in object_keys(field(candidate, "cases")) {
    case_map[key] = ()
  }
  let cases = []
  for key, _ in case_map.iter2() {
    cases.push(key)
  }
  cases.sort()

  let row_map = Map([])
  for rows in rows_values(baseline) {
    row_map[rows.to_string()] = rows
  }
  for rows in rows_values(candidate) {
    row_map[rows.to_string()] = rows
  }
  let rows_list = []
  for _, row_count in row_map.iter2() {
    rows_list.push(row_count)
  }
  rows_list.sort()

  let comparisons : Array[Json] = []
  let regressions = []
  let lines = [
    "| case | rows | baseline p50 ms | candidate p50 ms | ratio | verdict |", "|---|---:|---:|---:|---:|---|",
  ]
  for case_name in cases {
    if case_name == "clock_overhead" {
      continue
    }
    for rows in rows_list {
      guard p50(baseline, case_name, rows) is Some(b) else { continue }
      guard p50(candidate, case_name, rows) is Some(c) else { continue }
      if b == 0.0 {
        continue
      }
      let ratio = c / b
      let verdict = if ratio > threshold {
        regressions.push((case_name, rows, ratio))
        "REGRESSION"
      } else if ratio < 1.0 / threshold {
        "improvement"
      } else {
        "same"
      }
      comparisons.push({
        "case": case_name,
        "rows": rows,
        "baseline_p50_ms": b,
        "candidate_p50_ms": c,
        "ratio": ratio,
        "verdict": verdict,
      })
      lines.push(
        "| `\{case_name}` | \{rows} | \{fixed(b, 3)} | \{fixed(c, 3)} | \{fixed(ratio, 2)}x | \{verdict} |",
      )
    }
  }

  let report : Json = {
    "type": "dengui_bench_compare",
    "threshold": threshold,
    "comparisons": comparisons,
  }
  if matches.flags.get("json").unwrap_or(false) {
    println(report.stringify())
  } else {
    println(lines.join("\n"))
    if regressions.length() > 0 {
      println("\nregressions beyond threshold:")
      for regression in regressions {
        let (case_name, rows, ratio) = regression
        println("- `\{case_name}` at \{rows} rows: \{fixed(ratio, 2)}x slower")
      }
    } else {
      println("\nno regressions beyond threshold")
    }
  }
  if regressions.length() > 0 {
    @env.exit(1)
  }
}
