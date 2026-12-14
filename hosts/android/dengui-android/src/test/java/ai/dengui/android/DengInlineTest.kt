package ai.dengui.android

import java.io.File
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class DengInlineTest {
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
