///|
let wave_slot_schema_json : String =
  #|{
  #|  "name": "HybridWave",
  #|  "enums": [
  #|    { "name": "WaveKind", "cases": ["sine", "square", "sawtooth"] }
  #|  ],
  #|  "slot_view_models": [
  #|    {
  #|      "name": "WaveSlot",
  #|      "slot_id": "oscilloscope",
  #|      "slice": "wave",
  #|      "fields": [
  #|        { "name": "freq", "type": "double" },
  #|        { "name": "amp", "type": "double" },
  #|        { "name": "phase", "type": "double" },
  #|        { "name": "kind", "type": "WaveKind" },
  #|        { "name": "playing", "type": "bool" },
  #|        { "name": "samples", "type": "array<double>" }
  #|      ],
  #|      "triggers": [
  #|        { "name": "SetPhase", "fields": [{ "name": "phase", "type": "double" }] },
  #|        { "name": "ResetPhase", "fields": [] }
  #|      ]
  #|    }
  #|  ]
  #|}

///|
let rich_slot_schema_json : String =
  #|{
  #|  "name": "RichSlots",
  #|  "enums": [
  #|    { "name": "ChartMode", "cases": ["line", "bar"] }
  #|  ],
  #|  "slot_view_models": [
  #|    {
  #|      "name": "ChartSlot",
  #|      "slot_id": "chart_canvas",
  #|      "slice": "chart",
  #|      "fields": [
  #|        { "name": "title", "type": "string" },
  #|        { "name": "count", "type": "int" },
  #|        { "name": "active", "type": "bool" },
  #|        { "name": "mode", "type": "ChartMode" },
  #|        { "name": "subtitle", "type": "optional<string>" },
  #|        { "name": "labels", "type": "array<string>" },
  #|        { "name": "buckets", "type": "array<int>" }
  #|      ],
  #|      "triggers": [
  #|        {
  #|          "name": "SelectPoint",
  #|          "fields": [
  #|            { "name": "index", "type": "int" },
  #|            { "name": "label", "type": "string" }
  #|          ]
  #|        }
  #|      ]
  #|    }
  #|  ]
  #|}

///|
test "parse_schema parses slot_view_models reusing FieldType and EnumDef" {
  let schema = match @codegen.parse_schema(wave_slot_schema_json) {
    Ok(s) => s
    Err(e) => fail("unexpected parse error: \{e}")
  }
  assert_eq(schema.name, "HybridWave")
  assert_eq(schema.slot_view_models.length(), 1)
  let svm = schema.slot_view_models[0]
  assert_eq(svm.name, "WaveSlot")
  assert_eq(svm.slot_id, "oscilloscope")
  assert_eq(svm.slice, "wave")
  assert_eq(svm.fields.length(), 6)
  assert_eq(svm.triggers.length(), 2)
}

///|
test "parse_schema rejects duplicate slot_id and malformed slot_view_models" {
  let bad_inputs : Array[(String, String)] = [
    (
      "{\"name\":\"DupSlots\",\"slot_view_models\":[{\"name\":\"A\",\"slot_id\":\"same\",\"slice\":\"s1\",\"fields\":[{\"name\":\"x\",\"type\":\"int\"}]},{\"name\":\"B\",\"slot_id\":\"same\",\"slice\":\"s2\",\"fields\":[{\"name\":\"y\",\"type\":\"int\"}]}]}",
      "duplicate slot_id",
    ),
    ("{\"name\":\"Bad\",\"slot_view_models\":\"nope\"}", "slot_view_models"),
    (
      "{\"name\":\"Bad\",\"slot_view_models\":[{\"name\":\"\",\"slot_id\":\"a\",\"slice\":\"s\",\"fields\":[]}]}",
      "name",
    ),
    (
      "{\"name\":\"Bad\",\"slot_view_models\":[{\"name\":\"A\",\"slot_id\":\"\",\"slice\":\"s\",\"fields\":[]}]}",
      "slot_id",
    ),
    (
      "{\"name\":\"Bad\",\"slot_view_models\":[{\"name\":\"A\",\"slot_id\":\"a\",\"slice\":\"\",\"fields\":[]}]}",
      "slice",
    ),
  ]
  for pair in bad_inputs {
    match @codegen.parse_schema(pair.0) {
      Err(msg) =>
        assert_true(
          msg.contains(pair.1),
          msg="expected '\{pair.1}' in '\{msg}'",
        )
      Ok(_) => fail("expected error '\{pair.1}' for input: \{pair.0}")
    }
  }
}

