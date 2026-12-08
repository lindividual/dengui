///|
fn rejects(spec : String) -> Bool {
  try {
    ignore(parse_gate(spec))
    false
  } catch {
    _ => true
  }
}

///|
test "parse_gate accepts package=rate and rejects malformed specs" {
  let gate = parse_gate("core=0.80")
  assert_eq(gate.prefix, "core")
  assert_eq(gate.minimum, 0.8)
  assert_true(rejects("core"))
  assert_true(rejects("=0.5"))
  assert_true(rejects("core=abc"))
  assert_true(rejects("core=1.5"))
}

///|
test "package coverage counts non-null lines under the package prefix" {
  let report = @json.parse(
    (
      #|{"source_files":[
      #|  {"name":"core/a.mbt","coverage":[null,1,0,3]},
      #|  {"name":"core/b.mbt","coverage":[2,null]},
      #|  {"name":"corex/c.mbt","coverage":[0,0]},
      #|  {"name":"shell/d.mbt","coverage":[0,1]}
      #|]}
    ),
  )
  let files = source_files(report)
  let core = package_coverage(files, "core")
  assert_eq(core.covered, 3)
  assert_eq(core.coverable, 4)
  let (table, failures) = evaluate(files, [
    { prefix: "core", minimum: 0.75, },
    { prefix: "shell", minimum: 0.6, },
    { prefix: "missing", minimum: 0.1, },
  ])
  assert_true(table.contains("| core | 3 / 4 | 75.0% | >= 75.0% | pass |"))
  assert_true(table.contains("| shell | 1 / 2 | 50.0% | >= 60.0% | FAIL |"))
  assert_eq(failures.length(), 2)
  assert_true(failures[1].contains("no coverable lines"))
}
