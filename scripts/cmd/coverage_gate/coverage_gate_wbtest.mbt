///|
test "xml_attr reads cobertura root counters from coverage tag only" {
  let xml =
    #|<?xml version="1.0" ?>
    #|<coverage lines-valid="1571" lines-covered="1353" line-rate="0.861235">
    #|  <packages><package name="x" lines-valid="10" lines-covered="1"/></packages>
    #|</coverage>
  assert_eq(xml_attr(xml, "lines-valid"), "1571")
  assert_eq(xml_attr(xml, "lines-covered"), "1353")
}

///|
test "coverage_rate uses covered over valid lines" {
  assert_eq(coverage_rate(3, 4), 0.75)
}