///|
test "emit_slots generates MoonBit, Swift, Kotlin, JS, and d.ts with $values patch" {
  let schema = match @codegen.parse_schema(wave_slot_schema_json) {
    Ok(s) => s
    Err(e) => fail("unexpected parse error: \{e}")
  }

  let mbt = @codegen.emit_slots_moonbit(schema)
  assert_true(mbt.contains("pub(all) struct WaveSlotViewModel"))
  assert_true(mbt.contains("pub fn WaveSlotViewModel::diff_values_patch"))
  assert_true(mbt.contains("if self.samples != prev.samples"))
  assert_true(mbt.contains("pub(all) enum WaveSlotTrigger"))

  let swift = @codegen.emit_slots_swift(schema)
  assert_true(
    swift.contains("struct WaveSlotViewModel: Codable, Equatable, Sendable"),
  )
  assert_true(swift.contains("static func applySliceJSON"))
  assert_true(swift.contains("enum WaveSlotTrigger: Sendable"))
  assert_true(swift.contains("case setPhase(phase: Double)"))

  let kt = @codegen.emit_slots_kotlin(
    schema,
    package_name="org.dengui.hybridwave",
  )
  assert_true(kt.contains("package org.dengui.hybridwave"))
  assert_true(kt.contains("data class WaveSlotViewModel"))
  assert_true(kt.contains("fun applySliceJson"))
  assert_true(kt.contains("sealed interface WaveSlotTrigger"))
  assert_true(kt.contains("data class SetPhase(val phase: Double)"))

  let js = @codegen.emit_slots_js(schema)
  assert_true(js.contains("export function applyWaveSlotSlice"))
  assert_true(js.contains("export function createWaveSlotTriggers"))
  assert_true(js.contains("emitSetPhase(phase)"))

  let dts = @codegen.emit_slots_dts(schema)
  assert_true(
    dts.contains("export type WaveKind = \"sine\" | \"square\" | \"sawtooth\";"),
  )
  assert_true(dts.contains("export interface WaveSlotViewModel"))
  assert_true(dts.contains("emitSetPhase(phase: number): void;"))
}

///|
test "emit_slots covers string, int, optional, and array fields across all emitters" {
  let schema = match @codegen.parse_schema(rich_slot_schema_json) {
    Ok(s) => s
    Err(e) => fail("unexpected parse error: \{e}")
  }
  let mbt = @codegen.emit_slots_moonbit(schema)
  assert_true(mbt.contains("pub(all) struct ChartSlotViewModel"))
  assert_true(mbt.contains("SelectPoint(Int32, String)"))

  let swift = @codegen.emit_slots_swift(schema)
  assert_true(swift.contains("struct ChartSlotViewModel"))
  assert_true(swift.contains("case selectPoint(index: Int32, label: String)"))

  let kt = @codegen.emit_slots_kotlin(schema, package_name="org.dengui.rich")
  assert_true(kt.contains("data class ChartSlotViewModel"))
  assert_true(
    kt.contains("data class SelectPoint(val index: Int, val label: String)"),
  )

  let js = @codegen.emit_slots_js(schema)
  assert_true(js.contains("export function applyChartSlotSlice"))
  assert_true(js.contains("emitSelectPoint(index, label)"))

  let dts = @codegen.emit_slots_dts(schema)
  assert_true(dts.contains("export interface ChartSlotViewModel"))
  assert_true(
    dts.contains("emitSelectPoint(index: number, label: string): void;"),
  )
}

///|
test "naming helpers convert snake, kebab, and pascal case" {
  assert_eq(@codegen.to_pascal_case("wave_slot"), "WaveSlot")
  assert_eq(@codegen.to_pascal_case("set-phase"), "SetPhase")
  assert_eq(@codegen.to_camel_case("slot_view_model"), "slotViewModel")
  assert_eq(@codegen.to_snake_case("WaveSlot"), "wave_slot")
  assert_eq(
    @codegen.parse_field_type("optional<array<int>>"),
    Ok(TOptional(TArray(TInt))),
  )
  assert_true(@codegen.parse_field_type("") is Err(_))
}
