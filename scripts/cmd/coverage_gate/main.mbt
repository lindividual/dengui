///|
async fn main {
  let command = @argparse.Command(
    "coverage-gate",
    options=[
      @argparse.OptionArg(
        "report",
        long="report",
        about="coveralls-format JSON from `moon coverage report -f coveralls`",
        required=true,
      ),
      @argparse.OptionArg(
        "gate",
        long="gate",
        about="<package>=<min-line-rate>, repeatable (e.g. core=0.80)",
        action=@argparse.OptionAction::Append,
      ),
      @argparse.OptionArg(
        "markdown_out",
        long="markdown-out",
        about="optional path for a markdown summary table",
      ),
    ],
    about="Enforce per-package line coverage gates on a MoonBit coverage report",
  )
  let matches = command.parse()
  let report_path = matches.values.get("report").unwrap_or([])[0]
  let gate_specs = matches.values.get("gate").unwrap_or([])
  @lib.require(gate_specs.length() > 0, "at least one --gate is required")
  let gates = gate_specs.map(parse_gate)
  let files = source_files(@json.parse(@fs.read_text(report_path)))
  let (table, failures) = evaluate(files, gates)
  println(table)
  match matches.values.get("markdown_out") {
    Some([path, ..]) =>
      @fs.write_text(
        path,
        "### Native line coverage gates\n\n" + table,
        create_mode=@fs.CreateMode::CreateOrTruncate,
      )
    _ => ()
  }
  if failures.length() > 0 {
    for message in failures {
      println("coverage gate failed: \{message}")
    }
    fail("\{failures.length()} coverage gate(s) failed")
  }
  println("all \{gates.length()} coverage gate(s) passed")
}
