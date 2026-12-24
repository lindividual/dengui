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
test "parse_schema rejects duplicate slot_id" {
  let dup_json =
    #|{
    #|  "name": "DupSlots",
    #|  "slot_view_models": [
    #|    { "name": "A", "slot_id": "same", "slice": "s1", "fields": [{ "name": "x", "type": "int" }] },
    #|    { "name": "B", "slot_id": "same", "slice": "s2", "fields": [{ "name": "y", "type": "int" }] }
    #|  ]
    #|}
  match @codegen.parse_schema(dup_json) {
    Err(msg) => assert_true(msg.contains("duplicate slot_id"))
    Ok(_) => fail("expected duplicate slot_id error")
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
  assert_true(swift.contains("struct WaveSlotViewModel: Codable, Equatable, Sendable"))
  assert_true(swift.contains("static func applySliceJSON"))
  assert_true(swift.contains("enum WaveSlotTrigger: Sendable"))
  assert_true(swift.contains("case setPhase(phase: Double)"))

  let kt = @codegen.emit_slots_kotlin(schema, package_name="org.dengui.hybridwave")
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
  assert_true(dts.contains("export type WaveKind = \"sine\" | \"square\" | \"sawtooth\";"))
  assert_true(dts.contains("export interface WaveSlotViewModel"))
  assert_true(dts.contains("emitSetPhase(phase: number): void;"))
}
