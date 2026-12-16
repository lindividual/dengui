package ai.dengui.android

import androidx.compose.ui.geometry.Rect

import java.io.File
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class DengInlineTest {
  @Test fun cardPairsOnlyMatchDirectPublicPathsAndVisibleFrames() {
    val parent = RouteKey(0, listOf(1), 0)
    val child = RouteKey(0, listOf(1, 3), 0)
    val a = Rect(16f, 20f, 240f, 100f)
    val b = Rect(16f, 80f, 240f, 160f)
    val viewport = Rect(0f, 0f, 320f, 640f)
    fun resolve(old: RouteKey, next: RouteKey, id: String = "coffee", start: Rect = a) =
      sourceCard(old, next, id, id, mapOf("coffee" to start), mapOf("coffee" to b), viewport)
    assertEquals(a, resolve(parent, child))
    assertEquals(b, resolve(child, parent))
    assertEquals(null, resolve(parent, child, "other"))
    assertEquals(null, resolve(parent, child.copy(tab = 1)))
    assertEquals(null, resolve(parent, child.copy(path = listOf(1, 3, 5))))
    assertEquals(null, resolve(parent, child, start = Rect(0f, 800f, 200f, 950f)))
  }

  @Test fun themeClampsIncomingTokens() {
    val theme = DengMotionTheme(JSONObject("""{"card_ms":460,"corner":900,"press_percent":0}"""))
    assertEquals(460, theme.card)
    assertEquals(64, theme.corner)
    assertEquals(.9f, theme.pressScale)
    assertEquals(420, DengMotionTheme().card)
  }

  @Test fun themeUsesStructuralValueEquality() {
    val first = DengMotionTheme(JSONObject("""{"card_ms":460,"corner":12}"""))
    val same = DengMotionTheme(JSONObject("""{"card_ms":460,"corner":12}"""))
    val other = DengMotionTheme(JSONObject("""{"card_ms":480,"corner":12}"""))
    assertEquals(first, same)
    assertEquals(first.hashCode(), same.hashCode())
    assertNotEquals(first, other)
  }

  @Test fun sharedArtworkMatchesOnlyVisibleSameTabTransitions() {
    val parent = RouteKey(0, listOf(1), 0)
    val child = RouteKey(0, listOf(1, 3), 0)
    val viewport = Rect(0f, 0f, 320f, 640f)
    val start = Rect(16f, 40f, 80f, 104f)
    val end = Rect(24f, 120f, 164f, 260f)
    val offscreen = Rect(0f, 700f, 80f, 780f)
    val prev = mapOf("cover" to start, "off" to offscreen, "" to start, "onlyPrev" to start)
    val curr = mapOf("cover" to end, "off" to end, "" to end, "onlyCurr" to end)

    val matched = matchedSharedRects(parent, child, prev, curr, viewport)
    assertEquals(setOf("cover"), matched.keys)
    assertEquals(start to end, matched["cover"])
    assertEquals(emptyMap<String, Pair<Rect, Rect>>(), matchedSharedRects(parent, child.copy(tab = 1), prev, curr, viewport))
    assertEquals(emptyMap<String, Pair<Rect, Rect>>(), matchedSharedRects(parent, parent, prev, curr, viewport))
  }

  @Test fun transitionDurationMatchesActualFallbackAndTabMoves() {
    val theme = DengMotionTheme()
    val parent = RouteKey(0, listOf(1), 0)
    val child = RouteKey(0, listOf(1, 3), 0)
    val grandchild = RouteKey(0, listOf(1, 3, 5), 0)
    val viewport = Rect(0f, 0f, 320f, 640f)
    val box = Rect(16f, 20f, 240f, 100f)
    val offscreen = Rect(0f, 800f, 200f, 950f)

    assertEquals(theme.tab, transitionDuration(parent, parent.copy(tab = 1), null, null, emptyMap(), viewport, true, theme))
    assertEquals(theme.card, transitionDuration(parent, child, null, "coffee", mapOf("coffee" to box), viewport, true, theme))
    assertEquals(theme.route, transitionDuration(parent, child, null, "coffee", emptyMap(), viewport, true, theme))
    assertEquals(theme.route, transitionDuration(parent, child, null, "coffee", mapOf("coffee" to offscreen), viewport, true, theme))
    assertEquals(theme.route, transitionDuration(parent, child, null, "coffee", mapOf("coffee" to box), viewport, false, theme))
    assertEquals(theme.card, transitionDuration(child, parent, "coffee", null, emptyMap(), viewport, true, theme, after = mapOf("coffee" to box)))
    assertEquals(theme.route, transitionDuration(child, parent, "coffee", null, emptyMap(), viewport, true, theme, after = mapOf("coffee" to offscreen)))
    assertEquals(theme.route, transitionDuration(child, parent, "coffee", null, emptyMap(), viewport, true, theme))
    assertEquals(theme.route, transitionDuration(grandchild, parent, "coffee", null, emptyMap(), viewport, true, theme, after = mapOf("coffee" to box)))
    assertEquals(theme.route, transitionDuration(child, child.copy(step = 1), "coffee", "coffee", mapOf("coffee" to box), viewport, true, theme))
  }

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
    val editPayload = actions.single().eventJson!!.getJSONObject("\$dengui_input")
    assertEquals("name", editPayload.getString("id"))
    assertEquals("text", editPayload.getString("kind"))
    assertEquals("AB", editPayload.getString("value"))
    val clear = rows[3].kind as DengInlineControl.Button
    assertEquals("destructive", clear.role)
    clear.activate()
    assertEquals(2, actions.size)
    assertEquals("clear", actions.last().eventJson!!.getString("op"))
    assertTrue(actions.last().confirm!!.destructive)
  }

  @Test fun routePageSnapshotDecodesUnifiedRouteAndMotionTheme() {
    val source = File("../../../ui/__snapshot__/route_page.json").readText()
    val obj = JSONObject(source)
    val screen = DengUiScreen.fromJson(obj)
    assertTrue(screen.route?.valid == true)
    assertTrue(screen.allowsExit)
    assertEquals(460, screen.motionTheme?.card)
    assertEquals(18, screen.motionTheme?.corner)

    val inlineObj = JSONObject(source).put("inline", JSONObject("""{"sections":{},"items":{},"wrap":[]}"""))
    val rejected = runCatching { DengInlinePage.fromJson(inlineObj) }.isFailure
    assertTrue(rejected)
  }

  @Test fun routePathValidationRejectsMalformedPaths() {
    assertTrue(!DengRoutePath(1, -1, listOf(1), setOf(1), false).valid)
    assertTrue(!DengRoutePath(1, 0, emptyList(), setOf(1), false).valid)
    assertTrue(!DengRoutePath(1, 0, listOf(1, 1), setOf(1), false).valid)
    assertTrue(!DengRoutePath(1, 0, listOf(1, 2), setOf(1), false).valid)
    assertTrue(!DengRoutePath.read(JSONObject("""{"version":1,"tab":0,"path":[1],"retained":[1,1],"presented":false}""")).valid)
  }
}
