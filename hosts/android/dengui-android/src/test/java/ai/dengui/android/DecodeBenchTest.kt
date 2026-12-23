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

  private fun makeDgw2ScreenFrame(rev: Int, itemCount: Int): ByteArray {
    val strings = ArrayList<String>()
    val strIdx = HashMap<String, Int>()
    fun intern(s: String): Int = strIdx.getOrPut(s) {
      val idx = strings.size
      strings.add(s)
      idx
    }
    fun writeVarint(out: ByteArrayOutputStream, value: Int) {
      var v = value
      while ((v and 0x7F.inv()) != 0) {
        out.write((v and 0x7F) or 0x80)
        v = v ushr 7
      }
      out.write(v)
    }
    fun writeLe32(out: ByteArrayOutputStream, v: Int) {
      out.write(v and 0xFF)
      out.write((v ushr 8) and 0xFF)
      out.write((v ushr 16) and 0xFF)
      out.write((v ushr 24) and 0xFF)
    }
    fun writeLe16(out: ByteArrayOutputStream, v: Int) {
      out.write(v and 0xFF)
      out.write((v ushr 8) and 0xFF)
    }
    fun writeF64(out: ByteArrayOutputStream, d: Double) {
      val bits = java.lang.Double.doubleToRawLongBits(d)
      for (i in 0 until 8) out.write(((bits ushr (i * 8)) and 0xFFL).toInt())
    }
    fun writeTlv(out: ByteArrayOutputStream, tag: Int, payload: ByteArray) {
      out.write(tag)
      writeLe32(out, payload.size)
      out.write(payload)
    }

    val body = ByteArrayOutputStream(itemCount * 24)
    writeVarint(body, intern("main"))
    writeVarint(body, intern("bench-orders"))
    body.write(0); writeVarint(body, intern("Orders"))
    body.write(0)
    writeLe16(body, 0)
    writeVarint(body, 2)
    writeVarint(body, intern("orders")); body.write(0)
    writeVarint(body, itemCount)
    body.write(1); body.write(1)
    writeVarint(body, intern("volume"))
    body.write(0); writeVarint(body, intern("Volume"))
    writeF64(body, 25.0); writeF64(body, 0.0); writeF64(body, 100.0); writeF64(body, 1.0)
    body.write(0); writeVarint(body, intern("25%"))
    for (i in 1 until itemCount) {
      body.write(0); body.write(3)
      writeVarint(body, intern("row_$i"))
      body.write(0); writeVarint(body, intern("Order #$i"))
      body.write(0)
      body.write(0); writeVarint(body, intern("Desk ${i % 8}"))
      body.write(0); writeVarint(body, intern("$${100 + i}"))
    }
    writeVarint(body, intern("untouched")); body.write(0)
    writeVarint(body, 1)
    body.write(0); body.write(2)
    writeVarint(body, intern("version"))
    body.write(0); writeVarint(body, intern("Version"))
    body.write(0)
    body.write(0); writeVarint(body, intern("1.0.0"))
    writeVarint(body, 0)

    val strTbl = ByteArrayOutputStream()
    writeVarint(strTbl, strings.size)
    for (s in strings) {
      val b = s.toByteArray(Charsets.UTF_8)
      writeVarint(strTbl, b.size)
      strTbl.write(b)
    }

    val out = ByteArrayOutputStream()
    out.write(byteArrayOf(0x44, 0x47, 0x57, 0x32, 2, 1, 3, 0))
    writeTlv(out, 0x0A, strTbl.toByteArray())
    val revBuf = ByteArrayOutputStream(4); writeLe32(revBuf, rev)
    writeTlv(out, 0x01, revBuf.toByteArray())
    writeTlv(out, 0x0C, body.toByteArray())
    return out.toByteArray()
  }

  private fun makeDgw2PatchFrame(rev: Int, volume: Double, label: String): ByteArray {
    fun writeVarint(out: ByteArrayOutputStream, value: Int) {
      var v = value
      while ((v and 0x7F.inv()) != 0) {
        out.write((v and 0x7F) or 0x80)
        v = v ushr 7
      }
      out.write(v)
    }
    fun writeLe32(out: ByteArrayOutputStream, v: Int) {
      out.write(v and 0xFF)
      out.write((v ushr 8) and 0xFF)
      out.write((v ushr 16) and 0xFF)
      out.write((v ushr 24) and 0xFF)
    }
    fun writeF64(out: ByteArrayOutputStream, d: Double) {
      val bits = java.lang.Double.doubleToRawLongBits(d)
      for (i in 0 until 8) out.write(((bits ushr (i * 8)) and 0xFFL).toInt())
    }
    fun writeTlv(out: ByteArrayOutputStream, tag: Int, payload: ByteArray) {
      out.write(tag)
      writeLe32(out, payload.size)
      out.write(payload)
    }
    val strTbl = ByteArrayOutputStream()
    val strs = listOf("main", "volume", label)
    writeVarint(strTbl, strs.size)
    for (s in strs) {
      val b = s.toByteArray(Charsets.UTF_8)
      writeVarint(strTbl, b.size)
      strTbl.write(b)
    }
    val revBuf = ByteArrayOutputStream(4); writeLe32(revBuf, rev)
    val body = ByteArrayOutputStream(32)
    writeVarint(body, 0)
    writeVarint(body, 2)
    body.write(0x08); writeVarint(body, 1); writeF64(body, volume)
    body.write(0x09); writeVarint(body, 1); body.write(1); body.write(0); writeVarint(body, 2)
    val out = ByteArrayOutputStream()
    out.write(byteArrayOf(0x44, 0x47, 0x57, 0x32, 2, 1, 3, 0))
    writeTlv(out, 0x0A, strTbl.toByteArray())
    writeTlv(out, 0x01, revBuf.toByteArray())
    writeTlv(out, 0x0D, body.toByteArray())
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
    var binScreen = DengUiScreen.Empty
    val binSlots = DengSlotStore()
    val unsub = core.observeScreenBinary(
      "main",
      onScreen = { next -> binSlots.syncFrom(next); binScreen = next },
      onPatch = { patch ->
        if (patch.hasListOps) {
          binScreen = binScreen.applyBinaryPatch(patch)
          binSlots.syncFrom(binScreen)
        } else {
          binSlots.applyBinaryPatch(patch)
        }
      },
      onClear = { binSlots.reset(); binScreen = DengUiScreen.Empty },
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

    val dgw2Frames = (0 until fullIters).map { i -> makeDgw2ScreenFrame(50 + i, 500) }
    core.applyBinaryStep(dgw2Frames[0], scheduleEffects = false)
    assertEquals(500, binScreen.sections[0].items.size)
    val dgw2FullStartNs = System.nanoTime()
    for (i in 0 until fullIters) {
      core.applyBinaryStep(dgw2Frames[i], scheduleEffects = false)
    }
    val dgw2FullAvgMs = (System.nanoTime() - dgw2FullStartNs) / 1_000_000.0 / fullIters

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

    val dgw2PatchFrames = (0 until patchIters).map { i ->
      val v = (i % 100) + 1
      makeDgw2PatchFrame(500 + i, v.toDouble(), "$v%")
    }
    val dgw2PatchStartNs = System.nanoTime()
    for (i in 0 until patchIters) {
      core.applyBinaryStep(dgw2PatchFrames[i], scheduleEffects = false)
    }
    val dgw2PatchAvgMs = (System.nanoTime() - dgw2PatchStartNs) / 1_000_000.0 / patchIters
    assertEquals(100.0, binSlots.cell("volume").numberValue ?: Double.NaN, 0.0)

    println(
      String.format(
        "[bench:android] full_500_json_ms=%.3f full_500_dgw2_ms=%.3f values_patch_json_ms=%.3f values_patch_dgw1_ms=%.3f values_patch_dgw2_ms=%.3f",
        fullAvgMs, dgw2FullAvgMs, jsonPatchAvgMs, binPatchAvgMs, dgw2PatchAvgMs,
      )
    )
    unsub()
    core.close()
  }
}
