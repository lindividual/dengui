///|
let sample_protocol_schema_json : String =
  #|{
  #|  "version": 1,
  #|  "name": "DengSemanticProtocol",
  #|  "enums": [
  #|    {
  #|      "name": "DengUiTone",
  #|      "cases": ["default", "secondary", "accent"],
  #|      "fallback": "default"
  #|    },
  #|    {
  #|      "name": "DengUiDateMode",
  #|      "cases": ["date", "time", "date_time"],
  #|      "swift_public": true,
  #|      "kotlin_error": "Unknown UiDateMode"
  #|    },
  #|    {
  #|      "name": "DengUiKeyModifier",
  #|      "cases": ["primary", "shift", "alt"],
  #|      "swift_hashable": true,
  #|      "kotlin_error": "Invalid shortcut modifier"
  #|    }
  #|  ],
  #|  "icons": {
  #|    "builtin": ["sparkles", "home", "settings"],
  #|    "svg_max_length": 2048,
  #|    "asset_max_length": 512
  #|  },
  #|  "date_validation": {
  #|    "min_year": 1,
  #|    "max_year": 9999
  #|  },
  #|  "values_patch": {
  #|    "screen_title_key": "$title",
  #|    "items": [
  #|      {
  #|        "kinds": ["row"],
  #|        "fields": [
  #|          { "suffix": "", "target": "title", "transform": "compact_text" },
  #|          { "suffix": ".$subtitle", "target": "subtitle", "transform": "compact_opt_text" }
  #|        ]
  #|      },
  #|      {
  #|        "kinds": ["text_field", "text_area"],
  #|        "fields": [
  #|          { "suffix": "", "target": "value", "transform": "raw" },
  #|          { "suffix": ".$error", "target": "error", "transform": "compact_opt_text" }
  #|        ]
  #|      },
  #|      {
  #|        "kinds": ["search_picker"],
  #|        "fields": [
  #|          { "suffix": "", "target": "selected", "transform": "opt_string" }
  #|        ]
  #|      },
  #|      {
  #|        "kinds": ["toggle"],
  #|        "fields": [
  #|          { "suffix": "", "target": "checked", "transform": "bool" }
  #|        ]
  #|      },
  #|      {
  #|        "kinds": ["progress"],
  #|        "object_fields": [
  #|          { "source": "completed", "target": "completed", "transform": "raw" },
  #|          { "source": "label", "target": "label", "transform": "compact_text" }
  #|        ]
  #|      }
  #|    ]
  #|  }
  #|}

///|
test "parse_protocol_schema validates errors" {
  let bad_fallback =
    #|{
    #|  "version": 1,
    #|  "name": "P",
    #|  "enums": [{ "name": "E", "cases": ["a"], "fallback": "missing" }],
    #|  "icons": { "builtin": ["home"], "svg_max_length": 10, "asset_max_length": 10 },
    #|  "date_validation": { "min_year": 1, "max_year": 9999 },
    #|  "values_patch": { "screen_title_key": "$title", "items": [{ "kinds": ["row"], "fields": [{ "suffix": "", "target": "title", "transform": "raw" }] }] }
    #|}
  assert_true(@codegen.parse_protocol_schema(bad_fallback) is Err(_))

  let bad_transform =
    #|{
    #|  "version": 1,
    #|  "name": "P",
    #|  "enums": [],
    #|  "icons": { "builtin": ["home"], "svg_max_length": 10, "asset_max_length": 10 },
    #|  "date_validation": { "min_year": 1, "max_year": 9999 },
    #|  "values_patch": { "screen_title_key": "$title", "items": [{ "kinds": ["row"], "fields": [{ "suffix": "", "target": "title", "transform": "bogus" }] }] }
    #|}
  assert_true(@codegen.parse_protocol_schema(bad_transform) is Err(_))

  let empty_icons =
    #|{
    #|  "version": 1,
    #|  "name": "P",
    #|  "enums": [],
    #|  "icons": { "builtin": [], "svg_max_length": 10, "asset_max_length": 10 },
    #|  "date_validation": { "min_year": 1, "max_year": 9999 },
    #|  "values_patch": { "screen_title_key": "$title", "items": [{ "kinds": ["row"], "fields": [{ "suffix": "", "target": "title", "transform": "raw" }] }] }
    #|}
  assert_true(@codegen.parse_protocol_schema(empty_icons) is Err(_))
}

