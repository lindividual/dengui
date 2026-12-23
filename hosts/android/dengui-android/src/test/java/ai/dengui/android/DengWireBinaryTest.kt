package ai.dengui.android

import android.content.ContextWrapper
import java.io.ByteArrayOutputStream
import java.io.File
import java.util.Base64
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Test

class DengWireBinaryTest {
  private fun b64(s: String): ByteArray = Base64.getDecoder().decode(s)

  private fun makeDgw2RowPage(
    rev: Int,
    generation: Int,
    offset: Int,
    total: Int,
    nextOffset: Int,
    items: List<String>,
  ): ByteArray {
    val out = ByteArrayOutputStream()
    fun writeLe32(v: Int) {
      out.write(v and 0xFF)
      out.write((v ushr 8) and 0xFF)
      out.write((v ushr 16) and 0xFF)
      out.write((v ushr 24) and 0xFF)
    }
    out.write(byteArrayOf(0x44, 0x47, 0x57, 0x32, 2, 2, if (nextOffset >= 0) 3 else 2, 0))
    out.write(0x10)
    writeLe32(20)
    writeLe32(rev)
    writeLe32(generation)
    writeLe32(offset)
    writeLe32(total)
    writeLe32(nextOffset)
    for (item in items) {
      val bytes = item.toByteArray(Charsets.UTF_8)
      out.write(0x11)
      writeLe32(bytes.size)
      out.write(bytes)
    }
    return out.toByteArray()
  }

  private fun makeDgw2Error(message: String): ByteArray {
    val out = ByteArrayOutputStream()
    val bytes = message.toByteArray(Charsets.UTF_8)
    out.write(byteArrayOf(0x44, 0x47, 0x57, 0x32, 2, 3, 0, 0))
    out.write(0x1F)
    out.write(bytes.size and 0xFF)
    out.write((bytes.size ushr 8) and 0xFF)
    out.write((bytes.size ushr 16) and 0xFF)
    out.write((bytes.size ushr 24) and 0xFF)
    out.write(bytes)
    return out.toByteArray()
  }

  @Test fun malformedAndLegacyDgw1FramesRejected() {
    assertThrows(IllegalArgumentException::class.java) { DengBinaryWire.decodeStep(ByteArray(0)) }
    assertThrows(IllegalArgumentException::class.java) {
      DengBinaryWire.decodeStep("NOPE\u0002\u0001\u0002\u0000".toByteArray(Charsets.ISO_8859_1))
    }
    assertThrows(IllegalArgumentException::class.java) {
      DengBinaryWire.decodeStep(byteArrayOf(0x44, 0x47, 0x57, 0x31, 0x01, 0x01, 0x02, 0x00))
    }
    assertThrows(IllegalArgumentException::class.java) {
      DengBinaryWire.decodeStep(byteArrayOf(0x44, 0x47, 0x57, 0x32, 0x01, 0x01, 0x02, 0x00))
    }
    assertThrows(IllegalArgumentException::class.java) {
      DengBinaryWire.decodeRowPage(byteArrayOf(0x44, 0x47, 0x57, 0x31, 0x01, 0x02, 0x02, 0x00))
    }
    assertThrows(IllegalArgumentException::class.java) {
      DengBinaryWire.decodeRowPage(byteArrayOf(0x44, 0x47, 0x57, 0x32, 0x01, 0x02, 0x02, 0x00))
    }
  }

  @Test fun goldenDgw2FramesDecodeZeroJson() {
    val fixture = JSONObject(File("../../../testing/conformance/wire_binary_v2.json").readText())
    val frames = fixture.getJSONObject("frames")
    val exp = fixture.getJSONObject("expected")

    val snapBytes = b64(frames.getString("snapshot_screen"))
    val leafBytes = b64(frames.getString("patch_leaf"))
    val listsBytes = b64(frames.getString("patch_lists"))
    val errBytes = b64(frames.getString("error"))

    val errFrame = DengBinaryWire.decodeStep(errBytes)
    assertFalse(errFrame.ok)
    assertEquals(exp.getString("error_message"), errFrame.error)

    val core = DengCore(
      initial = JSONObject().put("step", -1),
      decodeViewModel = { it },
      effectRuntime = EffectRuntime(ContextWrapper(null)),
    )
    var currentScreen = DengUiScreen.Empty
    val slots = DengSlotStore()
    val unsub = core.observeScreenBinary(
      "main",
      onScreen = { next ->
        slots.syncFrom(next)
        currentScreen = next
      },
      onPatch = { patch ->
        if (patch.hasListOps) {
          currentScreen = currentScreen.applyBinaryPatch(patch)
          slots.syncFrom(currentScreen)
        } else {
          slots.applyBinaryPatch(patch)
        }
      },
      onClear = {
        slots.reset()
        currentScreen = DengUiScreen.Empty
      },
    )

    core.applyBinaryStep(snapBytes)
    assertEquals(exp.getInt("snapshot_rev"), core.rev.value)
    assertEquals(exp.getString("screen_id"), currentScreen.id)
    assertEquals(DengUiText.Literal(exp.getString("snapshot_title")), currentScreen.title)
    assertEquals(exp.getInt("snapshot_item_count"), currentScreen.sections[0].items.size)
    assertEquals(exp.getString("snapshot_row_source"), currentScreen.rowSource)

    core.applyBinaryStep(leafBytes)
    assertEquals(exp.getInt("patch_leaf_rev"), core.rev.value)
    assertEquals(DengUiText.Literal(exp.getString("patch_leaf_title")), slots.titleCell.title)
    assertEquals(exp.getString("patch_leaf_selected_row"), slots.selectedRow)
    assertEquals(DengUiText.Literal(exp.getString("patch_leaf_toast_message")), slots.toast?.message)
    assertEquals(exp.getDouble("patch_leaf_volume"), slots.cell("volume").numberValue ?: Double.NaN, 0.0)
    assertEquals(DengUiText.Literal(exp.getString("patch_leaf_volume_label")), slots.cell("volume").labelText)

    core.applyBinaryStep(listsBytes)
    assertEquals(exp.getInt("patch_lists_rev"), core.rev.value)
    val expectedIds = (0 until exp.getJSONArray("patch_lists_ids").length()).map {
      exp.getJSONArray("patch_lists_ids").getString(it)
    }
    assertEquals(expectedIds, currentScreen.sections[0].items.mapNotNull { it.itemKey })
    assertEquals(DengUiText.Literal(exp.getString("patch_lists_r1_title")), slots.cell("r-1").title)

    // DGW2 row page & error decoding
    val page = core.decodeBinaryRowPage(
      makeDgw2RowPage(
        rev = 2, generation = 2, offset = 0, total = 3, nextOffset = 2,
        items = listOf("""{"id":"r-0","n":1}""", """{"id":"r-1","n":2}"""),
      )
    )
    assertTrue(page.getBoolean("ok"))
    assertEquals(2, page.getInt("rev"))
    assertEquals(2, page.getInt("generation"))
    assertEquals(0, page.getInt("offset"))
    assertEquals(3, page.getInt("total"))
    assertEquals(2, page.getInt("next_offset"))
    assertEquals(2, page.getJSONArray("items").length())

    val pageErr = core.decodeBinaryRowPage(makeDgw2Error("stale row generation"))
    assertFalse(pageErr.getBoolean("ok"))
    assertEquals("stale row generation", pageErr.getString("error"))

    unsub()
    core.close()
  }
}
