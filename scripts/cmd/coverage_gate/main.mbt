///|
using @lib {fixed, require}

///|
fn coverage_open_tag(xml : String) -> String raise {
  guard xml.find("<coverage") is Some(start) else {
    fail("missing <coverage> element")
  }
  let rest = xml[start:].to_owned()
  guard rest.find(">") is Some(end) else {
    fail("unterminated <coverage> element")
  }
  rest[:end + 1].to_owned()
}

///|
fn xml_attr(xml : String, name : String) -> String raise {
  let tag = coverage_open_tag(xml)
  let needle = name + "=\""
  guard tag.find(needle) is Some(start) else {
    fail("missing XML attribute " + name + " on <coverage>")
  }
  let value_start = start + needle.length()
  let rest = tag[value_start:].to_owned()
  guard rest.find("\"") is Some(end) else {
    fail("unterminated XML attribute " + name)
  }
  rest[:end].to_owned()
}

///|
fn coverage_rate(covered : Int32, valid : Int32) -> Double raise {
  require(valid > 0, "coverage report has no valid lines")
  covered.to_double() / valid.to_double()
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
    "coverage-gate",
    options=[
      @argparse.OptionArg("min", long="min", default_values=["0.0"]),
      @argparse.OptionArg("label", long="label", default_values=["coverage"]),
    ],
    positionals=[@argparse.PositionArg("report")],
    about="Check a Cobertura XML line-rate against a package-specific minimum",
    arg_required_else_help=true,
  )
  let matches = command.parse()
  let minimum = @string.parse_double(one_value(matches, "min"))
  let label = one_value(matches, "label")
  let report_path = one_value(matches, "report")
  let xml = @fs.read_text(report_path)
  let covered = @string.parse_int(xml_attr(xml, "lines-covered"))
  let valid = @string.parse_int(xml_attr(xml, "lines-valid"))
  let rate = coverage_rate(covered, valid)
  println(
    "\{label}: \{covered}/\{valid} lines = \{fixed(rate * 100.0, 2)}% (minimum \{fixed(minimum * 100.0, 2)}%)",
  )
  if rate < minimum {
    println("coverage gate failed for \{label}")
    @env.exit(1)
  }
}
