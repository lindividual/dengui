///|
test "platform keywords are escaped at declarations and use sites only" {
  let spec = @tokens.parse_tokens(
    (
      #|{
      #|  "name": "Sample",
      #|  "colors": [
      #|    {"group":"when","tokens":[
      #|      {"name":"Class","fixed":"#123456","android":"m3:primary"},
      #|      {"name":"class_label","fixed":"#000000"}
      #|    ]}
      #|  ],
      #|  "dimensions": [
      #|    {"group":"space","unit":"pt","tokens":[{"name":"break","value":72}]}
      #|  ],
      #|  "typography": [
      #|    {"name":"Typealias","size":16,"line_height":24,"weight":700,"android":"titleLarge"}
      #|  ]
      #|}
    ),
  ).unwrap()
  let swift = @tokens.emit_swift(spec)
  assert_true(swift.contains("static let `class` = "))
  assert_true(swift.contains("static let classLabel = "))
  assert_true(swift.contains("static let `break`: CGFloat = 72"))
  assert_true(swift.contains("static let `typealias`: Font"))
  let kt = @tokens.emit_kotlin(spec)
  assert_true(kt.contains("val `when`: SampleWhenColors"))
  assert_true(kt.contains("val `class`: Color"))
  assert_true(kt.contains("val classLabel: Color"))
  assert_true(kt.contains("`class` = Color("))
  assert_true(kt.contains("palette.`when`.`class`"))
  assert_true(kt.contains("`when` = base.`when`.copy("))
  assert_true(kt.contains("`class` = scheme.primary"))
  assert_true(kt.contains("val `break`: Dp = 72.dp"))
  assert_true(kt.contains("val `typealias`: TextStyle"))
  assert_true(kt.contains("val typealiasSemantic: TextStyle"))
  assert_false(kt.contains("`typealias`Semantic"))
  assert_true(@tokens.emit_css(spec).contains("--space-break: 72px"))
  assert_true(@tokens.emit_ts(spec).contains("break: 72,"))
  assert_true(@tokens.emit_ts(spec).contains("when.Class"))
  assert_true(@tokens.emit_moonbit(spec).contains("when.Class"))
}

///|
test "the generated MoonBit banner survives moon fmt" {
  let spec = @tokens.parse_tokens("{\"name\":\"Example\"}").unwrap()
  let output = @tokens.emit_moonbit(spec)
  assert_true(output.contains("manually.\n\n///|\n#derive"))
}
