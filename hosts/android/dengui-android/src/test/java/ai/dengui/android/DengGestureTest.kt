package ai.dengui.android

import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.input.nestedscroll.NestedScrollSource
import java.io.File
import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Test

class DengGestureTest {
  @Test fun interactiveContainers() {
    val page = JSONObject(File("../../../ui/__snapshot__/containers.json").readText())
    val raw = page.getJSONArray("sections").getJSONObject(0)
    val tree = requireNotNull(DengUiSection.fromJson(raw).composition)
    val pager = requireNotNull(tree.pager)
    assertEquals(0, pager.selected)
    assertEquals(1, pager.actions[1].eventJson?.getInt("event"))
    val feed = tree.children.first()
    assertEquals("reload", feed.refresh?.action?.eventJson?.getString("event"))
    val card = feed.children.single().children.first()
    assertEquals("card", card.gesture?.id)
    assertEquals("item", card.children.last().kind)
    raw.getJSONObject("composition").getJSONObject("pager").put("selected", 2)
    assertThrows(IllegalArgumentException::class.java) { DengUiSection.fromJson(raw) }
  }

  @Test fun localRefreshOnlyStopsResidualDownwardScroll() {
    fun consumed(x: Float, y: Float) = RefreshBoundary.onPostScroll(
      Offset.Zero, Offset(x, y), NestedScrollSource.UserInput)
    assertEquals(Offset(0f, 20f), consumed(30f, 20f))
    assertEquals(Offset.Zero, consumed(30f, -10f))
  }

  @Test fun gestureContract() {
    val page = JSONObject(File("../../../ui/__snapshot__/gestures.json").readText())
    val section = DengUiSection.fromJson(page.getJSONArray("sections").getJSONObject(0))
    val spec = requireNotNull(section.composition?.gesture)
    assertTrue(spec.accepts(Offset(-12f, 4f)))
    assertFalse(spec.accepts(Offset(1f, 10f)))
    val drag = requireNotNull(spec.action("Drag", "Changed", Offset(3f, 5f)))
    val payload = requireNotNull(drag.eventJson).getJSONObject("gesture")
    assertEquals("card", payload.getString("id"))
    assertEquals("Drag", payload.getString("kind"))
    assertEquals("Changed", payload.getString("phase"))
    assertEquals(3.0, payload.getDouble("dx"), 0.0)
    assertEquals(5.0, payload.getDouble("dy"), 0.0)
    val endOnly = spec.copy(kinds = setOf("Rotate"), live = false)
    assertNull(endOnly.action("Rotate", "Changed"))
    assertNull(endOnly.action("Tap"))
    assertNotNull(endOnly.action("Rotate", rotation = 1f))
    assertThrows(IllegalArgumentException::class.java) {
      DengGestureSpec.read(JSONObject("""{"id":"x","axis":"both","live":true,"preview":false,"kinds":["Tap","Tap"]}"""))
    }
  }

  @Test fun declarativeBindingsAndSpringSnapConformance() {
    val fixture = JSONObject(File("../../../testing/conformance/gesture_bindings_v1.json").readText())
    val bindingCases = fixture.getJSONArray("binding_cases")
    for (i in 0 until bindingCases.length()) {
      val c = bindingCases.getJSONObject(i)
      val name = c.getString("name")
      val spec = DengGestureSpec.read(c.getJSONObject("spec"))
      val delta = c.getJSONObject("delta")
      val exp = c.getJSONObject("expected")
      val t = spec.evaluateBindings(
        Offset(delta.getDouble("x").toFloat(), delta.getDouble("y").toFloat()),
        c.getDouble("scale").toFloat(),
        c.getDouble("rotation").toFloat(),
      )
      assertEquals(name, exp.getDouble("offsetX"), t.offsetX.toDouble(), 1e-4)
      assertEquals(name, exp.getDouble("offsetY"), t.offsetY.toDouble(), 1e-4)
      assertEquals(name, exp.getDouble("scale"), t.scale.toDouble(), 1e-4)
      assertEquals(name, exp.getDouble("rotation"), t.rotation.toDouble(), 1e-4)
      assertEquals(name, exp.getDouble("opacity"), t.opacity.toDouble(), 1e-4)
    }

    val snapCases = fixture.getJSONArray("snap_cases")
    for (i in 0 until snapCases.length()) {
      val c = snapCases.getJSONObject(i)
      val name = c.getString("name")
      val snap = DengSpringSnap.read(c.getJSONObject("snap"))
      val spec = DengGestureSpec("card", setOf("Drag", "Swipe"), c.getString("axis"), false, false, snap = snap)
      val d = c.getJSONObject("delta")
      val v = c.getJSONObject("velocity")
      val exp = c.getJSONObject("expected")
      val decision = requireNotNull(spec.evaluateSnap(
        Offset(d.getDouble("x").toFloat(), d.getDouble("y").toFloat()),
        Offset(v.getDouble("x").toFloat(), v.getDouble("y").toFloat()),
      ))
      assertEquals(name, exp.getBoolean("committed"), decision.committed)
      assertEquals(name, exp.getDouble("direction"), decision.direction, 1e-6)
      assertEquals(name, exp.getDouble("targetOffset"), decision.targetOffset, 1e-6)
    }
  }
}
