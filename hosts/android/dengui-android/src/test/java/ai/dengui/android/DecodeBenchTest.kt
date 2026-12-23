package ai.dengui.android

import android.content.ContextWrapper
import java.io.ByteArrayOutputStream
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertSame
import org.junit.Test

/**
 * Microbenchmark suite for Android host decode and COW `$values` patch hot paths.
 * Run with: `./gradlew :dengui-android:testDebugUnitTest --tests ai.dengui.android.DecodeBenchTest`
 */
class DecodeBenchTest {
  private fun makeScreenJson(itemCount: Int): String {
    val sb = StringBuilder(itemCount * 160)
    sb.append("""{"id":"bench-orders","title":{"kind":"literal","text":"Orders"},"title_mode":"large","sections":[{"id":"orders","items":[""")
    sb.append("""{"kind":"slider","id":"volume","title":{"kind":"literal","text":"Volume"},"value":25.0,"min":0.0,"max":100.0,"step":1.0,"label":{"kind":"literal","text":"25%"},"disabled":false}""")
    for (i in 1 until itemCount) {
      sb.append(""",""")
      sb.append("""{"kind":"row","id":"row_$i","title":{"kind":"literal","text":"Order #$i"},"subtitle":{"kind":"literal","text":"Desk ${i % 8}"},"value":{"kind":"literal","text":"$${100 + i}"},"tone":"default","accessory":{"kind":"none"},"disabled":false,"actions":[]}""")
    }
    sb.append("""]},{"id":"untouched","items":[{"kind":"row","id":"version","title":{"kind":"literal","text":"Version"},"value":{"kind":"literal","text":"1.0.0"},"tone":"default","accessory":{"kind":"none"},"disabled":false,"actions":[]}]}],"sheets":[]}""")
    return sb.toString()
  }

  private fun makeStepJson(rev: Int, sliceJson: String): String =
    """{"version":2,"ok":true,"rev":$rev,"changed":true,"view_model":{"step":$rev},"effects":[],"pending_effects":0,"sub_ops":[],"active_subscriptions":0,"changed_slices":["main"],"slices":{"main":$sliceJson}}"""

  private fun makeBinaryStepFrame(rev: Int, sliceKey: String, sliceJson: String): ByteArray {
    val out = ByteArrayOutputStream()
    fun writeLe32(v: Int) {
      out.write(v and 0xFF)
      out.write((v ushr 8) and 0xFF)
      out.write((v ushr 16) and 0xFF)
      out.write((v ushr 24) and 0xFF)
    }
    fun writeLe16(v: Int) {
      out.write(v and 0xFF)
      out.write((v ushr 8) and 0xFF)
    }
    out.write(byteArrayOf(0x44, 0x47, 0x57, 0x31, 1, 1, 3, 0)) // DGW1 v1 StepReply OK|CHANGED
    // TAG_REV = 0x01
    out.write(0x01)
    writeLe32(4)
    writeLe32(rev)
    // TAG_SLICE_ENTRY = 0x05
    val keyBytes = sliceKey.toByteArray(Charsets.UTF_8)
    val valBytes = sliceJson.toByteArray(Charsets.UTF_8)
    out.write(0x05)
    writeLe32(2 + keyBytes.size + valBytes.size)
    writeLe16(keyBytes.size)
    out.write(keyBytes)
    out.write(valBytes)
    return out.toByteArray()
  }

  @Test fun decodeAndValuesPatchMicrobenchmarks() {
    val screenJson = makeScreenJson(500)
    val fullStepJson = makeStepJson(1, screenJson)

    val core = DengCore(
      initial = JSONObject().put("step", 0),
      decodeViewModel = { it },
      effectRuntime = EffectRuntime(ContextWrapper(null)),
    )
    core.applyStepJson(fullStepJson)
    val initialMain = core.slices.value["main"] as JSONObject
    assertEquals(500, initialMain.getJSONArray("sections").getJSONObject(0).getJSONArray("items").length())
    val untouchedBefore = initialMain.getJSONArray("sections").getJSONObject(1)

    val fullIters = 20
    val fullStartNs = System.nanoTime()
    for (i in 0 until fullIters) {
      core.applyStepJson(makeStepJson(2 + i, screenJson))
    }
    val fullAvgMs = (System.nanoTime() - fullStartNs) / 1_000_000.0 / fullIters

    val beforePatchMain = core.slices.value["main"] as JSONObject
    val untouchedRef = beforePatchMain.getJSONArray("sections").getJSONObject(1)

    val patchIters = 100
    val jsonPatchStartNs = System.nanoTime()
    for (i in 0 until patchIters) {
      val v = (i % 100) + 1
      val patchSlice = """{"${'$'}values":{"volume":$v.0,"volume.${'$'}label":"$v%"}}"""
      core.applyStepJson(makeStepJson(100 + i, patchSlice))
    }
    val jsonPatchAvgMs = (System.nanoTime() - jsonPatchStartNs) / 1_000_000.0 / patchIters

    val afterJsonPatch = core.slices.value["main"] as JSONObject
    assertSame(untouchedRef, afterJsonPatch.getJSONArray("sections").getJSONObject(1))

    val binPatchStartNs = System.nanoTime()
    for (i in 0 until patchIters) {
      val v = (i % 100) + 1
      val patchSlice = """{"${'$'}values":{"volume":$v.0,"volume.${'$'}label":"$v%"}}"""
      core.applyBinaryStep(makeBinaryStepFrame(300 + i, "main", patchSlice), scheduleEffects = false)
    }
    val binPatchAvgMs = (System.nanoTime() - binPatchStartNs) / 1_000_000.0 / patchIters

    val afterBinPatch = core.slices.value["main"] as JSONObject
    assertSame(untouchedRef, afterBinPatch.getJSONArray("sections").getJSONObject(1))
    val slider = afterBinPatch.getJSONArray("sections").getJSONObject(0).getJSONArray("items").getJSONObject(0)
    assertEquals(100.0, slider.getDouble("value"), 0.0)
    assertEquals(untouchedBefore.getString("id"), afterBinPatch.getJSONArray("sections").getJSONObject(1).getString("id"))

    println(
      String.format(
        "[bench:android] full_500_json_ms=%.3f values_patch_json_ms=%.3f values_patch_dgw1_ms=%.3f",
        fullAvgMs, jsonPatchAvgMs, binPatchAvgMs,
      )
    )
    core.close()
  }
}