///|
test "emit_protocol_swift generates enums, validators, and patcher" {
  guard @codegen.parse_protocol_schema(sample_protocol_schema_json) is Ok(schema) else {
    fail("expected valid protocol schema")
  }
  let swift = @codegen.emit_protocol_swift(schema)
  assert_true(swift.contains("enum DengUiTone: String, Codable, Equatable, Sendable"))
  assert_true(swift.contains("case `default`"))
  assert_true(swift.contains("public enum DengUiDateMode: String, Codable, Equatable, Sendable"))
  assert_true(swift.contains("case dateTime = \"date_time\""))
  assert_true(swift.contains("enum DengUiKeyModifier: String, Codable, Equatable, Hashable, Sendable"))
  assert_true(swift.contains("static func isValidSvgPath(_ d: String) -> Bool"))
  assert_true(swift.contains("static func isValidAssetPath(_ path: String) -> Bool"))
  assert_true(swift.contains("static func isValidDateValue(_ raw: String, mode: DengUiDateMode) -> Bool"))
  assert_true(swift.contains("static func applyValuesPatchJSON(_ values: [String: JSONValue], to prev: JSONValue) -> JSONValue"))
  assert_true(swift.contains("case \"text_field\", \"text_area\":"))
}

///|
test "emit_protocol_kotlin generates enums with fallback/strict errors and CoW patcher" {
  guard @codegen.parse_protocol_schema(sample_protocol_schema_json) is Ok(schema) else {
    fail("expected valid protocol schema")
  }
  let kt = @codegen.emit_protocol_kotlin(schema)
  assert_true(kt.contains("package ai.dengui.android"))
  assert_true(kt.contains("entries.firstOrNull { it.wire == wire } ?: Default"))
  assert_true(kt.contains("throw IllegalArgumentException(\"Unknown UiDateMode: $wire\")"))
  assert_true(kt.contains("private fun patchJsonSectionArrayCow("))
  assert_true(kt.contains("values.has(\"\\$title\")"))
  assert_true(kt.contains("values.has(\"$id.\\$subtitle\")"))
  assert_true(kt.contains("\"text_field\", \"text_area\" ->"))
}

///|
test "emit_protocol_js and emit_protocol_dts generate matching Web protocol" {
  guard @codegen.parse_protocol_schema(sample_protocol_schema_json) is Ok(schema) else {
    fail("expected valid protocol schema")
  }
  let js = @codegen.emit_protocol_js(schema)
  assert_true(js.contains("export const BUILTIN_ICON_NAMES = Object.freeze(['sparkles', 'home', 'settings']);"))
  assert_true(js.contains("export function isValidSvgPath(d)"))
  assert_true(js.contains("export function isValidAssetPath(src)"))
  assert_true(js.contains("export function isValidDateValue(raw, mode)"))
  assert_true(js.contains("export function applyValuesPatchToScreen(prev, values)"))
  assert_true(js.contains("item.kind === 'text_field' || item.kind === 'text_area'"))

  let dts = @codegen.emit_protocol_dts(schema)
  assert_true(dts.contains("export type DengUiTone = \"default\" | \"secondary\" | \"accent\";"))
  assert_true(dts.contains("export type DengUiBuiltinIcon = \"sparkles\" | \"home\" | \"settings\";"))
  assert_true(dts.contains("export function applyValuesPatchToScreen<T>"))
}

