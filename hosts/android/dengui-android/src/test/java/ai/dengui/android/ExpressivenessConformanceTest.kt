package ai.dengui.android

import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

class ExpressivenessConformanceTest {
  private fun loadFixture(): JSONObject =
    JSONObject(File("../../../testing/conformance/expressiveness_v1.json").readText())

  @Test fun hostVarExprConformance() {
    val fixture = loadFixture()
    assertEquals(1, fixture.getInt("version"))
    val cases = fixture.getJSONArray("host_var_expr")
    for (i in 0 until cases.length()) {
      val c = cases.getJSONObject(i)
      val name = c.getString("name")
      val exprObj = c.getJSONObject("expr")
      val wrapper = JSONObject()
        .put("kind", "column")
        .put("slot", -1)
        .put("gap", 0)
        .put("run_gap", 0)
        .put("align", "stretch")
        .put("axis", "")
        .put("below", 0)
        .put("weight", 0)
        .put("children", JSONArray())
        .put(
          "modifiers",
          JSONArray().put(
            JSONObject()
              .put("kind", "host_bind")
              .put(
                "bindings",
                JSONArray().put(
                  JSONObject()
                    .put("source", JSONObject().put("kind", "scroll").put("id", "main").put("channel", "offset_y"))
                    .put("expr", exprObj)
                    .put("target", "offset_y"),
                ),
              ),
          ),
        )
      val node = DengNode.fromJson(wrapper, emptyList())
      val expr = node.modifiers.first().bindings.first().expr
      assertEquals("Expr mismatch for $name", c.getDouble("expected"), expr.eval(c.getDouble("input")), 0.001)
    }
  }

  @Test fun nodeAndSlotValidationConformance() {
    val validation = loadFixture().getJSONObject("node_validation")
    val validActive = validation.getJSONArray("valid_active")
    for (i in 0 until validActive.length()) {
      val entry = validActive.getJSONObject(i)
      val node = DengNode.fromJson(entry.getJSONObject("node"), emptyList())
      assertNotNull("Expected active node ${entry.getString("name")} to parse", node)
    }

    val invalidActive = validation.getJSONArray("invalid_active")
    for (i in 0 until invalidActive.length()) {
      val entry = invalidActive.getJSONObject(i)
      val res = runCatching { DengNode.fromJson(entry.getJSONObject("node"), emptyList()) }
      assertTrue("Expected active node ${entry.getString("name")} to fail", res.isFailure)
    }

    val slots = validation.getJSONObject("slot_validation")
    val passiveJson = slots.getJSONObject("valid_passive")
    assertNotNull(DengNode.fromPassiveJson(passiveJson))
    assertNotNull(DengNode.fromPassiveJson(passiveJson, allowInteractiveSlot = true))

    val interactiveCellJson = slots.getJSONObject("interactive_cell_slot")
    assertTrue(runCatching { DengNode.fromPassiveJson(interactiveCellJson) }.isFailure)
    val parsedInteractive = DengNode.fromPassiveJson(interactiveCellJson, allowInteractiveSlot = true)
    assertEquals("on_tap", parsedInteractive.modifiers.first().kind)

    val disallowedJson = slots.getJSONObject("disallowed_in_interactive_slot")
    assertTrue(runCatching { DengNode.fromPassiveJson(disallowedJson) }.isFailure)
    assertTrue(runCatching { DengNode.fromPassiveJson(disallowedJson, allowInteractiveSlot = true) }.isFailure)
  }

  @Test fun screenOverlaysAndInteractiveCellSlotConformance() {
    val screen = DengUiScreen.fromJson(loadFixture().getJSONObject("screen_overlays"))
    assertEquals(2, screen.navStack?.entries?.size)
    assertEquals("detail", screen.navStack?.entries?.last()?.id)
    assertEquals("anchor_btn", screen.popover?.anchorId)
    assertEquals("bottom", screen.popover?.edge)
    assertEquals("fullscreen", screen.presentation?.placement)

    val table = screen.sections.first().items.last() as DengUiItem.Table
    val cellSlot = table.rows.first().cellContents[1]
    assertNotNull("Expected interactive cell slot in table row", cellSlot)
    assertEquals("on_tap", cellSlot!!.modifiers.first().kind)
    assertEquals("cell_retry", cellSlot.modifiers.first().id)
  }
}
