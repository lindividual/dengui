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

  @Test fun nativeDgw2PickerMenuAndTableDecode() {
    val strings = listOf(
      "main", "native-items", "Catalog", "sec1",
      "p1", "View", "grid", "Grid", "list", "List",
      "m1", "More", "b1", "Export",
      "t1", "Orders", "c_sym", "Symbol", "c_px", "Price", "row1", "AAPL", "192.50",
    )
    fun varint(buf: ByteArrayOutputStream, value: Int) {
      var v = value
      while (v >= 0x80) { buf.write((v and 0x7F) or 0x80); v = v ushr 7 }
      buf.write(v)
    }
    fun i32(buf: ByteArrayOutputStream, v: Int) {
      buf.write(v and 0xFF)
      buf.write((v ushr 8) and 0xFF)
      buf.write((v ushr 16) and 0xFF)
      buf.write((v ushr 24) and 0xFF)
    }
    fun tlv(buf: ByteArrayOutputStream, tag: Int, payload: ByteArray) {
      buf.write(tag); i32(buf, payload.size); buf.write(payload)
    }

    val strTbl = ByteArrayOutputStream()
    varint(strTbl, strings.size)
    for (s in strings) {
      val b = s.toByteArray(Charsets.UTF_8)
      varint(strTbl, b.size)
      strTbl.write(b)
    }

    val body = ByteArrayOutputStream()
    varint(body, 0)
    varint(body, 1)
    body.write(0); varint(body, 2)
    body.write(0)
    body.write(0); body.write(0)
    varint(body, 1)
    varint(body, 3); body.write(0); varint(body, 3)

    // 0x0C Picker
    body.write(0x0C)
    varint(body, 4); body.write(0); varint(body, 5)
    body.write(1)
    varint(body, 6)
    varint(body, 2)
    varint(body, 6); body.write(0); varint(body, 7); body.write(0)
    varint(body, 8); body.write(0); varint(body, 9); body.write(0)

    // 0x0D Menu
    body.write(0x0D); body.write(1)
    varint(body, 10); body.write(0); varint(body, 11)
    body.write(1); body.write(16)
    varint(body, 1)
    body.write(0); varint(body, 12); body.write(0); varint(body, 13); body.write(0); body.write(0)

    // 0x0E Table
    body.write(0x0E); body.write(3)
    varint(body, 14); body.write(0); varint(body, 15)
    varint(body, 2)
    body.write(1); varint(body, 16); body.write(0); varint(body, 17)
    body.write(7); varint(body, 18); body.write(0); varint(body, 19); body.write(2); i32(body, 120)
    varint(body, 1)
    body.write(0); varint(body, 20); varint(body, 2)
    body.write(0); varint(body, 21)
    body.write(0); varint(body, 22)
    varint(body, 18); body.write(1)

    varint(body, 0)

    val frame = ByteArrayOutputStream()
    frame.write(byteArrayOf(0x44, 0x47, 0x57, 0x32, 2, 1, 3, 0))
    tlv(frame, 0x0A, strTbl.toByteArray())
    val revBuf = ByteArrayOutputStream().also { i32(it, 1) }
    tlv(frame, 0x01, revBuf.toByteArray())
    tlv(frame, 0x0C, body.toByteArray())

    val decoded = DengBinaryWire.decodeStep(frame.toByteArray())
    assertTrue(decoded.ok)
    val screen = (decoded.slices.first() as DengDgw2SliceEntry.Screen).screen
    val items = screen.sections[0].items
    assertEquals(3, items.size)

    val picker = items[0] as DengUiItem.Picker
    assertEquals("p1", picker.id)
    assertEquals(DengUiPickerStyle.Menu, picker.style)
    assertEquals("grid", picker.selected)
    assertEquals(2, picker.options.size)

    val menu = items[1] as DengUiItem.Menu
    assertEquals("m1", menu.id)
    assertEquals(DengUiIcon.Settings, menu.icon)
    assertFalse(menu.disabled)
    assertEquals("b1", menu.actions.first().id)

    val table = items[2] as DengUiItem.Table
    assertEquals("t1", table.id)
    assertEquals(2, table.columns.size)
    assertEquals(DengUiColumnAlign.End, table.columns[1].align)
    assertEquals(120, table.columns[1].width)
    assertEquals(1, table.rows.size)
    assertEquals(listOf(DengUiText.Literal("AAPL"), DengUiText.Literal("192.50")), table.rows[0].cells)
    assertEquals(DengUiTableSort("c_px", DengUiSortDirection.Desc), table.sort)
    assertTrue(table.striped)
  }

  @Test fun goldenDgw2NativeItemsDecode() {
    val fixture = JSONObject(File("../../../testing/conformance/wire_binary_v2.json").readText())
    val frames = fixture.getJSONObject("frames")
    val exp = fixture.getJSONObject("expected")

    val decoded = DengBinaryWire.decodeStep(b64(frames.getString("snapshot_native_items")))
    assertTrue(decoded.ok)
    assertEquals(1, decoded.rev)
    val screen = (decoded.slices.first() as DengDgw2SliceEntry.Screen).screen
    assertEquals(exp.getString("native_items_screen_id"), screen.id)
    assertEquals(DengUiText.Literal(exp.getString("native_items_title")), screen.title)
    assertEquals(16, screen.style?.inset)
    assertEquals(1040, screen.style?.maxWidth)
    assertEquals(false, screen.style?.serif)
    assertEquals(1, screen.layout?.size)
    assertEquals(1, screen.layout?.first()?.columns)
    assertEquals("EaseOut", screen.layout?.first()?.motion?.curve)
    val items = screen.sections[0].items
    assertEquals(3, items.size)

    val picker = items[0] as DengUiItem.Picker
    assertEquals(exp.getString("native_items_picker_id"), picker.id)
    assertEquals(DengUiText.Literal("View"), picker.title)
    assertEquals(DengUiPickerStyle.Menu, picker.style)
    assertEquals(exp.getString("native_items_picker_selected"), picker.selected)
    assertEquals(2, picker.options.size)
    assertEquals(1, picker.options[0].action.eventJson?.getInt("event"))
    assertEquals(2, picker.options[1].action.eventJson?.getInt("event"))

    val menu = items[1] as DengUiItem.Menu
    assertEquals(exp.getString("native_items_menu_id"), menu.id)
    assertEquals(DengUiText.Literal("More"), menu.title)
    assertEquals(DengUiIcon.Settings, menu.icon)
    assertFalse(menu.disabled)
    assertEquals(exp.getString("native_items_menu_action_id"), menu.actions.first().id)
    assertEquals(DengUiButtonRole.Primary, menu.actions.first().role)
    assertEquals(3, menu.actions.first().action.eventJson?.getInt("event"))

    val table = items[2] as DengUiItem.Table
    assertEquals(exp.getString("native_items_table_id"), table.id)
    assertEquals(DengUiText.Literal("Orders"), table.title)
    assertEquals(2, table.columns.size)
    assertTrue(table.columns[0].sortable)
    assertEquals(DengUiColumnAlign.End, table.columns[1].align)
    assertEquals(120, table.columns[1].width)
    assertEquals(exp.getInt("native_items_table_row_count"), table.rows.size)
    assertEquals(listOf(DengUiText.Literal("AAPL"), DengUiText.Literal("192.50")), table.rows[0].cells)
    assertEquals(listOf(DengUiText.Literal("MSFT"), DengUiText.Literal("420.10")), table.rows[1].cells)
    assertEquals(
      DengUiTableSort(exp.getString("native_items_table_sort_column"), DengUiSortDirection.Desc),
      table.sort,
    )
    assertTrue(table.striped)
  }

  @Test fun goldenDgw2NativeScreenFieldsAndAccessoriesDecode() {
    val fixture = JSONObject(File("../../../testing/conformance/wire_binary_v2.json").readText())
    val frames = fixture.getJSONObject("frames")
    val exp = fixture.getJSONObject("expected")

    val decoded = DengBinaryWire.decodeStep(b64(frames.getString("snapshot_native_screen_fields")))
    assertTrue(decoded.ok)
    assertEquals(1, decoded.rev)
    val screen = (decoded.slices.first() as DengDgw2SliceEntry.Screen).screen
    assertEquals(exp.getString("native_screen_id"), screen.id)
    assertEquals(DengUiText.Literal(exp.getString("native_screen_title")), screen.title)
    assertEquals(16, screen.style?.inset)
    assertEquals(3, screen.layout?.size)
    assertEquals(true, screen.layout?.get(2)?.motion?.fade)
    assertEquals(exp.getString("native_screen_nav_section"), screen.navigation?.section)
    assertEquals(exp.getString("native_screen_nav_selected"), screen.navigation?.selected)
    assertEquals(0, screen.navigation?.railWidth)
    assertEquals(exp.getString("native_screen_nav_style"), screen.navigation?.style)
    assertEquals(exp.getString("native_screen_nav_section"), screen.floatingBars?.navigation)
    assertEquals(exp.getString("native_screen_toolbar"), screen.floatingBars?.toolbar)
    assertEquals(exp.getString("native_screen_presentation_id"), screen.presentation?.id)
    assertEquals(exp.getString("native_screen_presentation_placement"), screen.presentation?.placement)
    assertEquals(false, screen.presentation?.split)
    assertEquals(9, screen.presentation?.dismissal?.eventJson?.getInt("event"))

    val rows = screen.sections[2].items
    assertEquals(3, rows.size)
    assertEquals(DengUiAccessory.Chevron, (rows[0] as DengUiItem.Row).accessory)
    assertEquals(DengUiAccessory.Checkmark, (rows[1] as DengUiItem.Row).accessory)
    assertEquals(
      DengUiAccessory.Badge(DengUiText.Literal(exp.getString("native_screen_badge_text"))),
      (rows[2] as DengUiItem.Row).accessory,
    )
  }

  @Test fun nativeDgw2ExtendedScreenFieldsDecode() {
    val strings = listOf(
      "main", "ext-screen", "Extended",
      "history", "entries",
      "sc1", "k", "Search",
      "d1", "Detail", "dsec",
      "pop1", "anchor_btn", "psec",
    )
    fun varint(buf: ByteArrayOutputStream, value: Int) {
      var v = value
      while (v >= 0x80) { buf.write((v and 0x7F) or 0x80); v = v ushr 7 }
      buf.write(v)
    }
    fun i32(buf: ByteArrayOutputStream, v: Int) {
      buf.write(v and 0xFF)
      buf.write((v ushr 8) and 0xFF)
      buf.write((v ushr 16) and 0xFF)
      buf.write((v ushr 24) and 0xFF)
    }
    fun tlv(buf: ByteArrayOutputStream, tag: Int, payload: ByteArray) {
      buf.write(tag); i32(buf, payload.size); buf.write(payload)
    }

    val strTbl = ByteArrayOutputStream()
    varint(strTbl, strings.size)
    for (s in strings) {
      val b = s.toByteArray(Charsets.UTF_8)
      varint(strTbl, b.size)
      strTbl.write(b)
    }

    val body = ByteArrayOutputStream()
    varint(body, 0)
    varint(body, 1)
    body.write(0); varint(body, 2)
    body.write(0)
    body.write(0x00); body.write(0x40) // flags = 16384 (has_ext)
    varint(body, 0) // 0 sections
    varint(body, 0) // 0 sheets

    body.write(0x3F) // ext_flags = all 6 fields
    // bit 0: route + allows_exit
    body.write(3)
    i32(body, 5); i32(body, 1)
    varint(body, 2); i32(body, 1); i32(body, 4)
    varint(body, 3); i32(body, 1); i32(body, 2); i32(body, 4)
    // bit 1: motion_theme
    for (v in listOf(300, 220, 400, 200, 70, 310, 95, 24, 18)) i32(body, v)
    // bit 2: sheet_rows
    varint(body, 1); varint(body, 3); varint(body, 4)
    // bit 3: shortcuts
    varint(body, 1)
    body.write(3)
    varint(body, 5); varint(body, 6)
    varint(body, 2); body.write(0); body.write(1)
    body.write(0)
    body.write(0); varint(body, 7)
    // bit 4: nav_stack
    varint(body, 1)
    varint(body, 8); body.write(0); varint(body, 9)
    varint(body, 1); varint(body, 10); body.write(0); varint(body, 1); body.write(0x0A)
    body.write(0)
    // bit 5: popover
    varint(body, 11); varint(body, 12); body.write(3)
    varint(body, 1); varint(body, 13); body.write(0); varint(body, 1); body.write(0x0A)
    body.write(0)

    val frame = ByteArrayOutputStream()
    frame.write(byteArrayOf(0x44, 0x47, 0x57, 0x32, 2, 1, 3, 0))
    tlv(frame, 0x0A, strTbl.toByteArray())
    val revBuf = ByteArrayOutputStream().also { i32(it, 1) }
    tlv(frame, 0x01, revBuf.toByteArray())
    tlv(frame, 0x0C, body.toByteArray())

    val decoded = DengBinaryWire.decodeStep(frame.toByteArray())
    assertTrue(decoded.ok)
    val screen = (decoded.slices.first() as DengDgw2SliceEntry.Screen).screen
    assertEquals(5, screen.route?.version)
    assertEquals(1, screen.route?.tab)
    assertEquals(listOf(1, 4), screen.route?.path)
    assertEquals(setOf(1, 2, 4), screen.route?.retained)
    assertEquals(true, screen.route?.presented)
    assertEquals(false, screen.route?.duplicateRetained)
    assertTrue(screen.allowsExit)
    assertEquals(300, screen.motionTheme?.route)
    assertEquals(400, screen.motionTheme?.card)
    assertEquals(18, screen.motionTheme?.corner)
    assertEquals(mapOf("history" to "entries"), screen.sheetRows)
    assertEquals(1, screen.shortcuts.size)
    assertEquals("sc1", screen.shortcuts[0].id)
    assertEquals("k", screen.shortcuts[0].key)
    assertEquals(listOf(DengUiKeyModifier.Primary, DengUiKeyModifier.Shift), screen.shortcuts[0].modifiers)
    assertEquals(DengUiText.Literal("Search"), screen.shortcuts[0].label)
    assertTrue(screen.shortcuts[0].allowInInput)
    assertEquals(1, screen.navStack?.entries?.size)
    assertEquals("d1", screen.navStack?.entries?.get(0)?.id)
    assertEquals(DengUiText.Literal("Detail"), screen.navStack?.entries?.get(0)?.title)
    assertEquals("dsec", screen.navStack?.entries?.get(0)?.sections?.firstOrNull()?.id)
    assertEquals("pop1", screen.popover?.id)
    assertEquals("anchor_btn", screen.popover?.anchorId)
    assertEquals("trailing", screen.popover?.edge)
    assertEquals("psec", screen.popover?.sections?.firstOrNull()?.id)
  }
}