///|
test "emit_protocol emits DTOs and binary enum ordinals across Swift, Kotlin, and Web" {
  let json_with_dto =
    #|{
    #|  "version": 1,
    #|  "name": "DengSemanticProtocol",
    #|  "enums": [
    #|    { "name": "DengUiTone", "cases": ["default", "positive"], "fallback": "default" }
    #|  ],
    #|  "icons": { "builtin": ["home", "settings"], "svg_max_length": 2048, "asset_max_length": 512 },
    #|  "date_validation": { "min_year": 1, "max_year": 9999 },
    #|  "values_patch": {
    #|    "screen_title_key": "$title",
    #|    "items": [{ "kinds": ["row"], "fields": [{ "suffix": "", "target": "title", "transform": "raw" }] }]
    #|  },
    #|  "dtos": [
    #|    {
    #|      "name": "DengUiFocus",
    #|      "kotlin_immutable": true,
    #|      "swift_custom_init": true,
    #|      "fields": [
    #|        { "name": "id", "type": "string", "slot_id": true },
    #|        { "name": "seq", "type": "int", "exact_int": true, "min": 1 }
    #|      ]
    #|    }
    #|  ]
    #|}
  guard @codegen.parse_protocol_schema(json_with_dto) is Ok(schema) else {
    fail("expected valid schema with dto")
  }
  let swift = @codegen.emit_protocol_swift(schema)
  assert_true(swift.contains("var binaryOrdinal: UInt8"))
  assert_true(swift.contains("static func fromBinaryOrdinal(_ ordinal: UInt8)"))
  assert_true(swift.contains("static func builtinIcon(at ordinal: UInt8)"))
  assert_true(swift.contains("struct DengUiFocus: Codable, Equatable, Sendable"))
  assert_true(swift.contains("seq >= 1"))

  let kt = @codegen.emit_protocol_kotlin(schema)
  assert_true(kt.contains("val binaryOrdinal: Int"))
  assert_true(kt.contains("fun fromBinaryOrdinal(ordinal: Int): DengUiTone"))
  assert_true(kt.contains("fun builtinIconAt(ordinal: Int): String?"))
  assert_true(kt.contains("data class DengUiFocus("))
  assert_true(kt.contains("require("))

  let js = @codegen.emit_protocol_js(schema)
  assert_true(js.contains("export const ENUM_CASES"))
  assert_true(js.contains("export function enumFromOrdinal(name, ordinal)"))
  assert_true(js.contains("export function builtinIconAt(ordinal)"))

  let dts = @codegen.emit_protocol_dts(schema)
  assert_true(dts.contains("export interface DengUiFocus"))
}

///|
test "emit_protocol handles array fields, non_empty checks, and string defaults" {
  let json_with_arrays =
    #|{
    #|  "version": 1,
    #|  "name": "DengSemanticProtocol",
    #|  "enums": [],
    #|  "icons": { "builtin": ["home"], "svg_max_length": 2048, "asset_max_length": 512 },
    #|  "date_validation": { "min_year": 1, "max_year": 9999 },
    #|  "values_patch": {
    #|    "screen_title_key": "$title",
    #|    "items": [{ "kinds": ["row"], "fields": [{ "suffix": "", "target": "title", "transform": "raw" }] }]
    #|  },
    #|  "dtos": [
    #|    {
    #|      "name": "DengUiPopover",
    #|      "kotlin_immutable": true,
    #|      "fields": [
    #|        { "name": "id", "type": "string", "non_empty": true },
    #|        { "name": "anchorId", "wire": "anchor_id", "type": "string", "non_empty": true },
    #|        { "name": "edge", "type": "string", "default": "bottom" },
    #|        { "name": "sections", "type": "[DengUiSection]" },
    #|        { "name": "tags", "type": "[string]?" }
    #|      ]
    #|    }
    #|  ]
    #|}
  guard @codegen.parse_protocol_schema(json_with_arrays) is Ok(schema) else {
    fail("expected valid schema with array dto fields")
  }
  let swift = @codegen.emit_protocol_swift(schema)
  assert_true(swift.contains("let sections: [DengUiSection]"))
  assert_true(swift.contains("let tags: [String]?"))
  assert_true(swift.contains("try c.decodeIfPresent(String.self, forKey: .edge) ?? \"bottom\""))
  assert_true(swift.contains("guard !id.isEmpty, !anchorId.isEmpty else"))

  let kt = @codegen.emit_protocol_kotlin(schema)
  assert_true(kt.contains("val sections: List<DengUiSection>,"))
  assert_true(kt.contains("val tags: List<String>? = null,"))
  assert_true(kt.contains("require(id.isNotEmpty() && anchorId.isNotEmpty())"))
  assert_true(kt.contains("obj.optString(\"edge\", \"bottom\")"))
  assert_true(kt.contains("DengUiSection.fromJson(arr.getJSONObject(idx))"))
  assert_true(kt.contains("arr.getString(idx)"))

  let dts = @codegen.emit_protocol_dts(schema)
  assert_true(dts.contains("export interface DengUiSection"))
  assert_true(dts.contains("sections: DengUiSection[];"))
  assert_true(dts.contains("tags: string[] | null;"))
}

