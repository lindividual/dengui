package ai.dengui.android

import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNotSame
import org.junit.Assert.assertNull
import org.junit.Assert.assertSame
import org.junit.Assert.assertTrue
import org.junit.Test

class SemanticConformanceTest {
  private fun loadFixture(): JSONObject =
    JSONObject(java.io.File("../../../testing/conformance/semantic_ui_v1.json").readText())

  @Test fun iconValidationConformance() {
    val iconValidation = loadFixture().getJSONObject("icon_validation")
    val valid = iconValidation.getJSONArray("valid")
    for (i in 0 until valid.length()) {
      val raw = valid.getString(i)
      val icon = DengUiIcon.fromWire(raw)
      assertNotNull("Expected valid icon: $raw", icon)
      assertEquals(raw, icon!!.wire)
    }

    for (raw in DengSemanticProtocol.builtinIcons) {
      val icon = DengUiIcon.fromWire(raw)
      assertNotNull("Expected built-in icon: $raw", icon)
      assertEquals(raw, icon!!.wire)
    }

    val invalid = iconValidation.getJSONArray("invalid")
    for (i in 0 until invalid.length()) {
      val entry = invalid.getJSONObject(i)
      val value = entry.getString("value")
      val reason = entry.getString("reason")
      assertNull("Expected invalid icon ($reason): $value", DengUiIcon.fromWire(value))
    }
  }

  @Test fun dateValidationConformance() {
    val dateValidation = loadFixture().getJSONObject("date_validation")
    val valid = dateValidation.getJSONArray("valid")
    for (i in 0 until valid.length()) {
      val entry = valid.getJSONObject(i)
      val mode = DengUiDateMode.fromWire(entry.getString("mode"))
      val value = entry.getString("value")
      assertTrue("Expected valid ${entry.getString("mode")}: $value", validDateValue(value, mode))
    }

    val invalid = dateValidation.getJSONArray("invalid")
    for (i in 0 until invalid.length()) {
      val entry = invalid.getJSONObject(i)
      val mode = DengUiDateMode.fromWire(entry.getString("mode"))
      val value = entry.getString("value")
      val reason = entry.getString("reason")
      assertFalse("Expected invalid ${entry.getString("mode")} ($reason): $value", validDateValue(value, mode))
    }
  }

  @Test fun valuesPatchConformance() {
    val valuesPatch = loadFixture().getJSONObject("values_patch")
    val baseJson = valuesPatch.getJSONObject("base_screen")
    val patchValues = valuesPatch.getJSONObject("patch").getJSONObject("\$values")
    val expected = valuesPatch.getJSONObject("expected")

    val baseScreen = DengUiScreen.fromJson(baseJson)
    val patchedJson = applyValuesPatchJson(baseJson, patchValues)

    // Structural CoW & immutability assertions
    assertNotSame(baseJson, patchedJson)
    assertSame(
      baseJson.getJSONArray("sections").getJSONObject(1),
      patchedJson.getJSONArray("sections").getJSONObject(1),
    )
    assertEquals("Settings", baseJson.getJSONObject("title").getString("text"))
    assertEquals(
      "old@example.com",
      baseJson.getJSONArray("sections").getJSONObject(0).getJSONArray("items").getJSONObject(0).getString("value"),
    )

    val patchedScreen = DengUiScreen.fromJson(patchedJson)
    assertEquals(DengUiText.Literal(expected.getString("title_text")), patchedScreen.title)

    val items = patchedScreen.sections[0].items
    val email = items[0] as DengUiItem.TextField
    assertEquals(expected.getString("email_value"), email.value)
    assertNull(email.error)

    val volume = items[1] as DengUiItem.Slider
    assertEquals(expected.getDouble("volume_value"), volume.value, 0.0)
    assertEquals(DengUiText.Literal(expected.getString("volume_label_text")), volume.label)

    val region = items[2] as DengUiItem.SearchPicker
    assertNull(region.selected)

    assertTrue(expected.getBoolean("untouched_section_preserved"))
    assertEquals(baseScreen.sections[1], patchedScreen.sections[1])

    // DengSlotStore assertions
    val store = DengSlotStore()
    store.syncFrom(baseScreen)
    store.applyPatch(patchValues)
    assertEquals(DengUiText.Literal(expected.getString("title_text")), store.titleCell.title)
    assertEquals(expected.getString("email_value"), store.cell("email").stringValue)
    assertNull(store.cell("email").errorText)
    assertEquals(expected.getDouble("volume_value"), store.cell("volume").numberValue ?: Double.NaN, 0.0)
    assertEquals(DengUiText.Literal(expected.getString("volume_label_text")), store.cell("volume").labelText)
    assertNull(store.cell("region").choiceValue)
  }

  @Test fun listsPatchConformance() {
    val listsPatch = loadFixture().getJSONObject("lists_patch")
    val baseJson = listsPatch.getJSONObject("base_screen")
    val patchValues = listsPatch.getJSONObject("patch").getJSONObject("\$values")
    val expected = listsPatch.getJSONObject("expected")

    val baseScreen = DengUiScreen.fromJson(baseJson)
    val patchedJson = applyValuesPatchJson(baseJson, patchValues)

    // Untouched section preserves reference under structural CoW.
    assertNotSame(baseJson, patchedJson)
    assertSame(
      baseJson.getJSONArray("sections").getJSONObject(1),
      patchedJson.getJSONArray("sections").getJSONObject(1),
    )

    val expectedMainIds = (0 until expected.getJSONArray("main_ids").length()).map {
      expected.getJSONArray("main_ids").getString(it)
    }
    val expectedSheetIds = (0 until expected.getJSONArray("sheet_ids").length()).map {
      expected.getJSONArray("sheet_ids").getString(it)
    }

    fun assertPatched(screen: DengUiScreen) {
      assertEquals(expectedMainIds, screen.sections[0].items.mapNotNull { it.itemKey })
      val t1 = screen.sections[0].items[2] as DengUiItem.Row
      assertEquals("t-1", t1.id)
      assertEquals(DengUiText.Literal(expected.getString("t1_title")), t1.title)
      assertEquals(expectedSheetIds, screen.sheets[0].sections[0].items.mapNotNull { it.itemKey })
      val s2 = screen.sheets[0].sections[0].items[1] as DengUiItem.Row
      assertEquals("s-2", s2.id)
      assertEquals(DengUiText.Literal(expected.getString("s2_title")), s2.title)
      assertTrue(expected.getBoolean("untouched_section_preserved"))
      assertEquals(baseScreen.sections[1], screen.sections[1])
    }

    assertPatched(DengUiScreen.fromJson(patchedJson))
    assertPatched(baseScreen.applyValuesPatch(patchValues))
  }
}
