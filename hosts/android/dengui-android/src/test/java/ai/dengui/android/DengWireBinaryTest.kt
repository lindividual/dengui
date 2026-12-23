package ai.dengui.android

import android.content.ContextWrapper
import java.io.File
import java.util.Base64
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Test

class DengWireBinaryTest {
  private fun loadFixture(): JSONObject =
    JSONObject(File("../../../testing/conformance/wire_binary_v1.json").readText())

  private fun b64(s: String): ByteArray = Base64.getDecoder().decode(s)

  @Test fun goldenBinaryFramesAndDengCoreIntegration() {
    val fixture = loadFixture()
    val frames = fixture.getJSONObject("frames")
    val exp = fixture.getJSONObject("expected")

    val snapBytes = b64(frames.getString("snapshot"))
    val patchBytes = b64(frames.getString("patch"))
    val errBytes = b64(frames.getString("error"))
    val pageBytes = b64(frames.getString("row_page"))
    val pageErrBytes = b64(frames.getString("row_page_error"))

    val snap = DengBinaryWire.decodeStep(snapBytes)
    assertTrue(snap.ok)
    assertEquals(exp.getInt("snapshot_rev"), snap.rev)
    assertTrue(snap.changed)
    assertEquals(2, snap.slices.size)

    val err = DengBinaryWire.decodeStep(errBytes)
    assertFalse(err.ok)
    assertEquals(exp.getString("error_message"), err.error)

    val core = DengCore(
      initial = JSONObject().put("step", -1),
      decodeViewModel = { it },
      effectRuntime = EffectRuntime(ContextWrapper(null)),
    )
    core.applyBinaryStep(snapBytes)
    assertEquals(exp.getInt("snapshot_rev"), core.rev.value)
    assertEquals(exp.getInt("snapshot_step"), core.viewModel.value.getInt("step"))
    val snapMain = core.slices.value["main"] as JSONObject
    assertEquals(exp.getString("snapshot_title"), snapMain.getJSONObject("title").getString("text"))

    val patch = DengBinaryWire.decodeStep(patchBytes)
    assertTrue(patch.ok)
    assertEquals(exp.getInt("patch_pending_effects"), patch.pendingEffects)
    assertEquals(1, patch.effects.size)

    core.applyBinaryStep(patchBytes, scheduleEffects = false)
    assertEquals(exp.getInt("patch_rev"), core.rev.value)
    assertEquals(exp.getInt("patch_step"), core.viewModel.value.getInt("step"))
    assertEquals(exp.getInt("patch_pending_effects"), core.pendingEffects.value)
    val patchedMain = core.slices.value["main"] as JSONObject
    assertEquals(exp.getString("patch_title"), patchedMain.getJSONObject("title").getString("text"))
    val slider = patchedMain.getJSONArray("sections").getJSONObject(0).getJSONArray("items").getJSONObject(0)
    assertEquals(exp.getDouble("patch_volume"), slider.getDouble("value"), 0.0)
    assertEquals(exp.getString("patch_volume_label"), slider.getJSONObject("label").getString("text"))

    val page = core.decodeBinaryRowPage(pageBytes)
    assertTrue(page.getBoolean("ok"))
    assertEquals(exp.getInt("row_page_rev"), page.getInt("rev"))
    assertEquals(exp.getInt("row_page_generation"), page.getInt("generation"))
    assertEquals(exp.getInt("row_page_offset"), page.getInt("offset"))
    assertEquals(exp.getInt("row_page_total"), page.getInt("total"))
    assertEquals(exp.getInt("row_page_next_offset"), page.getInt("next_offset"))
    assertEquals(2, page.getJSONArray("items").length())

    val pageErr = core.decodeBinaryRowPage(pageErrBytes)
    assertFalse(pageErr.getBoolean("ok"))
    assertEquals(exp.getString("row_page_error_message"), pageErr.getString("error"))
    core.close()
  }

  @Test fun malformedBinaryFramesRejected() {
    assertThrows(IllegalArgumentException::class.java) { DengBinaryWire.decodeStep(ByteArray(0)) }
    assertThrows(IllegalArgumentException::class.java) {
      DengBinaryWire.decodeStep("NOPE\u0001\u0001\u0002\u0000".toByteArray(Charsets.ISO_8859_1))
    }
    assertThrows(IllegalArgumentException::class.java) {
      DengBinaryWire.decodeRowPage(byteArrayOf(0x44, 0x47, 0x57, 0x31, 0x02, 0x02, 0x02, 0x00))
    }
  }
}