///|
test "protocol emitters emit DGW2 node, modifier, host_var, and a11y enum ordinals" {
  let raw =
    #|{
    #|  "version": 1,
    #|  "name": "DengSemanticProtocol",
    #|  "enums": [
    #|    { "name": "DengUiNodeKind", "cases": ["column", "row", "overlay", "wrap", "scroll", "pager", "refresh", "spacer", "text", "image", "custom", "item"], "fallback": "item" },
    #|    { "name": "DengUiModifierCurve", "cases": ["linear", "ease_in", "ease_out", "ease_in_out", "spring"], "fallback": "spring" },
    #|    { "name": "DengUiHostSourceKind", "cases": ["gesture", "scroll", "geometry", "interaction", "clock"], "fallback": "clock" },
    #|    { "name": "DengUiA11yRole", "cases": ["button", "header", "link", "image", "summary"], "fallback": "summary" }
    #|  ],
    #|  "icons": { "builtin": ["home"], "svg_max_length": 4096, "asset_max_length": 128 },
    #|  "date_validation": { "min_year": 1900, "max_year": 2100 },
    #|  "values_patch": { "screen_title_key": "$title", "items": [{ "kinds": ["row"], "fields": [{ "suffix": "", "target": "title", "transform": "raw" }] }] },
    #|  "dtos": []
    #|}
  let schema = match @codegen.parse_protocol_schema(raw) {
    Ok(s) => s
    Err(e) => fail(e)
  }
  let swift = @codegen.emit_protocol_swift(schema)
  assert_true(swift.contains("enum DengUiNodeKind:"))
  assert_true(swift.contains("case .custom: return 10"))
  assert_true(swift.contains("case .item: return 11"))
  assert_true(swift.contains("case .spring: return 4"))
  assert_true(swift.contains("case .clock: return 4"))
  assert_true(swift.contains("case .summary: return 4"))

  let kt = @codegen.emit_protocol_kotlin(schema)
  assert_true(kt.contains("enum class DengUiNodeKind("))
  assert_true(kt.contains("Item(\"item\", 11)"))
  assert_true(kt.contains("Spring(\"spring\", 4)"))
  assert_true(kt.contains("Clock(\"clock\", 4)"))
  assert_true(kt.contains("Summary(\"summary\", 4)"))

  let js = @codegen.emit_protocol_js(schema)
  assert_true(js.contains("DengUiNodeKind: Object.freeze(['column', 'row', 'overlay', 'wrap', 'scroll', 'pager', 'refresh', 'spacer', 'text', 'image', 'custom', 'item'])"))
  assert_true(js.contains("DengUiA11yRole: Object.freeze(['button', 'header', 'link', 'image', 'summary'])"))
}
