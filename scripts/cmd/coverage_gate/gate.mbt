///|
/// Line totals for one package prefix in a coveralls-format report.
priv struct PackageCoverage {
  covered : Int32
  coverable : Int32
}

///|
fn PackageCoverage::rate(self : PackageCoverage) -> Double {
  if self.coverable == 0 {
    0.0
  } else {
    self.covered.to_double() / self.coverable.to_double()
  }
}

///|
priv struct Gate {
  prefix : String
  minimum : Double
}

///|
/// Parse `pkg=0.80`. The package is a source directory prefix relative to
/// the module root (for example `core` or `scripts/lib`).
fn parse_gate(spec : String) -> Gate raise {
  let parts = spec.split("=").map(fn(part) { part.to_owned() }).to_array()
  guard parts.length() == 2 && parts[0] != "" else {
    fail("invalid --gate \{spec}; expected <package>=<min-line-rate>")
  }
  let minimum = @string.parse_double(parts[1]) catch {
    _ => fail("invalid --gate threshold in \{spec}")
  }
  guard minimum >= 0.0 && minimum <= 1.0 else {
    fail("--gate threshold must be within [0, 1]: \{spec}")
  }
  { prefix: parts[0], minimum, }
}

///|
/// Count coverable (non-null) and covered (hit count > 0) lines per file.
fn file_line_counts(file : Json) -> (Int32, Int32) {
  let mut covered = 0
  let mut coverable = 0
  if file is Object(obj) && obj.get("coverage") is Some(Array(lines)) {
    for line in lines {
      if line is Number(hits, ..) {
        coverable = coverable + 1
        if hits > 0.0 {
          covered = covered + 1
        }
      }
    }
  }
  (covered, coverable)
}

///|
fn file_name(file : Json) -> String {
  match file {
    Object(obj) =>
      match obj.get("name") {
        Some(String(name)) => name
        _ => ""
      }
    _ => ""
  }
}

///|
fn source_files(report : Json) -> Array[Json] raise {
  match report {
    Object(obj) =>
      match obj.get("source_files") {
        Some(Array(files)) => files
        _ => fail("coverage report has no source_files array")
      }
    _ => fail("coverage report is not a JSON object")
  }
}

///|
/// Aggregate every source file under `package/` (subpackages included).
fn package_coverage(
  files : Array[Json],
  package_prefix : String,
) -> PackageCoverage {
  let prefix = package_prefix + "/"
  let mut covered = 0
  let mut coverable = 0
  for file in files {
    if file_name(file).has_prefix(prefix) {
      let (c, total) = file_line_counts(file)
      covered = covered + c
      coverable = coverable + total
    }
  }
  { covered, coverable, }
}

///|
fn percent(rate : Double) -> String {
  @lib.fixed(rate * 100.0, 1) + "%"
}

///|
/// Evaluate gates; returns rendered markdown and the failure messages.
fn evaluate(
  files : Array[Json],
  gates : Array[Gate],
) -> (String, Array[String]) {
  let failures : Array[String] = []
  let md = StringBuilder()
  md.write_string(
    "| package | covered / coverable lines | line rate | gate | result |\n",
  )
  md.write_string("| --- | --- | --- | --- | --- |\n")
  for gate in gates {
    let cov = package_coverage(files, gate.prefix)
    let rate = cov.rate()
    let ok = cov.coverable > 0 && rate >= gate.minimum
    if cov.coverable == 0 {
      failures.push(
        "\{gate.prefix}: no coverable lines found (wrong package prefix or coverage not collected)",
      )
    } else if !ok {
      failures.push(
        "\{gate.prefix}: line rate \{percent(rate)} is below gate \{percent(gate.minimum)}",
      )
    }
    md.write_string(
      "| \{gate.prefix} | \{cov.covered} / \{cov.coverable} | \{percent(rate)} | >= \{percent(gate.minimum)} | \{if ok { "pass" } else { "FAIL" }} |\n",
    )
  }
  (md.to_string(), failures)
}
