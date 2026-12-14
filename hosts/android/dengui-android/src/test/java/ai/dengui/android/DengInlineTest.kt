package ai.dengui.android

import java.io.File
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class DengInlineTest {
  @Test fun routeMovementUsesVisitAncestryAndStepOrder() {
    val parent = RouteKey(0, listOf(1, 4), 0)
    val child = RouteKey(0, listOf(1, 4, 7), 0)
    assertEquals(RouteMove.Push, child.from(parent))
    assertEquals(RouteMove.Pop, parent.from(child))
    assertEquals(RouteMove.Push, parent.copy(path = listOf(1, 6)).from(parent))
    assertEquals(RouteMove.Pop, parent.from(parent.copy(step = 1)))
    assertEquals(RouteMove.Next, parent.copy(tab = 1).from(child))
    assertEquals(RouteMove.Previous, child.from(parent.copy(tab = 1)))
    assertEquals(null, parent.from(parent))
    assertEquals(null, parent.from(parent.copy(path = emptyList())))
  }

  @Test fun pathKeepsOtherTabsOutOfTheActiveStack() {
    val path = DengRoutePath.read(JSONObject(
      """{"version":7,"tab":1,"path":[2,7],"retained":[1,4,2,7,3],"presented":false}"""
    ))
    assertEquals(7, path.current)
    assertEquals(listOf(2,7), path.path)
    assertTrue(4 in path.retained)
    assertTrue(path.canGoBack)
    assertTrue(!path.copy(path = listOf(2)).canGoBack)
    assertTrue(path.copy(path = listOf(2), presented = true).canGoBack)
  }

  @Test fun embeddedMotionBoundsAndDirection() {
    assertEquals(1f, dengPressScale(Float.NaN))
    assertEquals(.9f, dengPressScale(-1f))
    assertEquals(1f, dengPressScale(1.5f))
    assertTrue(DengArrival.Detail.x > 0 && DengArrival.Returning.x < 0)
    assertEquals(1f, DengArrival.Reply.scale)
  }

  @Test fun controlsKeepSemanticGatesAndStableIDs() {
    val source = File("../../../ui/__snapshot__/inline.json").readText()
    val page = DengInlinePage.fromJson(JSONObject(source))
    assertEquals(setOf("actions"), page.wrap)
    assertEquals("card", page.sections["body"])
    val actions = mutableListOf<DengUiAction>()
    val rows = page.screen.sections.flatMap { it.items }.map {
      checkNotNull(DengInlineControl.make(it, page, { text, _ -> text }) { a -> actions.add(a) })
    }
    assertEquals(listOf("heading", "name", "save", "clear"), rows.map { it.id })
    assertEquals("New idea", rows[0].title)
    assertEquals("lead", rows[0].variant)
    (rows[2].kind as DengInlineControl.Button).activate()
    assertTrue(actions.isEmpty())
    assertTrue(rows[2].disabled)
    (rows[1].kind as DengInlineControl.Field).edit("A\nB")
    assertEquals("AB", actions.single().eventJson!!.getJSONObject("\$dengui_text").getString("value"))
    val clear = rows[3].kind as DengInlineControl.Button
    assertEquals("destructive", clear.role)
    clear.activate()
    assertEquals(2, actions.size)
    assertEquals("clear", actions.last().eventJson!!.getString("op"))
    assertTrue(actions.last().confirm!!.destructive)
  }
}
