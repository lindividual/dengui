package ai.dengui.android

import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.ui.geometry.Offset
import androidx.compose.runtime.AbstractApplier
import androidx.compose.runtime.BroadcastFrameClock
import androidx.compose.runtime.Composable
import androidx.compose.runtime.Composition
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.Recomposer
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.remember
import androidx.compose.runtime.snapshots.Snapshot
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.runBlocking
import androidx.compose.ui.input.key.Key
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class DengSemanticUITest {
  @Test fun buttonThemeUsesAndroidOverrideWithInheritedDimensionsAndSolidFallback() {
    val raw = JSONObject(java.io.File("../../../ui/__snapshot__/button_theme.json").readText())
    val sections = DengUiScreen.fromJson(raw).sections
    val save = (sections[0].items[0] as DengUiItem.Button).button
    assertEquals(DengButtonLook("filled", 20, 52), save.look)
    assertEquals(DengButtonLook("filled", 8, 60), (sections[1].items[0] as DengUiItem.Button).button.look)
    assertEquals(DengButtonLook("outlined", 20, 60), (sections[1].items[1] as DengUiItem.Button).button.look)
    val base = JSONObject("""{"base":{"preset":"filled","material":"glass","radius":12}}""")
    assertEquals(DengButtonLook("filled", 12, null), DengButtonLook.read(base))
  }

  @Test fun customLabelsKeepTheOriginalControlsAndRequireOneLabelPerOption() {
    val raw = JSONObject(java.io.File("../../../ui/__snapshot__/control_content.json").readText())
    val section = DengUiScreen.fromJson(raw).sections.first()
    val nodes = requireNotNull(section.composition).children
    assertEquals(5, section.items.size)
    assertEquals("filled", nodes[0].control?.style)
    assertTrue((section.items[1] as DengUiItem.Button).button.disabled)
    assertEquals(DengUiText.Literal("On"), nodes[2].children.single().caption)
    assertEquals(2, nodes[3].children.size)
    assertEquals("account", (section.items[4] as DengUiItem.Row).id)
    assertEquals("outlined", nodes[4].control?.style)
    assertEquals(DengUiText.Literal("Ada"), nodes[4].children.single().children.last().caption)
    val tree = raw.getJSONArray("sections").getJSONObject(0).getJSONObject("composition")
    tree.getJSONArray("children").getJSONObject(3).getJSONArray("children").remove(1)
    assertTrue(runCatching { DengUiScreen.fromJson(raw) }.isFailure)
  }

  @Test fun floatingToolbarReusesTheCheckedCommandsAndLeavesContentAlone() {
    val raw = JSONObject(java.io.File("../../../ui/__snapshot__/floating_bars.json").readText())
    val screen = DengUiScreen.fromJson(raw)
    val bars = requireNotNull(screen.barPlacement())
    assertEquals("two", screen.destinations()?.spec?.selected)
    assertEquals("tools", bars.toolbar?.id)
    assertEquals(listOf("copy", "move"), bars.commands.map { it.id })
    assertTrue(bars.commands.first().disabled)
    assertTrue(bars.commands.last().action.confirm != null)
    assertEquals(listOf("messages"), screen.groups(390f, 1f, false).flatMap { it.sections.map { s -> s.id } })
    val broken = screen.copy(floatingBars = DengUiFloatingBars("routes", "messages"))
    assertTrue(broken.barPlacement() == null)
    assertEquals(2, broken.groups(390f, 1f, false).size)
  }

  @Test fun customNavigationSeparatesDestinationsFromAccessoryControls() {
    val raw = JSONObject(java.io.File("../../../ui/__snapshot__/navigation_content.json").readText())
    val screen = DengUiScreen.fromJson(raw)
    val routes = requireNotNull(screen.destinations())
    assertTrue(routes.top && !routes.rail)
    assertEquals(listOf("shop", "cart", "later"), routes.buttons.map { it.id })
    assertEquals("cart", routes.spec.selected)
    assertTrue(routes.buttons.last().disabled)
    assertTrue(screen.copy(navigation = routes.spec.copy(style = "sidebar")).destinations() == null)
    assertTrue(screen.copy(navigation = routes.spec.copy(destinations = listOf("cart", "unknown"))).destinations() == null)
  }

  @Test fun compositionUsesExistingItemsAndValidatesReferences() {
    val page = JSONObject(java.io.File("../../../ui/__snapshot__/composition.json").readText())
    val raw = page.getJSONArray("sections").getJSONObject(0)
    val section = DengUiSection.fromJson(raw)
    val tree = requireNotNull(section.composition)
    assertEquals(640, tree.below)
    assertEquals(2, tree.children[0].children[0].typography?.heading)
    assertEquals("images/night.png", tree.children[1].children[0].image?.dark)
    val invalid = JSONObject(raw.toString().replace("images/night.png", "../escape.png"))
    assertTrue(runCatching { DengUiSection.fromJson(invalid) }.isFailure)
    raw.getJSONObject("composition").getJSONArray("children").getJSONObject(0)
      .getJSONArray("children").getJSONObject(1).put("slot", 0)
    assertTrue(runCatching { DengUiSection.fromJson(raw) }.isFailure)
  }

  @Test fun chartPreservesGapsAndRejectsUnknownLayers() {
    val item = JSONObject(java.io.File("../../../ui/__snapshot__/chart.json").readText())
    val raw = item.getJSONObject("graphic")
    val graphic = DengUiGraphic.fromJson(raw)
    assertEquals(4, graphic.actions[2].eventJson?.getInt("event"))
    val chart = requireNotNull(graphic.chart)
    assertEquals(listOf(6.0, 8.0, null, 10.0, 10.0), chart.series[1].values)
    assertEquals("D4 · Sales 7", chart.tips[2].text)
    assertEquals(2, chart.dashed.size)
    val view = requireNotNull(graphic.viewport)
    assertEquals(graphic.shapes.size, view.shapes.size)
    val center = Offset(500f, 500f)
    val zoomed = ChartCamera().change(view, 2f, center, Offset.Zero)
    assertEquals(500f, zoomed.x(500), 0.001f)
    val panned = zoomed.change(view, 1f, center, Offset(5000f, 0f))
    assertEquals(view.left.toFloat(), panned.x(view.left), 0.001f)
    val max = panned.change(view, 100f, center, Offset.Zero)
    assertEquals(view.limit, max.scale, 0.001f)
    val invalid = JSONObject(raw.toString())
    invalid.getJSONObject("viewport").getJSONArray("labels").put(0, 4)
    assertTrue(runCatching { DengUiGraphic.fromJson(invalid) }.isFailure)
    raw.getJSONObject("chart").getJSONArray("dashed").put(0, 9999)
    assertTrue(runCatching { DengUiGraphic.fromJson(raw) }.isFailure)
  }

  @Test fun graphicsPreserveSeriesAndRejectInvalidShapes() {
    val source = java.io.File("../../../ui/driver/fixtures/graphics/__snapshot__/graphics.json").readText()
    val page = DengUiScreen.fromJson(JSONObject(source))
    val area = page.sections[0].items[0] as DengUiItem.Graphic
    val bars = page.sections[1].items[0] as DengUiItem.Graphic
    assertEquals("visits", area.slotKey(99))
    assertEquals(14, area.graphic.values?.size)
    val marker = area.graphic.shapes.last()
    assertEquals(DengUiGraphic.Kind.Dot, marker.kind)
    assertEquals(976, marker.points.single().x)
    assertEquals(82, marker.points.single().y)
    assertTrue(!marker.square)
    val squarePage = DengUiScreen.fromJson(JSONObject(
      source.replace("\"kind\":\"dot\"", "\"kind\":\"dot\",\"square\":true")
    ))
    val comparison = squarePage.sections[0].items[0] as DengUiItem.Graphic
    assertTrue(comparison.graphic.shapes.last().square)
    for (key in listOf("\"kind\":\"stroke\"", "\"kind\":\"fill\"")) {
      val edited = source.replace(key, "$key,\"square\":true")
      assertTrue(edited != source)
      assertTrue(runCatching { DengUiScreen.fromJson(JSONObject(edited)) }.isFailure)
    }
    assertEquals(10, bars.graphic.values?.first())
    assertEquals(13, bars.graphic.shapes.count { it.kind == DengUiGraphic.Kind.Fill })
    for (bad in listOf("[1001,60]", "[-1,60]", "[1.5,60]", "[1,2,3]")) {
      val edited = source.replace("[24,60]", bad)
      assertTrue(edited != source)
      assertTrue(runCatching { DengUiScreen.fromJson(JSONObject(edited)) }.isFailure)
    }
    val short = source.replace("\"height\":144", "\"height\":48")
    for ((key, bad) in listOf("\"size\":8" to "\"size\":24", "\"opacity\":15" to "\"opacity\":101",
      "\"values\":[22" to "\"values\":[2147483648")) {
      val edited = short.replace(key, bad)
      assertTrue(edited != short)
      assertTrue(runCatching { DengUiScreen.fromJson(JSONObject(edited)) }.isFailure)
    }
  }

  @Test fun navigationUsesTheMoonBitSectionExactlyOnce() {
    val source = java.io.File("../../../ui/driver/fixtures/navigation/__snapshot__/navigation.json").readText()
    val page = DengUiScreen.fromJson(JSONObject(source))
    val nav = requireNotNull(page.destinations())
    assertTrue(nav.rail)
    assertEquals(208, nav.spec.railWidth)
    assertEquals("today", nav.spec.selected)
    assertEquals(listOf("today", "saved", "profile"), nav.buttons.map { it.id })
    assertEquals(DengUiIcon.Bookmark, nav.buttons[1].icon)
    fun cards(screen: DengUiScreen) = screen.groups(816f, 1f, true).flatMap { it.sections.map { section -> section.id } }
    assertEquals(listOf("body"), cards(page))
    val bad = page.copy(navigation = nav.spec.copy(selected = "unknown"))
    assertEquals(null, bad.destinations())
    assertEquals(listOf("routes", "body"), cards(bad))
    val bar = page.copy(navigation = nav.spec.copy(selected = "profile", railWidth = 0))
    assertEquals(false, bar.destinations()?.rail)
    assertEquals(listOf("body"), cards(bar))
    assertEquals(listOf("routes", "body"), cards(page.copy(navigation = null)))
    for (width in listOf(208.5, "208", 4294967296L)) {
      val raw = JSONObject(source)
      raw.getJSONObject("navigation").put("rail_width", width)
      val malformed = DengUiScreen.fromJson(raw)
      assertEquals(null, malformed.destinations())
      assertEquals(listOf("routes", "body"), cards(malformed))
    }
  }

  @Test fun responsiveGridMatchesMoonBit() {
    val json = JSONObject(java.io.File("../../../ui/__snapshot__/grid.json").readText())
    val page = DengUiScreen.fromJson(json.getJSONObject("page"))
    val style = requireNotNull(page.style)
    val samples = json.getJSONArray("cases")
    assertTrue(samples.length() > 0)
    for (i in 0 until samples.length()) {
      val item = samples.getJSONObject(i)
      val width = item.getDouble("width").toFloat()
      val scale = item.getDouble("font_scale").toFloat()
      val groups = page.groups(width, scale, reduceMotion = item.getBoolean("reduce_motion"))
      assertEquals(2, groups.size)
      val grid = groups.last()
      assertEquals("width $width, scale $scale", item.getInt("columns"), grid.columns)
      assertEquals(item.getInt("ms"), grid.motion?.ms ?: 0)
      val total = minOf(style.maxWidth.toFloat(), width) - style.inset * 2
      val measured = (total - style.gap * (grid.columns - 1)) / grid.columns
      assertEquals(item.getDouble("column_width"), measured.toDouble(), 0.001)
    }
  }

  @Test fun progressHasTheSameKnownAndUnknownValuesAsMoonBit() {
    val source = java.io.File("../../../ui/driver/fixtures/progress/__snapshot__/progress.json").readText()
    val page = DengUiScreen.fromJson(JSONObject(source))
    val items = page.sections.single().items
    val transfer = items[0] as DengUiItem.Progress
    val queue = items[1] as DengUiItem.Progress
    assertEquals("transfer", transfer.slotKey(99))
    assertEquals(.25f, transfer.fraction)
    assertEquals("25%", transfer.label.resolve { key, _ -> key })
    assertEquals(null, queue.fraction)
    val raw = JSONObject(source).getJSONArray("sections").getJSONObject(0).getJSONArray("items").getJSONObject(0)
    for (invalid in listOf(-1, 5, 1.5, "1", Int.MAX_VALUE.toLong() + 1L)) {
      raw.put("completed", invalid)
      assertTrue(runCatching { DengUiItem.fromJson(raw) }.isFailure)
    }
    raw.remove("completed")
    assertTrue(runCatching { DengUiItem.fromJson(raw) }.isFailure)
  }

  @Test fun modelSheetKeepsTheTypedDismissalAndRejectsAStaleID() {
    val source = java.io.File("../../../ui/driver/fixtures/__snapshot__/detail.json").readText()
    val page = DengUiScreen.fromJson(JSONObject(source))
    assertEquals("detail-3", page.requestedSheet)
    assertEquals(null, page.inlineDetail)
    val wide = java.io.File("../../../ui/driver/fixtures/__snapshot__/split.json").readText()
    val split = DengUiScreen.fromJson(JSONObject(wide))
    assertEquals("message-3", split.selectedRow)
    assertEquals(page.requestedSheet, split.inlineDetail)
    assertEquals(page.presentation?.dismissal, split.presentation?.dismissal)
    assertEquals(page.sheetRows, split.sheetRows)
    assertEquals(null, split.copy(sheets = emptyList()).inlineDetail)
    val malformed = JSONObject(wide)
    malformed.getJSONObject("presentation").put("split", "true")
    assertEquals(null, DengUiScreen.fromJson(malformed).requestedSheet)
    assertEquals("lines", page.sheetRows[page.requestedSheet])
    assertEquals("""{"event":["Close",3]}""", page.dismissalEvent("detail-3").toString())
    assertEquals(null, page.dismissalEvent("detail-4"))
    assertEquals(page, DengUiScreen.fromJson(JSONObject(source)))
    assertEquals(null, page.copy(sheets = emptyList()).requestedSheet)
    val broken = JSONObject(source)
    broken.getJSONObject("presentation").put("on_dismiss", JSONObject())
    assertEquals(null, DengUiScreen.fromJson(broken).requestedSheet)
  }

  private fun headlessComposition(recomposer: Recomposer) =
    Composition(object : AbstractApplier<Unit>(Unit) {
      override fun insertBottomUp(index: Int, instance: Unit) = Unit
      override fun insertTopDown(index: Int, instance: Unit) = Unit
      override fun move(from: Int, to: Int, count: Int) = Unit
      override fun remove(index: Int, count: Int) = Unit
      override fun onClear() = Unit
    }, recomposer)

  @Composable
  private fun TrackToggle(
    item: DengUiItem,
    trigger: (DengUiAction) -> Unit,
    onCommit: (() -> Unit) -> Unit,
  ) {
    SideEffect { onCommit { trigger((item as DengUiItem.Toggle).action) } }
  }

  @Composable
  private fun TrackPagedRow(
    row: DengRowLabel,
    click: () -> Unit,
    record: (String, () -> Unit) -> Unit,
  ) {
    SideEffect { record(row.id, click) }
  }

  @Test fun pagedRowsSkipUnchangedBodiesAndFenceDisconnectedActions() {
    val recomposer = Recomposer(Dispatchers.Unconfined)
    val composition = headlessComposition(recomposer)
    val clicks = mutableMapOf<String, () -> Unit>()
    val commits = mutableListOf<String>()
    val record: (String, () -> Unit) -> Unit = { id, click -> commits.add(id); clicks[id] = click }
    val events = mutableListOf<Pair<Int,Int>>()
    var owner = Any()
    fun present(version: Int, disabled: Boolean = false, dialog: DengUiConfirm? = null) {
      composition.setContent {
        repeat(16) { index ->
          val label = DengRowLabel("item-$index", DengUiText.Literal("Item $index"), null,
            null, null, DengUiTone.Default,
            if (index == 3 && version >= 2) DengUiAccessory.Checkmark else DengUiAccessory.Empty,
            index == 4 && disabled)
          val click = rememberRowClick(owner, index, label, if (index == 4) dialog else null) {
            events.add(version to index)
          }
          TrackPagedRow(label, click, record)
        }
      }
    }
    try {
      present(1)
      assertEquals(16, commits.size)
      val first = clicks.getValue("item-0")
      val before = clicks.getValue("item-3")
      val enabled = clicks.getValue("item-4")
      commits.clear()
      present(2)
      assertEquals(listOf("item-3"), commits)
      first()
      before()
      clicks.getValue("item-3")()
      assertEquals(listOf(2 to 0, 2 to 3), events)
      present(3, disabled = true)
      enabled()
      clicks.getValue("item-4")()
      present(4)
      val ordinary = clicks.getValue("item-4")
      present(5, dialog = DengUiConfirm(DengUiText.Literal("Delete?"), null, DengUiText.Literal("OK"), null, true))
      ordinary()
      first()
      assertEquals(listOf(2 to 0, 2 to 3, 5 to 0), events)
      owner = Any()
      present(6)
      first()
      clicks.getValue("item-0")()
      assertEquals(listOf(2 to 0, 2 to 3, 5 to 0, 6 to 0), events)
    } finally {
      composition.dispose()
      recomposer.cancel()
    }
    clicks.getValue("item-0")()
    assertEquals(4, events.size)
  }

  @Test fun equalSnapshotsSkipRowsButUseTheLatestActionHandler() {
    val recomposer = Recomposer(Dispatchers.Unconfined)
    val composition = headlessComposition(recomposer)
    val clicks = mutableListOf<() -> Unit>()
    val record: (() -> Unit) -> Unit = { clicks.add(it) }
    val calls = mutableListOf<String>()
    fun present(owner: String, payload: String): DengUiAction {
      val action = DengUiAction(JSONObject(payload), null, false, null)
      val item = DengUiItem.Toggle("flag", DengUiText.Literal("Flag"), null, true, action)
      composition.setContent {
        val trigger = rememberActionHandler { calls.add(owner + it.eventJson!!.getJSONArray("args").get(0)) }
        TrackToggle(item, trigger, record)
      }
      return action
    }
    try {
      val first = present("a", """{"args":[1,{"x":null}],"id":2}""")
      clicks.single()()
      val next = present("b", """{"id":2,"args":[1,{"x":null}]}""")
      assertEquals(first, next)
      assertEquals(first.hashCode(), next.hashCode())
      clicks.single()()
      present("c", """{"id":2,"args":[3,{"x":null}]}""")
      assertEquals(2, clicks.size)
      clicks.last()()
      assertEquals(listOf("a1", "b1", "c3"), calls)
      for (changed in listOf("""[1,{"y":null}]""", """["1",{"x":null}]""",
        """[{"x":null},1]""", """[1,{}]""", """[1,{"x":"null"}]""")) {
        assertTrue(first != first.copy(eventJson = JSONObject("""{"id":2,"args":$changed}""")))
      }
      assertTrue(first != first.copy(openSheet = "details"))
      assertTrue(first != first.copy(dismissSheet = true))
      val dialog = DengUiConfirm(DengUiText.Literal("Confirm"), null, DengUiText.Literal("OK"), null, false)
      assertTrue(first != first.copy(confirm = dialog))
      assertTrue(first.copy(confirm = dialog) != first.copy(confirm = dialog.copy(destructive = true)))
    } finally {
      composition.dispose()
      recomposer.cancel()
    }
  }

  @Test
  fun textRevealsAreIndependentAndInterruptWithoutRestarting() {
    val recomposer = Recomposer(Dispatchers.Unconfined)
    val composition = headlessComposition(recomposer)
    val motion = DengUiMotion(180, "EaseOut", true, 0, 100)
    fun present(t: Long, a: String, b: String, first: Boolean, second: Boolean, scale: Float = 1f) {
      var result: Pair<Boolean, Boolean>? = null
      composition.setContent {
        val x = rememberValueReveal(a, motion, scale) { t }
        val y = rememberValueReveal(b, motion, scale) { t }
        SideEffect { result = x to y }
      }
      assertEquals("time=$t", first to second, result)
    }
    try {
      present(0, "a", "0", false, false)
      present(100, "b", "0", true, false)
      present(200, "c", "1", false, true)
      present(379, "d", "2", false, false)
      present(450, "d", "2", false, false)
      present(559, "e", "2", true, false)
      present(560, "e", "2", false, false, 0f)
      present(880, "f", "3", false, false, 0f)
      present(900, "f", "3", false, false, 2f)
      present(910, "g", "4", true, true, 2f)
      present(1269, "h", "4", false, true, 2f)
      present(1270, "h", "5", false, true, 2f)
    } finally {
      composition.dispose()
      recomposer.cancel()
    }
  }

  @Test
  fun sectionMotionFollowsMoonBitAcrossRealCompositionSlots() {
    val fixture = JSONObject(java.io.File("../../../ui/__snapshot__/row_motion.json").readText())
    val group = JSONObject().put("count", 1).put("columns", 1).put("min_column", 240)
      .put("motion", fixture.getJSONObject("motion"))
    val motion = DengUiGroup.fromJson(group).motion
    val samples = fixture.getJSONArray("samples")
    val recomposer = Recomposer(Dispatchers.Unconfined)
    val composition = headlessComposition(recomposer)
    try {
      for (scale in listOf(1f, 0f)) {
        repeat(samples.length()) { i ->
          val sample = samples.getJSONObject(i)
          val time = sample.getLong("time")
          val ids = sample.getJSONArray("ids")
          val rows = List(ids.length()) { index ->
            val id = ids.getString(index)
            DengUiItem.Row(id, DengUiText.Literal("$id at $time"), null, null, null, DengUiTone.Default)
          }
          val section = DengUiSection("updates", null, null, rows)
          val reveals = mutableListOf<String>()
          composition.setContent {
            val order = rememberRowOrder(section, motion, scale) { time }
            rows.forEachIndexed { index, row ->
              row.WithItemKey(index) {
                val reveal = order.entering()
                if (reveal) SideEffect { reveals.add(row.id) }
              }
            }
          }
          val expected = sample.getJSONArray("reveal")
          assertEquals("time=$time scale=$scale",
            if (scale == 0f) emptyList() else List(expected.length()) { expected.getString(it) }, reveals)
        }
      }
      assertTrue(!motion.shouldReveal(359, 2f))
      assertTrue(motion.shouldReveal(360, 2f))
    } finally {
      composition.dispose()
      recomposer.cancel()
    }
  }

  @Test fun pageAndSheetCanHaveIndependentSources() {
    val fixture = JSONObject(java.io.File("../../../ui/rows/__snapshot__/inventory.json").readText())
    val raw = fixture.getJSONObject("screen")
    assertEquals(null, DengUiScreen.fromJson(raw).rowSource)
    val page = DengUiScreen.fromJson(raw.put("row_source", "catalog"))
    assertEquals("catalog", page.rowSource)
    assertEquals("rows", page.sheetRows.values.single())
    assertEquals(null, DengUiScreen.fromJson(raw.put("row_source", "")).rowSource)
    assertEquals(null, DengUiScreen.fromJson(raw.put("row_source", 42)).rowSource)
  }

  @Test fun multilineEditsUseSeparateEventsAndValidatedLineBounds() {
    val raw = JSONObject(java.io.File("../../../ui/driver/fixtures/navigation/__snapshot__/fields.json").readText())
    val note = DengUiScreen.fromJson(raw).sections.last().items.last() as DengUiItem.TextField
    assertEquals(2, note.minLines)
    assertEquals(5, note.maxLines)
    val edit = note.edit("山\r\n月🌙\r")!!.eventJson!!.getJSONObject("\$dengui_input")
    assertEquals("note", edit.getString("id"))
    assertEquals("text_area", edit.getString("kind"))
    assertEquals("山\n月🌙\n", edit.getString("value"))
    assertEquals(null, note.copy(disabled = true).edit("no"))
    val field = raw.getJSONArray("sections").getJSONObject(1).getJSONArray("items").getJSONObject(1)
    for (invalid in listOf(1, 65, 3.5, "4")) {
      assertTrue(runCatching { DengUiItem.fromJson(field.put("max_lines", invalid)) }.isFailure)
    }
  }

  @Test fun textFieldsMatchMoonBitEvents() {
    val fixture = JSONObject(java.io.File("../../../ui/rows/__snapshot__/inventory.json").readText())
    val screen = DengUiScreen.fromJson(fixture.getJSONObject("screen"))
    val fields = screen.sections.single().items.filterIsInstance<DengUiItem.TextField>()
    assertEquals(2, fields.size)
    assertEquals("query", fields[0].slotKey(1))
    assertEquals(DengUiText.Literal("Part name"), fields[0].placeholder)
    assertEquals(DengUiAction(fixture.getJSONObject("edit"), null, false, null), fields[0].edit("月\r\n光🌙"))
    assertEquals("北区", fields[1].value)
    assertEquals(null, fields[1].edit("change"))
  }

  @Test
  fun inventoryConfirmationRechecksOneLiveRow() {
    val file = java.io.File("../../../ui/rows/__snapshot__/inventory.json")
    val page = JSONObject(file.readText()).getJSONObject("page")
    val items = page.getJSONArray("items")
    val first = items.getJSONObject(0)
    var current = true
    val limits = mutableListOf<Int>()
    val cache = DengRowCache("rows", 2, 1, isCurrent = { current }) { start, size, _ ->
      limits.add(size)
      val selected = org.json.JSONArray()
      repeat(size) { selected.put(items.getJSONObject(start + it)) }
      JSONObject(page.toString()).put("items", selected).put("offset", start)
    }
    val row = cache.row(0) as DengUiItem.Row
    val rowAction = requireNotNull(row.action)
    assertEquals(DengUiText.Literal("Remove"), rowAction.confirm?.confirmLabel)
    val pending = DengPendingAction(rowAction, cache, 0)
    assertEquals(listOf(2), limits)
    assertTrue(pending.matches())
    assertEquals(listOf(2, 1), limits)
    assertTrue(!DengPendingAction(rowAction, cache, 1).matches())
    first.put("disabled", true)
    assertTrue(!pending.matches())
    first.put("disabled", false)
    val action = first.getJSONObject("action")
    val cfg = action.getJSONObject("confirm")
    for (bad in listOf(JSONObject.NULL, false, JSONObject(cfg.toString()).put("destructive", false),
      JSONObject(cfg.toString()).put("confirm_label", JSONObject().put("kind", "literal").put("text", " ")))) {
      action.put("confirm", bad)
      assertEquals(null, cache.row(0, fresh = true))
    }
    action.put("confirm", JSONObject(cfg.toString()).put("body", cfg.getJSONObject("title")))
    assertTrue(!pending.matches())
    action.put("confirm", cfg)
    val reads = limits.size
    current = false
    assertTrue(!pending.matches())
    current = true
    cache.close()
    assertTrue(!pending.matches())
    assertEquals(null, cache.row(0))
    assertEquals(reads, limits.size)
  }

  @Test
  fun onlyInsertedRowsStartANewComposition() {
    val file = java.io.File("../../../demos/reading/__snapshot__/journal.json")
    val screen = DengUiScreen.fromJson(JSONObject(file.readText()))
    val row = screen.sections.last().items.single() as DengUiItem.Row
    val recomposer = Recomposer(Dispatchers.Unconfined)
    // Real composition slots, without rendering any Android views.
    val composition = headlessComposition(recomposer)
    val seen = mutableMapOf<String, Int>()
    var starts = 0
    fun present(head: Int) {
      composition.setContent {
        repeat(3) { index ->
          val item = row.copy(id = "entry-${head - index}")
          item.WithItemKey(index) {
            val token = remember { ++starts }
            SideEffect { seen[item.id] = token }
          }
        }
      }
    }
    try {
      present(3)
      val initial = seen.toMap()
      assertEquals(3, starts)
      present(4)
      assertEquals(4, starts)
      assertEquals(initial["entry-3"], seen["entry-3"])
      assertEquals(initial["entry-2"], seen["entry-2"])
      present(3)
      assertEquals(5, starts)
      assertEquals(initial["entry-3"], seen["entry-3"])
    } finally {
      composition.dispose()
      recomposer.cancel()
    }
  }

  @Test
  fun recentRowsKeepTheirCompositionKeysWhenPrepended() {
    val file = java.io.File("../../../demos/reading/__snapshot__/journal.json")
    val screen = DengUiScreen.fromJson(JSONObject(file.readText()))
    val row = screen.sections.single { it.id == "recent" }.items.single() as DengUiItem.Row
    val prior = (3 downTo 1).map { row.copy(id = "entry-$it") }
    val next = listOf(row.copy(id = "entry-4")) + prior.take(2)
    val previousKeys = prior.mapIndexed { i, item -> item.slotKey(i) }
    val keys = next.mapIndexed { i, item -> item.slotKey(i) }
    assertEquals(previousKeys.take(2), keys.drop(1))
    assertEquals(listOf("entry-4"), keys - previousKeys.toSet())
    assertEquals(1, DengUiItem.Divider.slotKey(1))
    assertEquals(2, row.copy(id = "").slotKey(2))
    assertEquals("2", row.copy(id = "2").slotKey(2))
    assertEquals("goal", screen.sections[1].items.first().slotKey(7))
  }

  @Test
  fun valueAnimationsMatchMoonBitFrames() {
    val cases = org.json.JSONArray(java.io.File("../../../ui/__snapshot__/motion.json").readText())
    assertEquals(4, cases.length())
    repeat(cases.length()) { i ->
      val example = cases.getJSONObject(i)
      val group = JSONObject().put("count",1).put("columns",1).put("min_column",240)
        .put("motion",example.getJSONObject("motion"))
      val motion = DengUiGroup.fromJson(group).motion
      val samples = example.getJSONArray("samples")
      repeat(samples.length()) { j ->
        val sample = samples.getJSONObject(j)
        val frame = sample.getJSONObject("frame")
        val p = if (motion.shouldReveal(null)) motion.easing.transform(sample.getInt("elapsed").toFloat()/motion.ms) else 1f
        assertEquals(frame.getDouble("progress"), p.toDouble(), 0.001)
        assertEquals(frame.getDouble("opacity"), motion.opacity(p).toDouble(), 0.001)
        assertEquals(frame.getDouble("offset_y"), motion.offsetY(p).toDouble(), 0.01)
        assertEquals(frame.getDouble("scale"), motion.scaleAt(p).toDouble(), 0.001)
      }
      assertEquals(example.getJSONObject("burst").getDouble("progress") == 0.0, motion.shouldReveal(100))
      assertEquals(motion.ms > 0, motion.shouldReveal(motion.ms.toLong()))
    }
  }

  @Test
  fun historyPagesMatchTheMoonBitFixture() {
    val file = java.io.File("../../../demos/reading/__snapshot__/history.json")
    val fixture = JSONObject(file.readText())
    val screen = DengUiScreen.fromJson(fixture.getJSONObject("screen"))
    assertEquals("entries", screen.sheetRows["history"])
    val source = fixture.getJSONObject("source")
    val page = fixture.getJSONObject("page")
    var requests = 0
    val cache = DengRowCache("entries", source.getInt("count"), source.getInt("generation")) { _,_,_ ->
      requests++
      page
    }
    repeat(16) { i ->
      val row = cache.row(i) as DengUiItem.Row
      assertEquals("entry-" + (3000-i), row.id)
      assertEquals(i, row.action?.eventJson?.getJSONObject("\$dengui_row")?.getInt("index"))
    }
    assertEquals(null, cache.row(-1))
    assertEquals(null, cache.row(3000))
    assertEquals(1, requests)
    assertEquals(null, cache.row(16))
    val next = DengRowCache("entries", 3000, 3) { _,_,_ -> requests++; page }
    assertEquals(null, next.row(0))
    page.put("generation", 3)
    assertEquals(null, next.row(0))
    val actions = page.getJSONArray("items")
    val rows = org.json.JSONArray(List(16) { i ->
      JSONObject(actions.getJSONObject(i).toString()).apply { put("kind","row"); remove("action") }
    })
    page.put("items", rows)
    assertEquals("entry-3000", (next.row(0) as DengUiItem.Row).id)
    assertEquals(5, requests)
    page.put("offset", 2992)
    assertEquals(null, next.row(2999))
    page.put("items", org.json.JSONArray(List(8) { rows.getJSONObject(it) }))
    assertTrue(next.row(2999) != null)
    page.put("offset", 16).put("items", org.json.JSONArray(List(16) { JSONObject().put("kind","divider") }))
    assertEquals(null, next.row(16))
    page.put("generation", 2).put("offset", 0).put("items", actions)
    assertEquals(null, DengRowCache("different",3000,2) { _,_,_ -> page }.row(0))
    page.put("items", org.json.JSONArray(List(16) { i -> actions.getJSONObject(15-i) }))
    assertEquals(null, DengRowCache("entries",3000,2) { _,_,_ -> page }.row(0))
  }

  @Test
  fun parsesMoonBitJournalSnapshot() {
    val file = java.io.File("../../../demos/reading/__snapshot__/journal.json")
    val screen = DengUiScreen.fromJson(JSONObject(file.readText()))
    assertEquals("journal", screen.id)
    val style = requireNotNull(screen.style)
    assertEquals(220, style.motionMs)
    assertEquals(1, style.columns(771f, 1f))
    assertEquals(2, style.columns(772f, 1f))
    assertEquals(1, style.columns(1024f, 1.5f))
    val wide = screen.groups(1024f, 1f)
    assertEquals(listOf(2, 1), wide.map { it.columns })
    assertEquals(listOf(listOf("summary", "settings"), listOf("recent")), wide.map { it.sections.map { section -> section.id } })
    assertEquals(6, wide.first().motion?.rise)
    assertEquals(97, wide.last().motion?.scale)
    assertEquals("EaseInOut", wide.last().motion?.curve)
    val compact = screen.groups(1024f, 1.5f, reduceMotion = true)
    assertEquals(listOf(1, 1), compact.map { it.columns })
    assertTrue(compact.all { it.motion == null })
    val invalid = screen.copy(layout = screen.layout?.take(1))
    assertEquals(screen.sections, invalid.groups(1024f, 1f).flatMap { it.sections })
    val goal = screen.sections.flatMap { it.items }
      .filterIsInstance<DengUiItem.Picker>().single { it.id == "goal" }
    val event = requireNotNull(goal.options.first().action.eventJson).getJSONArray("event")
    assertEquals(2, event.length())
    assertEquals("SetGoal", event.getString(0))
    assertEquals("Twenty", event.getString(1))
    val reset = screen.sheets.single().sections.last().items.last() as DengUiItem.Button
    assertEquals("Reset", reset.button.action.eventJson?.getString("event"))
    assertTrue(reset.button.action.confirm?.destructive == true)
    assertTrue(reset.button.action.dismissSheet)
  }

  @Test
  fun parsesScreenWithConfirmAndEmbeddedSheet() {
    val raw = """
      {
        "id": "explore_ui",
        "title": { "kind": "key", "key": "explore.title", "args": {} },
        "title_mode": "large",
        "sections": [
          {
            "id": "roam",
            "header": { "kind": "key", "key": "explore.section_roam", "args": {} },
            "footer": null,
            "items": [
              {
                "kind": "row",
                "id": "roam_hero",
                "title": { "kind": "literal", "text": "#MORI9F2A11C" },
                "subtitle": { "kind": "literal", "text": "(2, -1)" },
                "value": null,
                "icon": "buildings",
                "tone": "default",
                "accessory": { "kind": "none" },
                "disabled": false,
                "action": null,
                "actions": []
              }
            ]
          },
          {
            "id": "danger",
            "header": null,
            "footer": null,
            "items": [
              {
                "kind": "button",
                "button": {
                  "id": "sign_out",
                  "label": { "kind": "key", "key": "me.sign_out", "args": {} },
                  "icon": "sign_out",
                  "role": "destructive",
                  "disabled": false,
                  "action": {
                    "event_json": { "type": "sign_out" },
                    "open_sheet": null,
                    "dismiss_sheet": false,
                    "confirm": {
                      "title": { "kind": "key", "key": "me.sign_out_confirm_title", "args": {} },
                      "body": null,
                      "confirm_label": { "kind": "key", "key": "me.sign_out", "args": {} },
                      "cancel_label": { "kind": "key", "key": "app.cancel", "args": {} },
                      "destructive": true
                    }
                  }
                }
              }
            ]
          }
        ],
        "sheets": [
          {
            "id": "lit_windows",
            "title": { "kind": "key", "key": "explore.blocks_sheet_title", "args": {} },
            "sections": [
              {
                "id": "homes",
                "header": null,
                "footer": null,
                "items": [
                  {
                    "kind": "row",
                    "id": "h0",
                    "title": { "kind": "literal", "text": "#MORI9F2A11C" },
                    "subtitle": { "kind": "literal", "text": "(2, -1)" },
                    "value": null,
                    "icon": "buildings",
                    "tone": "default",
                    "accessory": { "kind": "checkmark" },
                    "disabled": false,
                    "action": { "event_json": { "type": "select_roaming_home", "handle": "#MORI9F2A11C" }, "open_sheet": null, "dismiss_sheet": true, "confirm": null },
                    "actions": []
                  }
                ]
              }
            ]
          }
        ]
      }
    """
    val screen = DengUiScreen.fromJson(JSONObject(raw))
    assertEquals("explore_ui", screen.id)
    assertEquals(DengUiTitleMode.Large, screen.titleMode)
    assertEquals(1, screen.sheets.size)
    assertEquals("[explore.title]", screen.title.resolve { k, _ -> "[$k]" })

    val btn = (screen.sections[1].items[0] as DengUiItem.Button).button
    assertEquals(DengUiButtonRole.Destructive, btn.role)
    assertTrue(btn.action.confirm?.destructive == true)

    val row = screen.sheets[0].sections[0].items[0] as DengUiItem.Row
    assertTrue(row.action?.dismissSheet == true)
    assertEquals("select_roaming_home", row.action?.eventJson?.optString("type"))
  }

  @Test fun decodesUnifiedSvgAndAssetIconsAndRejectsInvalid() {
    val svg = DengUiIcon.fromWire("svg:M3 13h4l3-7 4 14 3-7h4")
    assertTrue(svg is DengUiIcon.Svg)
    assertEquals("svg:M3 13h4l3-7 4 14 3-7h4", svg?.wire)

    val asset = DengUiIcon.fromWire("asset:icons/pulse.png")
    assertTrue(asset is DengUiIcon.Asset)
    assertEquals("asset:icons/pulse.png", asset?.wire)

    for (bad in listOf("unknown", "svg:", "svg:<script>", "svg:123", "asset:", "asset:../secret.png", "asset:/abs.png")) {
      assertEquals(null, DengUiIcon.fromWire(bad))
    }
  }

  @Test fun expressiveControlsRefreshAndNodesDecodeAndEmitInputs() {
    val slider = DengUiItem.fromJson(JSONObject(
      """{"kind":"slider","id":"vol","title":{"kind":"literal","text":"Volume"},"value":0.5,"min":0,"max":1,"step":0.25,"label":null,"disabled":false}"""
    )) as DengUiItem.Slider
    val sliderInput = slider.edit(2.0)!!.eventJson!!.getJSONObject("\$dengui_input")
    assertEquals("vol", sliderInput.getString("id"))
    assertEquals("slider", sliderInput.getString("kind"))
    assertEquals(1.0, sliderInput.getDouble("value"), 0.001)

    val picker = DengUiItem.fromJson(JSONObject(
      """{"kind":"date_picker","id":"due","title":{"kind":"literal","text":"Due"},"value":"2026-12-16","mode":"date","min":"2026-01-01","max":"2027-01-01","disabled":false}"""
    )) as DengUiItem.DatePicker
    assertEquals(null, picker.edit("invalid"))
    val dateInput = picker.edit("2026-12-25")!!.eventJson!!.getJSONObject("\$dengui_input")
    assertEquals("due", dateInput.getString("id"))
    assertEquals("date", dateInput.getString("kind"))
    assertEquals("2026-12-25", dateInput.getString("value"))

    val menu = DengUiItem.fromJson(JSONObject(
      """{"kind":"menu","id":"more","title":{"kind":"literal","text":"More"},"icon":"sparkles","disabled":false,"actions":[{"id":"pin","label":{"kind":"literal","text":"Pin"},"icon":null,"role":"plain","disabled":false,"action":{"event_json":{"event":"Pin"},"open_sheet":null,"dismiss_sheet":false,"confirm":null}}]}"""
    )) as DengUiItem.Menu
    assertEquals("more", menu.slotKey(0))
    assertEquals(1, menu.actions.size)

    val row = DengUiItem.fromJson(JSONObject(
      """{"kind":"row","id":"r1","title":{"kind":"literal","text":"Task"},"subtitle":null,"value":null,"icon":null,"tone":"default","accessory":{"kind":"none"},"disabled":false,"action":null,"actions":[{"id":"del","label":{"kind":"literal","text":"Delete"},"icon":null,"role":"destructive","disabled":false,"action":{"event_json":{"event":"Del"},"open_sheet":null,"dismiss_sheet":false,"confirm":null}}]}"""
    )) as DengUiItem.Row
    assertEquals(1, row.actions.size)

    val node = DengNode.fromJson(JSONObject(
      """{"kind":"wrap","slot":-1,"children":[{"kind":"scroll","slot":-1,"children":[{"kind":"image","slot":0,"children":[],"gap":0,"run_gap":0,"align":"stretch","axis":"","below":0,"weight":2,"typography":null,"image":{"src":"https://example.com/cover.jpg","dark":"https://example.com/cover.jpg","fit":"cover","ratio":1.5},"control":null,"caption":null,"modifiers":[{"kind":"padding","top":4,"trailing":8,"bottom":4,"leading":8},{"kind":"clip_rounded","radius":12},{"kind":"shadow","elevation":2}]}],"gap":0,"run_gap":0,"align":"stretch","axis":"horizontal","below":0,"weight":1,"typography":null,"image":null,"control":null,"caption":null,"modifiers":[{"kind":"size","width":200}]}],"gap":8,"run_gap":12,"align":"center","axis":"","below":0,"weight":0,"typography":null,"image":null,"control":null,"caption":null}"""
    ), listOf(DengUiItem.Row("img", DengUiText.Literal("Cover"), null, null, null, DengUiTone.Default)))
    assertEquals(12, node.runGap)
    assertEquals("horizontal", node.children[0].axis)
    assertEquals(2, node.children[0].children[0].modifiers.first { it.kind == "shadow" }.elevation)
    assertEquals(2, node.children[0].children[0].weight)
  }

  @Composable
  private fun SlotCounterParent(
    store: DengSlotStore,
    onParent: () -> Unit,
    onStatus: (String?) -> Unit,
    onVol: (Double?) -> Unit,
  ) {
    onParent()
    CompositionLocalProvider(LocalDengSlots provides store) {
      SlotCounterStatusLeaf(onStatus)
      SlotCounterVolLeaf(onVol)
    }
  }

  @Composable
  private fun SlotCounterStatusLeaf(onStatus: (String?) -> Unit) {
    val sub = LocalDengSlots.current?.cell("status")?.subtitle
    onStatus(sub?.let { (it as? DengUiText.Literal)?.text })
  }

  @Composable
  private fun SlotCounterVolLeaf(onVol: (Double?) -> Unit) {
    val vol = LocalDengSlots.current?.cell("vol")?.numberValue
    onVol(vol)
  }

  @Test fun valuesPatchRecomposesOnlyTargetedSlotLeaf() {
    val clock = BroadcastFrameClock()
    val scope = CoroutineScope(Dispatchers.Unconfined + clock)
    val recomposer = Recomposer(scope.coroutineContext)
    val composition = headlessComposition(recomposer)
    val recomposeJob = scope.launch { recomposer.runRecomposeAndApplyChanges() }

    val store = DengSlotStore()
    val screen = DengUiScreen.fromJson(JSONObject("""
      {
        "id": "home",
        "title": {"kind":"literal","text":"Home"},
        "title_mode": "large",
        "sections": [
          {
            "id": "main",
            "header": null,
            "footer": null,
            "items": [
              {"kind":"row","id":"status","title":{"kind":"literal","text":"Idle"},"subtitle":{"kind":"literal","text":"Wait"},"value":null,"icon":null,"tone":"default","accessory":{"kind":"none"},"disabled":false,"action":null,"actions":[]},
              {"kind":"slider","id":"vol","title":{"kind":"literal","text":"Vol"},"value":0.25,"min":0,"max":1,"step":0.05,"label":null,"disabled":false}
            ]
          }
        ],
        "sheets": []
      }
    """))
    store.syncFrom(screen)

    var parentCount = 0
    var statusCount = 0
    var volCount = 0
    var lastStatusSub: String? = null
    var lastVol: Double? = null

    try {
      composition.setContent {
        SlotCounterParent(
          store = store,
          onParent = { parentCount += 1 },
          onStatus = { statusCount += 1; lastStatusSub = it },
          onVol = { volCount += 1; lastVol = it },
        )
      }
      clock.sendFrame(1L)
      assertEquals(1, parentCount)
      assertEquals(1, statusCount)
      assertEquals(1, volCount)
      assertEquals("Wait", lastStatusSub)
      assertEquals(0.25, lastVol!!, 0.0001)

      // Patch ONLY "vol": parent and sibling "status" leaf must stay at 1 recomposition
      store.applyPatch(JSONObject().put("vol", 0.75))
      Snapshot.sendApplyNotifications()
      clock.sendFrame(2L)
      assertEquals(1, parentCount)
      assertEquals(1, statusCount)
      assertEquals(2, volCount)
      assertEquals(0.75, lastVol!!, 0.0001)

      // Patch ONLY "status.$subtitle": parent and "vol" leaf must stay untouched
      store.applyPatch(JSONObject().put("status.\$subtitle", JSONObject.NULL))
      Snapshot.sendApplyNotifications()
      clock.sendFrame(3L)
      assertEquals(1, parentCount)
      assertEquals(2, statusCount)
      assertEquals(2, volCount)
      assertEquals(null, lastStatusSub)
    } finally {
      recomposeJob.cancel()
      composition.dispose()
      recomposer.cancel()
    }
  }

  @Test fun unsyncedSlotCellPreservesFallbackWhilePatchedNullClearsIt() {
    val store = DengSlotStore()
    val screen = DengUiScreen.fromJson(JSONObject("""
      {
        "id": "home",
        "title": {"kind":"literal","text":"Home"},
        "title_mode": "large",
        "sections": [
          {
            "id": "main",
            "header": null,
            "footer": null,
            "items": [
              {"kind":"row","id":"status","title":{"kind":"literal","text":"Idle"},"subtitle":{"kind":"literal","text":"Wait"},"value":{"kind":"literal","text":"+15 pages"},"icon":null,"tone":"default","accessory":{"kind":"none"},"disabled":false,"action":null,"actions":[]},
              {"kind":"slider","id":"vol","title":{"kind":"literal","text":"Vol"},"value":0.25,"min":0,"max":1,"step":0.05,"label":{"kind":"literal","text":"25%"},"disabled":false},
              {"kind":"progress","id":"sync","title":{"kind":"literal","text":"Sync"},"completed":2,"total":10,"label":{"kind":"literal","text":"20%"}}
            ]
          }
        ],
        "sheets": []
      }
    """))
    store.syncFrom(screen)

    // Synced screen rows/controls record explicit slot presence.
    val syncedRow = store.cell("status")
    assertTrue(syncedRow.hasSubtitle)
    assertTrue(syncedRow.hasValueText)
    assertEquals(DengUiText.Literal("Wait"), syncedRow.subtitle)
    assertEquals(DengUiText.Literal("+15 pages"), syncedRow.valueText)
    assertTrue(store.cell("vol").hasLabelText)
    assertTrue(store.cell("sync").hasProgressCompleted)

    // Unsynced IDs (e.g. paged rows like entry-2997) keep has* false so fallback text renders.
    val pagedCell = store.cell("entry-2997")
    assertFalse(pagedCell.hasSubtitle)
    assertFalse(pagedCell.hasValueText)
    assertFalse(pagedCell.hasLabelText)
    assertFalse(pagedCell.hasProgressCompleted)

    // Explicit null $values patches keep has* true so cleared optional fields override fallbacks.
    store.applyPatch(JSONObject("""
      {
        "status.${'$'}subtitle": null,
        "status.${'$'}value": null,
        "vol.${'$'}label": null,
        "sync": {"completed": null, "label": "Preparing"}
      }
    """))
    assertTrue(syncedRow.hasSubtitle)
    assertNull(syncedRow.subtitle)
    assertTrue(syncedRow.hasValueText)
    assertNull(syncedRow.valueText)
    assertTrue(store.cell("vol").hasLabelText)
    assertNull(store.cell("vol").labelText)
    assertTrue(store.cell("sync").hasProgressCompleted)
    assertNull(store.cell("sync").progressCompleted)

    store.reset()
    assertFalse(syncedRow.hasSubtitle)
    assertFalse(syncedRow.hasValueText)
    assertFalse(store.cell("vol").hasLabelText)
    assertFalse(store.cell("sync").hasProgressCompleted)
  }

  @Test fun applyValuesPatchUpdatesAllScreenSlotTypes() {
    val rawScreen = JSONObject("""
      {
        "id": "home",
        "title": {"kind":"literal","text":"Home"},
        "title_mode": "large",
        "sections": [
          {
            "id": "main",
            "header": null,
            "footer": null,
            "items": [
              {"kind":"row","id":"status","title":{"kind":"literal","text":"Idle"},"subtitle":{"kind":"literal","text":"Wait"},"value":{"kind":"literal","text":"0"},"icon":null,"tone":"default","accessory":{"kind":"none"},"disabled":false,"action":null,"actions":[]},
              {"kind":"slider","id":"vol","title":{"kind":"literal","text":"Vol"},"value":0.25,"min":0,"max":1,"step":0.05,"label":{"kind":"literal","text":"25%"},"disabled":false},
              {"kind":"text_field","id":"query","title":{"kind":"literal","text":"Search"},"value":"ab","placeholder":{"kind":"literal","text":""},"disabled":false},
              {"kind":"date_picker","id":"due","title":{"kind":"literal","text":"Due"},"value":"2026-12-16","mode":"date","min":null,"max":null,"disabled":false},
              {"kind":"toggle","id":"alerts","title":{"kind":"literal","text":"Alerts"},"subtitle":null,"checked":false,"action":{"event_json":{"event":"toggle"},"open_sheet":null,"dismiss_sheet":false,"confirm":null}},
              {"kind":"progress","id":"sync","title":{"kind":"literal","text":"Sync"},"completed":2,"total":10,"label":{"kind":"literal","text":"20%"}}
            ]
          }
        ],
        "sheets": []
      }
    """)
    val values = JSONObject("""
      {
        "${'$'}title": "Home *",
        "status": "Done",
        "status.${'$'}subtitle": null,
        "status.${'$'}value": "2",
        "vol": 0.8,
        "vol.${'$'}label": null,
        "query": "xyz",
        "due": "2026-12-20",
        "alerts": true,
        "sync": {"completed": 5, "label": "50%"}
      }
    """)
    val envelope = JSONObject().put("\$values", values)
    assertTrue(isValuesPatchJson(envelope))

    val mergedJson = applyValuesPatchJson(rawScreen, values)
    val fromMerged = DengUiScreen.fromJson(mergedJson)
    val fromApply = DengUiScreen.fromJson(rawScreen).applyValuesPatch(values)
    assertEquals(fromApply, fromMerged)

    assertEquals(DengUiText.Literal("Home *"), fromApply.title)
    val items = fromApply.sections[0].items
    val row = items[0] as DengUiItem.Row
    assertEquals(DengUiText.Literal("Done"), row.title)
    assertEquals(null, row.subtitle)
    assertEquals(DengUiText.Literal("2"), row.value)
    val slider = items[1] as DengUiItem.Slider
    assertEquals(0.8, slider.value, 0.0001)
    assertEquals(null, slider.label)
    assertEquals("xyz", (items[2] as DengUiItem.TextField).value)
    assertEquals("2026-12-20", (items[3] as DengUiItem.DatePicker).value)
    assertEquals(true, (items[4] as DengUiItem.Toggle).checked)
    val prog = items[5] as DengUiItem.Progress
    assertEquals(5, prog.completed)
    assertEquals(DengUiText.Literal("50%"), prog.label)
  }

  @Test fun sliderThrottleCoalesces120HzAndFlushesFinalValue() = runBlocking {
    var clockNanos = 0L
    val sent = mutableListOf<Double>()
    val throttle = DengSliderThrottle(
      intervalNanos = 32_000_000L,
      clock = { clockNanos },
      scope = this,
      onSend = { sent.add(it) },
    )
    throttle.onInput(0.1)
    assertEquals(listOf(0.1), sent)

    clockNanos = 8_000_000L
    throttle.onInput(0.2)
    clockNanos = 16_000_000L
    throttle.onInput(0.3)
    clockNanos = 24_000_000L
    throttle.onInput(0.4)
    assertEquals(1, sent.size)

    clockNanos = 40_000_000L
    delay(45)
    assertEquals(2, sent.size)
    assertEquals(0.4, sent[1], 0.0001)

    throttle.onInput(0.5)
    throttle.flush(0.95)
    assertEquals(0.95, sent.last(), 0.0001)
  }

  @Test fun routeVisitMemoryPreservesLazyListStateAcrossPushPopAndTabSwitch() {
    val clock = BroadcastFrameClock()
    val scope = CoroutineScope(Dispatchers.Unconfined + clock)
    val recomposer = Recomposer(scope.coroutineContext)
    val composition = headlessComposition(recomposer)
    val job = scope.launch { recomposer.runRecomposeAndApplyChanges() }

    val activeRoute = androidx.compose.runtime.mutableStateOf(
      DengRoutePath(version = 1, tab = 0, path = listOf(1), retained = setOf(1, 2), presented = false)
    )
    var seenState: LazyListState? = null

    try {
      composition.setContent {
        seenState = rememberDengVisit(activeRoute.value) { LazyListState(firstVisibleItemIndex = 0) }
      }
      clock.sendFrame(1L)
      val rootTab1 = seenState!!

      // Push child 10 onto tab 0: gets a fresh LazyListState
      activeRoute.value = DengRoutePath(version = 2, tab = 0, path = listOf(1, 10), retained = setOf(1, 2, 10), presented = false)
      Snapshot.sendApplyNotifications()
      clock.sendFrame(2L)
      val child10 = seenState!!
      assertTrue(child10 !== rootTab1)

      // Switch to tab 1 (entry 2)
      activeRoute.value = DengRoutePath(version = 3, tab = 1, path = listOf(2), retained = setOf(1, 2, 10), presented = false)
      Snapshot.sendApplyNotifications()
      clock.sendFrame(3L)
      val rootTab2 = seenState!!
      assertTrue(rootTab2 !== rootTab1 && rootTab2 !== child10)

      // Switch back to tab 0 (still on child10): same child10 instance preserved
      activeRoute.value = DengRoutePath(version = 4, tab = 0, path = listOf(1, 10), retained = setOf(1, 2, 10), presented = false)
      Snapshot.sendApplyNotifications()
      clock.sendFrame(4L)
      assertTrue(seenState === child10)

      // Pop back to rootTab1 (10 evicted from retained): same rootTab1 instance restored
      activeRoute.value = DengRoutePath(version = 5, tab = 0, path = listOf(1), retained = setOf(1, 2), presented = false)
      Snapshot.sendApplyNotifications()
      clock.sendFrame(5L)
      assertTrue(seenState === rootTab1)

      // Re-push entry 10 later: since 10 was evicted, creates a new LazyListState
      activeRoute.value = DengRoutePath(version = 6, tab = 0, path = listOf(1, 10), retained = setOf(1, 2, 10), presented = false)
      Snapshot.sendApplyNotifications()
      clock.sendFrame(6L)
      assertTrue(seenState !== child10)
    } finally {
      job.cancel()
      composition.dispose()
      recomposer.cancel()
    }
  }

  @Test fun compositionDecodesGradientsAndMaterialsAndRejectsMalformedSpecs() {
    val validJson = """
      {"kind":"column","slot":-1,"children":[{"kind":"text","slot":0,"children":[],"gap":0,"run_gap":0,"align":"stretch","axis":"","below":0,"weight":0,"typography":{"size":24,"weight":700,"line_height":1.3,"tracking":0,"color":null,"gradient":{"kind":"radial","angle":0,"cx":30,"cy":40,"stops":[{"position":0,"paint":{"light":16777215,"dark":15793151,"opacity":100}},{"position":100,"paint":{"light":8246268,"dark":3714559,"opacity":100}}]},"heading":2},"modifiers":[{"kind":"material","material":"thin"}]}],"gap":8,"run_gap":0,"align":"stretch","axis":"","below":0,"weight":0,"typography":null,"image":null,"control":null,"caption":null,"modifiers":[{"kind":"padding","top":12,"trailing":16,"bottom":12,"leading":16},{"kind":"clip_rounded","radius":16},{"kind":"shadow","elevation":2},{"kind":"material","material":"regular"},{"kind":"gradient","gradient":{"kind":"linear","angle":135,"cx":50,"cy":50,"stops":[{"position":0,"paint":{"light":1013614,"dark":1265226,"opacity":92}},{"position":100,"paint":{"light":1920728,"dark":1981066,"opacity":88}}]}}]}
    """.trimIndent()
    val items = listOf(DengUiItem.Row("hero", DengUiText.Literal("Studio"), null, null, null, DengUiTone.Default))
    val node = DengNode.fromJson(JSONObject(validJson), items)
    val rootGrad = node.modifiers.first { it.kind == "gradient" }.gradient
    assertEquals("regular", node.modifiers.first { it.kind == "material" }.material)
    assertEquals("linear", rootGrad?.kind)
    assertEquals(135, rootGrad?.angle)
    assertEquals("thin", node.children[0].modifiers.first { it.kind == "material" }.material)
    assertEquals("radial", node.children[0].typography?.gradient?.kind)
    assertNotNull(rootGrad?.toBrush(false))
    assertNotNull(node.children[0].typography?.gradient?.toBrush(true))

    var failedMaterial = false
    try {
      DengNode.fromJson(JSONObject(validJson.replace("\"regular\"", "\"frosted\"")), items)
    } catch (_: IllegalArgumentException) {
      failedMaterial = true
    }
    assertTrue(failedMaterial)

    var failedStops = false
    try {
      DengNode.fromJson(
        JSONObject("""{"kind":"column","slot":-1,"children":[],"gap":0,"run_gap":0,"align":"stretch","axis":"","below":0,"weight":0,"modifiers":[{"kind":"gradient","gradient":{"kind":"linear","angle":90,"cx":50,"cy":50,"stops":[{"position":0,"paint":{"light":0,"dark":0,"opacity":100}}]}}]}"""),
        emptyList(),
      )
    } catch (_: IllegalArgumentException) {
      failedStops = true
    }
    assertTrue(failedStops)
  }

  @Test fun customSlotAndToastDecodeValidateAndSurviveValuesPatch() {
    val customItems = listOf(
      DengUiItem.Row("waveform", DengUiText.Literal("Waveform fallback"), null, null, null, DengUiTone.Default),
    )
    val customNode = DengNode.fromJson(
      JSONObject("""{"kind":"custom","slot":0,"children":[],"gap":0,"run_gap":0,"align":"stretch","axis":"","below":0,"weight":0,"custom":{"id":"waveform","slice":"telemetry","ratio":1.8},"modifiers":[{"kind":"clip_rounded","radius":12}]}"""),
      customItems,
    )
    assertEquals("waveform", customNode.custom?.id)
    assertEquals("telemetry", customNode.custom?.slice)
    assertEquals(1.8f, customNode.custom?.ratio ?: 0f, 0.001f)

    var rejectedCustom = false
    try {
      DengNode.fromJson(
        JSONObject("""{"kind":"custom","slot":0,"children":[],"gap":0,"run_gap":0,"align":"stretch","axis":"","below":0,"weight":0,"custom":{"id":"bad/id","slice":"telemetry","ratio":1.8},"modifiers":[{"kind":"clip_rounded","radius":12}]}"""),
        customItems,
      )
    } catch (_: IllegalArgumentException) {
      rejectedCustom = true
    }
    assertTrue(rejectedCustom)

    val screen = DengUiScreen.fromJson(JSONObject("""
      {
        "id": "home",
        "title": {"kind": "literal", "text": "Home"},
        "title_mode": "large",
        "sections": [],
        "sheets": [],
        "toast": {
          "id": "t-1",
          "message": {"kind": "literal", "text": "Saved preset"},
          "tone": "positive",
          "duration_ms": 2500,
          "action": {
            "id": "undo",
            "label": {"kind": "literal", "text": "Undo"},
            "icon": null,
            "role": "secondary",
            "disabled": false,
            "action": {"event_json": {"event": "Undo"}, "open_sheet": null, "dismiss_sheet": false, "confirm": null}
          },
          "on_dismiss": {"event_json": {"event": "DismissToast"}, "open_sheet": null, "dismiss_sheet": false, "confirm": null}
        }
      }
    """.trimIndent()))
    assertEquals("t-1", screen.toast?.id)
    assertEquals(DengUiTone.Positive, screen.toast?.tone)
    assertEquals(2500, screen.toast?.durationMs)
    assertEquals("undo", screen.toast?.action?.id)

    val patched = screen.applyValuesPatch(JSONObject("""{"${'$'}title":"Home *"}"""))
    assertEquals("t-1", patched.toast?.id)
    assertEquals(DengUiText.Literal("Home *"), patched.title)
  }

  @Test fun searchFocusAndShortcutsDecodeValidatePreserveValuesAndMatchKeys() {
    val screen = DengUiScreen.fromJson(JSONObject("""
      {
        "id": "studio",
        "title": {"kind": "literal", "text": "Studio"},
        "title_mode": "large",
        "sections": [],
        "sheets": [],
        "search": {
          "id": "channel-search",
          "value": "gpu",
          "placeholder": {"kind": "literal", "text": "Search channels"},
          "disabled": false,
          "on_submit": {"event_json": {"event": "SubmitSearch"}, "open_sheet": null, "dismiss_sheet": false, "confirm": null}
        },
        "focus": {"id": "channel-search", "seq": 1},
        "shortcuts": [
          {
            "id": "sc-search",
            "key": "k",
            "modifiers": ["primary"],
            "label": {"kind": "literal", "text": "Focus Search"},
            "action": {"event_json": {"event": "FocusSearch"}, "open_sheet": null, "dismiss_sheet": false, "confirm": null},
            "allow_in_input": true
          },
          {
            "id": "sc-slash",
            "key": "slash",
            "modifiers": [],
            "label": null,
            "action": {"event_json": {"event": "QuickFind"}, "open_sheet": null, "dismiss_sheet": false, "confirm": null},
            "allow_in_input": false
          },
          {
            "id": "sc-enter",
            "key": "enter",
            "modifiers": ["shift", "alt"],
            "label": null,
            "action": {"event_json": {"event": "Run"}, "open_sheet": null, "dismiss_sheet": false, "confirm": null},
            "allow_in_input": false
          }
        ]
      }
    """.trimIndent()))
    assertEquals("channel-search", screen.search?.id)
    assertEquals("gpu", screen.search?.value)
    assertEquals(DengUiFocus("channel-search", 1), screen.focus)
    assertEquals(3, screen.shortcuts.size)

    // $values patch preserves search, focus, and shortcuts.
    val patched = screen.applyValuesPatch(JSONObject("""{"${'$'}title":"Studio *"}"""))
    assertEquals(screen.search, patched.search)
    assertEquals(screen.focus, patched.focus)
    assertEquals(screen.shortcuts, patched.shortcuts)

    // Search edit accepts single-line and rejects multiline.
    assertNotNull(screen.search?.edit("audio"))
    assertNull(screen.search?.edit("line1\nline2"))

    // Reject malformed search, focus, and shortcuts.
    assertTrue(runCatching {
      DengUiSearch.fromJson(JSONObject("""{"id":"${'$'}bad","value":"","placeholder":null,"disabled":false,"on_submit":null}"""))
    }.isFailure)
    assertTrue(runCatching {
      DengUiFocus.fromJson(JSONObject("""{"id":"f","seq":0}"""))
    }.isFailure)
    assertTrue(runCatching {
      DengUiShortcut.fromJson(JSONObject("""{"id":"sc","key":"f13","modifiers":["primary"],"label":null,"action":{"event_json":{"event":"X"},"open_sheet":null,"dismiss_sheet":false,"confirm":null},"allow_in_input":false}"""))
    }.isFailure)
    assertTrue(runCatching {
      DengUiShortcut.fromJson(JSONObject("""{"id":"sc","key":"k","modifiers":["primary","primary"],"label":null,"action":{"event_json":{"event":"X"},"open_sheet":null,"dismiss_sheet":false,"confirm":null},"allow_in_input":false}"""))
    }.isFailure)

    // matchesDengShortcut handles modifiers, named keys, and textInputFocused guard.
    val primaryK = screen.shortcuts[0]
    val bareSlash = screen.shortcuts[1]
    val shiftAltEnter = screen.shortcuts[2]
    assertTrue(matchesDengShortcut(primaryK, Key.K, isCtrl = true, isMeta = false, isShift = false, isAlt = false, textInputFocused = true))
    assertTrue(matchesDengShortcut(primaryK, Key.K, isCtrl = false, isMeta = true, isShift = false, isAlt = false, textInputFocused = false))
    assertFalse(matchesDengShortcut(primaryK, Key.K, isCtrl = true, isMeta = false, isShift = true, isAlt = false, textInputFocused = false))
    assertTrue(matchesDengShortcut(bareSlash, Key.Slash, isCtrl = false, isMeta = false, isShift = false, isAlt = false, textInputFocused = false))
    assertFalse(matchesDengShortcut(bareSlash, Key.Slash, isCtrl = false, isMeta = false, isShift = false, isAlt = false, textInputFocused = true))
    assertTrue(matchesDengShortcut(shiftAltEnter, Key.Enter, isCtrl = false, isMeta = false, isShift = true, isAlt = true, textInputFocused = false))
  }

  @Test
  fun enhancedTextFieldAndSearchPickerDecodeValidateAndPatchSlots() {
    val rawScreen = JSONObject("""
      {
        "id": "signup",
        "title": {"kind": "literal", "text": "Sign up"},
        "title_mode": "large",
        "sections": [
          {
            "id": "account",
            "header": null,
            "footer": null,
            "items": [
              {
                "kind": "text_field",
                "id": "email",
                "title": {"kind": "literal", "text": "Email"},
                "value": "bad",
                "placeholder": {"kind": "literal", "text": "you@example.com"},
                "disabled": false,
                "keyboard": "email",
                "submit_label": "next",
                "on_submit": {"event_json": {"event": "FocusPassword"}, "open_sheet": null, "dismiss_sheet": false, "confirm": null},
                "error": {"kind": "literal", "text": "Invalid email"}
              },
              {
                "kind": "text_field",
                "id": "password",
                "title": {"kind": "literal", "text": "Password"},
                "value": "pw",
                "placeholder": null,
                "disabled": false,
                "secure": true,
                "submit_label": "go"
              },
              {
                "kind": "text_area",
                "id": "bio",
                "title": {"kind": "literal", "text": "Bio"},
                "value": "a\nb",
                "placeholder": null,
                "disabled": false,
                "min_lines": 2,
                "max_lines": 4,
                "error": {"kind": "literal", "text": "Too long"}
              },
              {
                "kind": "search_picker",
                "id": "country",
                "title": {"kind": "literal", "text": "Country"},
                "selected": "fr",
                "placeholder": {"kind": "literal", "text": "Search countries"},
                "clearable": true,
                "disabled": false,
                "options": [
                  {"value": "cn", "label": {"kind": "literal", "text": "China"}, "detail": {"kind": "literal", "text": "+86"}},
                  {"value": "fr", "label": {"kind": "literal", "text": "France"}, "detail": {"kind": "literal", "text": "+33"}},
                  {"value": "jp", "label": {"kind": "literal", "text": "Japan"}, "detail": {"kind": "literal", "text": "+81"}, "icon": "globe"}
                ]
              }
            ]
          }
        ],
        "sheets": []
      }
    """.trimIndent())
    val screen = DengUiScreen.fromJson(rawScreen)

    val email = screen.sections[0].items[0] as DengUiItem.TextField
    assertEquals(DengUiKeyboard.Email, email.keyboard)
    assertEquals(DengUiSubmitLabel.Next, email.submitLabel)
    assertNotNull(email.onSubmit)
    assertEquals(DengUiText.Literal("Invalid email"), email.error)

    val pw = screen.sections[0].items[1] as DengUiItem.TextField
    assertTrue(pw.secure)
    assertEquals(DengUiSubmitLabel.Go, pw.submitLabel)

    val picker = screen.sections[0].items[3] as DengUiItem.SearchPicker
    assertEquals("fr", picker.selected)
    assertNotNull(picker.select("jp"))
    assertNotNull(picker.select(""))
    assertNull(picker.select("zz"))

    val store = DengSlotStore()
    store.syncFrom(screen)
    assertEquals(DengUiText.Literal("Invalid email"), store.cell("email").errorText)
    assertEquals("fr", store.cell("country").choiceValue)

    val patch1 = JSONObject("""{"email":"a@b.co","email.${'$'}error":null,"country":"jp"}""")
    store.applyPatch(patch1)
    assertEquals("a@b.co", store.cell("email").stringValue)
    assertTrue(store.cell("email").hasErrorText)
    assertNull(store.cell("email").errorText)
    assertEquals("jp", store.cell("country").choiceValue)

    val patched1 = screen.applyValuesPatch(patch1)
    val merged1 = applyValuesPatchJson(rawScreen, patch1)
    assertEquals(screen, DengUiScreen.fromJson(rawScreen))
    assertEquals(patched1, DengUiScreen.fromJson(merged1))
    assertNull((patched1.sections[0].items[0] as DengUiItem.TextField).error)
    assertEquals("jp", (patched1.sections[0].items[3] as DengUiItem.SearchPicker).selected)

    val patch2 = JSONObject("""{"email.${'$'}error":"Taken","country":null}""")
    store.applyPatch(patch2)
    assertEquals(DengUiText.Literal("Taken"), store.cell("email").errorText)
    assertTrue(store.cell("country").hasChoiceValue)
    assertNull(store.cell("country").choiceValue)

    val patched2 = patched1.applyValuesPatch(patch2)
    assertEquals(patched2, DengUiScreen.fromJson(applyValuesPatchJson(merged1, patch2)))
    assertEquals(DengUiText.Literal("Taken"), (patched2.sections[0].items[0] as DengUiItem.TextField).error)
    assertNull((patched2.sections[0].items[3] as DengUiItem.SearchPicker).selected)

    assertTrue(runCatching {
      DengUiItem.fromJson(JSONObject("""{"kind":"search_picker","id":"p","title":{"kind":"literal","text":"P"},"selected":null,"options":[]}"""))
    }.isFailure)
    assertTrue(runCatching {
      DengUiItem.fromJson(JSONObject("""{"kind":"search_picker","id":"p","title":{"kind":"literal","text":"P"},"selected":"missing","options":[{"value":"a","label":{"kind":"literal","text":"A"}}]}"""))
    }.isFailure)
  }

  @Test
  fun reorderPreviewUsesMeasuredHeightsAcrossMultipleRows() {
    val ids = listOf("a", "b", "c")
    val heights = mapOf("a" to 40, "b" to 120, "c" to 60)
    assertEquals(ids to 59f, reorderPreview(ids, "a", 59f, heights))
    assertEquals(listOf("b", "a", "c") to -59f, reorderPreview(ids, "a", 61f, heights))
    assertEquals(listOf("b", "c", "a") to -20f, reorderPreview(ids, "a", 160f, heights))
    assertEquals(listOf("c", "a", "b") to 0f, reorderPreview(ids, "c", -160f, heights))
    assertEquals(ids to 0f, reorderPreview(ids, "a", 0f, heights))
  }

  @Test
  fun stickyHeadersReorderableSectionsAndDataTable() {
    val screen = DengUiScreen.fromJson(JSONObject("""
      {
        "id": "ops",
        "title": {"kind": "literal", "text": "Ops"},
        "title_mode": "large",
        "sections": [
          {
            "id": "tasks",
            "header": {"kind": "literal", "text": "Queue"},
            "footer": null,
            "sticky_header": true,
            "reorderable": true,
            "items": [
              {"kind":"row","id":"t1","title":{"kind":"literal","text":"First"},"subtitle":null,"value":null,"icon":null,"tone":"default","accessory":{"kind":"none"},"disabled":false,"action":null,"actions":[]},
              {"kind":"row","id":"t2","title":{"kind":"literal","text":"Second"},"subtitle":null,"value":null,"icon":null,"tone":"default","accessory":{"kind":"none"},"disabled":false,"action":null,"actions":[]}
            ]
          },
          {
            "id": "tbl",
            "header": {"kind": "literal", "text": "Services"},
            "footer": null,
            "sticky_header": true,
            "items": [
              {
                "kind": "table",
                "id": "metrics",
                "title": {"kind": "literal", "text": "Latency"},
                "columns": [
                  {"id": "name", "title": {"kind": "literal", "text": "Service"}, "sortable": true, "width": 160},
                  {"id": "ms", "title": {"kind": "literal", "text": "p95"}, "align": "end", "sortable": true}
                ],
                "rows": [
                  {"id": "svc-api", "cells": [{"kind": "literal", "text": "API"}, {"kind": "literal", "text": "18"}], "action": {"event_json": {"event": "OpenApi"}, "open_sheet": null, "dismiss_sheet": false, "confirm": null}},
                  {"id": "svc-worker", "cells": [{"kind": "literal", "text": "Worker"}, {"kind": "literal", "text": "42"}]}
                ],
                "sort": {"column": "ms", "direction": "asc"},
                "striped": true
              }
            ]
          }
        ],
        "sheets": []
      }
    """.trimIndent()))

    val reorderSec = screen.sections[0]
    assertTrue(reorderSec.stickyHeader)
    assertTrue(reorderSec.reorderable)
    assertNotNull(reorderSec.reorderAction(listOf("t2", "t1")))
    assertNull(reorderSec.reorderAction(listOf("t1", "t1")))
    assertNull(reorderSec.reorderAction(listOf("t1")))

    val patched = screen.applyValuesPatch(JSONObject("""{"${'$'}title":"Ops *"}"""))
    assertTrue(patched.sections[0].stickyHeader)
    assertTrue(patched.sections[0].reorderable)

    val table = screen.sections[1].items[0] as DengUiItem.Table
    assertEquals(true, table.striped)
    assertNotNull(table.sortAction("name", DengUiSortDirection.Desc))
    assertNull(table.sortAction("missing", DengUiSortDirection.Asc))
    assertTrue(runCatching {
      DengUiItem.fromJson(JSONObject("""{"kind":"table","id":"t","title":{"kind":"literal","text":"T"},"columns":[{"id":"c","title":{"kind":"literal","text":"C"},"width":80.5}],"rows":[]}"""))
    }.isFailure)

    assertTrue(runCatching {
      DengUiItem.fromJson(JSONObject("""{"kind":"table","id":"t","title":{"kind":"literal","text":"T"},"columns":[{"id":"c","title":{"kind":"literal","text":"C"},"width":10}],"rows":[]}"""))
    }.isFailure)
    assertTrue(runCatching {
      DengUiItem.fromJson(JSONObject("""{"kind":"table","id":"t","title":{"kind":"literal","text":"T"},"columns":[{"id":"c1","title":{"kind":"literal","text":"C1"}},{"id":"c2","title":{"kind":"literal","text":"C2"}}],"rows":[{"id":"r","cells":[{"kind":"literal","text":"Only"}]}]}"""))
    }.isFailure)
    assertTrue(runCatching {
      DengUiItem.fromJson(JSONObject("""{"kind":"table","id":"t","title":{"kind":"literal","text":"T"},"columns":[{"id":"c1","title":{"kind":"literal","text":"C1"}}],"rows":[],"sort":{"column":"c1","direction":"asc"}}"""))
    }.isFailure)
  }

  @Test
  fun phaseC1ModifiersParseAndRejectInteractiveInPassive() {
    val activeJson = JSONObject("""
      {
        "kind": "column",
        "slot": -1,
        "gap": 8,
        "run_gap": 0,
        "align": "stretch",
        "axis": "",
        "below": 0,
        "weight": 0,
        "children": [],
        "modifiers": [
          {
            "kind": "context_menu",
            "actions": [
              {
                "id": "ctx_pin",
                "label": {"kind": "literal", "text": "Pin"},
                "role": "secondary",
                "disabled": false,
                "action": {"event_json": {"event": "Pin"}, "open_sheet": null, "dismiss_sheet": false, "confirm": null}
              }
            ]
          },
          {
            "kind": "swipe_actions",
            "leading_actions": [
              {
                "id": "sw_star",
                "label": {"kind": "literal", "text": "Star"},
                "role": "primary",
                "disabled": false,
                "action": {"event_json": {"event": "Star"}, "open_sheet": null, "dismiss_sheet": false, "confirm": null}
              }
            ],
            "trailing_actions": [
              {
                "id": "sw_del",
                "label": {"kind": "literal", "text": "Delete"},
                "role": "destructive",
                "disabled": false,
                "action": {"event_json": {"event": "Delete"}, "open_sheet": null, "dismiss_sheet": false, "confirm": null}
              }
            ]
          },
          {"kind": "animate", "ms": 220, "curve": "ease_out"},
          {"kind": "transition", "fade": true, "x": 0, "y": 12, "factor": 0.96, "ms": 0, "curve": "spring", "stiffness": 300.0, "damping": 24.0},
          {"kind": "matched_id", "id": "hero_card", "group": "feed"}
        ]
      }
    """.trimIndent())
    val node = DengNode.fromJson(activeJson, emptyList())
    assertEquals(5, node.modifiers.size)
    assertEquals("ctx_pin", node.modifiers[0].actions.first().id)
    assertEquals("sw_star", node.modifiers[1].leadingActions.first().id)
    assertEquals("sw_del", node.modifiers[1].trailingActions.first().id)
    assertEquals("hero_card", node.modifiers[4].id)
    assertTrue(runCatching { DengNode.fromPassiveJson(activeJson) }.isFailure)

    val passiveJson = JSONObject("""
      {
        "kind": "column",
        "slot": -1,
        "gap": 4,
        "run_gap": 0,
        "align": "stretch",
        "axis": "",
        "below": 0,
        "weight": 0,
        "children": [],
        "modifiers": [
          {"kind": "animate", "ms": 0, "curve": "spring", "stiffness": 280.0, "damping": 22.0},
          {"kind": "transition", "fade": true, "x": 0, "y": 8, "factor": 1.0, "ms": 180, "curve": "ease_in_out"},
          {"kind": "matched_id", "id": "avatar", "group": "profile"}
        ]
      }
    """.trimIndent())
    val passiveNode = DengNode.fromPassiveJson(passiveJson)
    assertEquals(3, passiveNode.modifiers.size)
  }

  @Test
  fun phaseC2OverlaysPlacementAndDragDrop() {
    val raw = JSONObject("""
      {
        "id": "board",
        "title": {"kind": "literal", "text": "Board"},
        "title_mode": "large",
        "sections": [],
        "sheets": [
          {
            "id": "editor",
            "title": {"kind": "literal", "text": "Editor"},
            "sections": []
          }
        ],
        "presentation": {
          "id": "editor",
          "on_dismiss": {"event": "CloseEditor"},
          "placement": "fullscreen"
        },
        "nav_stack": {
          "entries": [
            {
              "id": "root",
              "title": {"kind": "literal", "text": "Projects"},
              "sections": []
            },
            {
              "id": "detail",
              "title": {"kind": "literal", "text": "Sprint 4"},
              "sections": []
            }
          ],
          "on_pop": {
            "event_json": {"event": "Pop"},
            "open_sheet": null,
            "dismiss_sheet": false,
            "confirm": null
          }
        },
        "popover": {
          "id": "filter_pop",
          "anchor_id": "filter_btn",
          "edge": "bottom",
          "sections": [],
          "on_dismiss": {
            "event_json": {"event": "DismissFilter"},
            "open_sheet": null,
            "dismiss_sheet": false,
            "confirm": null
          }
        }
      }
    """.trimIndent())
    val screen = DengUiScreen.fromJson(raw)
    assertEquals("fullscreen", screen.presentation?.placement)
    assertEquals(listOf("root", "detail"), screen.navStack?.entries?.map { it.id })
    assertEquals("Pop", screen.navStack?.onPop?.eventJson?.getString("event"))
    assertEquals("filter_pop", screen.popover?.id)
    assertEquals("filter_btn", screen.popover?.anchorId)
    assertEquals("bottom", screen.popover?.edge)

    val patched = screen.applyValuesPatch(JSONObject("""{"${'$'}title":"Board *"}"""))
    assertEquals(DengUiText.Literal("Board *"), patched.title)
    assertEquals(screen.navStack, patched.navStack)
    assertEquals(screen.popover, patched.popover)
    assertEquals("fullscreen", patched.presentation?.placement)

    val dndJson = JSONObject("""
      {
        "kind": "row",
        "slot": -1,
        "gap": 8,
        "run_gap": 0,
        "align": "stretch",
        "axis": "",
        "below": 0,
        "weight": 0,
        "children": [
          {
            "kind": "column",
            "slot": -1,
            "gap": 4,
            "run_gap": 0,
            "align": "stretch",
            "axis": "",
            "below": 0,
            "weight": 0,
            "children": [],
            "modifiers": [
              {"kind": "draggable", "id": "card_1", "drag_type": "task", "payload": "t-101"}
            ]
          },
          {
            "kind": "column",
            "slot": -1,
            "gap": 4,
            "run_gap": 0,
            "align": "stretch",
            "axis": "",
            "below": 0,
            "weight": 0,
            "children": [],
            "modifiers": [
              {"kind": "drop_target", "id": "col_done", "accepts": ["task"]}
            ]
          }
        ]
      }
    """.trimIndent())
    val dndNode = DengNode.fromJson(dndJson, emptyList())
    assertEquals("task", dndNode.children[0].modifiers.first().dragType)
    assertEquals("t-101", dndNode.children[0].modifiers.first().payload)
    assertEquals(listOf("task"), dndNode.children[1].modifiers.first().accepts)
    assertTrue(runCatching { DengNode.fromPassiveJson(dndJson) }.isFailure)
  }

  @Test fun phaseDHostBindAndEffectModifiers() {
    val json = JSONObject("""
      {
        "kind": "column",
        "slot": -1,
        "gap": 8,
        "run_gap": 0,
        "align": "stretch",
        "axis": "",
        "below": 0,
        "weight": 0,
        "children": [],
        "modifiers": [
          {
            "kind": "host_bind",
            "bindings": [
              {
                "source": {"kind": "scroll", "id": "feed", "channel": "offset_y"},
                "expr": {"kind": "clamp", "scale": -0.5, "offset": 100.0, "min": 0.0, "max": 100.0},
                "target": "offset_y"
              },
              {
                "source": {"kind": "interaction", "id": "hero", "channel": "hovered"},
                "expr": {"kind": "interpolate", "stops": [[0.0, 1.0], [1.0, 1.08]]},
                "target": "scale"
              }
            ]
          },
          {
            "kind": "effect",
            "id": "glass_blur",
            "uniforms": [
              {"name": "u_blur", "kind": "float", "value": 8.0},
              {"name": "u_center", "kind": "vec2", "x": 0.5, "y": 0.5},
              {"name": "u_tint", "kind": "color", "paint": {"light": 16777215, "dark": 0, "opacity": 40}}
            ],
            "bindings": [
              {
                "source": {"kind": "scroll", "id": "feed", "channel": "progress"},
                "expr": {"kind": "spring", "scale": 12.0, "offset": 2.0, "stiffness": 220.0, "damping": 24.0},
                "target": "uniform:u_blur"
              }
            ]
          }
        ]
      }
    """.trimIndent())
    val node = DengNode.fromJson(json, emptyList())
    val passive = DengNode.fromPassiveJson(json)
    assertEquals(2, node.modifiers.size)
    assertEquals(2, passive.modifiers.size)
    assertEquals(75.0, node.modifiers[0].bindings[0].expr.eval(50.0), 0.001)
    assertEquals(0.0, node.modifiers[0].bindings[0].expr.eval(400.0), 0.001)
    assertEquals(1.04, node.modifiers[0].bindings[1].expr.eval(0.5), 0.001)
    assertEquals(8.0, node.modifiers[1].bindings[0].expr.eval(0.5), 0.001)

    val badJson = JSONObject("""
      {
        "kind": "column",
        "slot": -1,
        "gap": 0,
        "run_gap": 0,
        "align": "stretch",
        "axis": "",
        "below": 0,
        "weight": 0,
        "children": [],
        "modifiers": [
          {
            "kind": "effect",
            "id": "dup_test",
            "uniforms": [
              {"name": "u_a", "kind": "float", "value": 1.0},
              {"name": "u_a", "kind": "float", "value": 2.0}
            ]
          }
        ]
      }
    """.trimIndent())
    assertTrue(runCatching { DengNode.fromJson(badJson, emptyList()) }.isFailure)
  }

  @Test fun popoverAutoFlipAndViewportClamp() {
    val window = androidx.compose.ui.unit.IntSize(400, 800)
    val popSize = androidx.compose.ui.unit.IntSize(240, 200)

    val bottomAnchor = androidx.compose.ui.unit.IntRect(40, 720, 160, 764)
    val flippedUp = DengPopoverLayout.resolve("bottom", bottomAnchor, window, popSize, gap = 8, pad = 12)
    assertEquals("top", flippedUp.edge)
    assertEquals(720 - 200 - 8, flippedUp.y)

    val topAnchor = androidx.compose.ui.unit.IntRect(40, 20, 160, 64)
    val flippedDown = DengPopoverLayout.resolve("top", topAnchor, window, popSize, gap = 8, pad = 12)
    assertEquals("bottom", flippedDown.edge)
    assertEquals(64 + 8, flippedDown.y)

    val rightAnchor = androidx.compose.ui.unit.IntRect(320, 300, 380, 344)
    val flippedLeft = DengPopoverLayout.resolve("trailing", rightAnchor, window, popSize, gap = 8, pad = 12)
    assertEquals("leading", flippedLeft.edge)
    assertTrue(flippedLeft.x >= 12 && flippedLeft.x + popSize.width <= window.width - 12)
  }

  @Test fun hostVarResolutionAndBuiltInAgslPresets() {
    val hostVars = mapOf("scroll:main:progress" to 0.6)
    val scrollSrc = DengHostVarSource("scroll", "demo", "progress")
    val geomSrc = DengHostVarSource("geometry", "hero", "height")
    val clockSrc = DengHostVarSource("clock", "anim", "elapsed_sec")
    val focusSrc = DengHostVarSource("interaction", "field", "focused")

    assertEquals(0.6, resolveDengHostVar(scrollSrc, false, false, false, 300f, 180f, 10f, 20f, 1.5, hostVars), 0.001)
    assertEquals(180.0, resolveDengHostVar(geomSrc, false, false, false, 300f, 180f, 10f, 20f, 1.5, hostVars), 0.001)
    assertEquals(1.5, resolveDengHostVar(clockSrc, false, false, false, 300f, 180f, 10f, 20f, 1.5, hostVars), 0.001)
    assertEquals(1.0, resolveDengHostVar(focusSrc, false, false, true, 300f, 180f, 10f, 20f, 1.5, hostVars), 0.001)

    assertTrue(DengAgslShaders.supports("liquid_aurora"))
    assertTrue(DengAgslShaders.supports("prism_grid"))
    assertFalse(DengAgslShaders.supports("unknown_fx"))
  }

  @Test fun scrollSnapSafeAreaHoverStyleAndAccessibilityDecodeAndValidate() {
    val validJson = JSONObject("""
      {
        "kind": "scroll",
        "slot": -1,
        "gap": 0,
        "run_gap": 0,
        "align": "stretch",
        "axis": "horizontal",
        "snap": "aligned",
        "below": 0,
        "weight": 0,
        "children": [
          {
            "kind": "row",
            "slot": -1,
            "gap": 8,
            "run_gap": 0,
            "align": "center",
            "axis": "",
            "below": 0,
            "weight": 0,
            "children": [],
            "modifiers": [
              {"kind": "safe_area_inset", "safe_top": true, "safe_bottom": true},
              {"kind": "hover_style", "paint": {"light": 15790320, "dark": 2105376, "opacity": 100}, "factor": 1.05, "alpha": 0.92},
              {"kind": "accessibility", "label": {"kind": "literal", "text": "Featured cards"}, "hint": {"kind": "literal", "text": "Swipe horizontally"}, "role": "header"}
            ]
          }
        ]
      }
    """.trimIndent())
    val node = DengNode.fromJson(validJson, emptyList())
    assertEquals("aligned", node.snap)
    assertEquals(3, node.children.first().modifiers.size)
    val passiveNode = DengNode.fromPassiveJson(validJson)
    assertEquals("aligned", passiveNode.snap)

    val badSnapOnRow = JSONObject("""
      {
        "kind": "row",
        "slot": -1,
        "gap": 0,
        "run_gap": 0,
        "align": "stretch",
        "axis": "",
        "snap": "page",
        "below": 0,
        "weight": 0,
        "children": []
      }
    """.trimIndent())
    assertTrue(runCatching { DengNode.fromJson(badSnapOnRow, emptyList()) }.isFailure)

    val badSafeArea = JSONObject("""
      {
        "kind": "column",
        "slot": -1,
        "gap": 0,
        "run_gap": 0,
        "align": "stretch",
        "axis": "",
        "below": 0,
        "weight": 0,
        "children": [],
        "modifiers": [{"kind": "safe_area_inset", "safe_top": false}]
      }
    """.trimIndent())
    assertTrue(runCatching { DengNode.fromJson(badSafeArea, emptyList()) }.isFailure)

    val badRole = JSONObject("""
      {
        "kind": "column",
        "slot": -1,
        "gap": 0,
        "run_gap": 0,
        "align": "stretch",
        "axis": "",
        "below": 0,
        "weight": 0,
        "children": [],
        "modifiers": [{"kind": "accessibility", "role": "unknown_role"}]
      }
    """.trimIndent())
    assertTrue(runCatching { DengNode.fromJson(badRole, emptyList()) }.isFailure)

    val interactiveCellJson = JSONObject("""
      {
        "kind": "text",
        "slot": -1,
        "gap": 0,
        "run_gap": 0,
        "align": "start",
        "axis": "",
        "below": 0,
        "weight": 0,
        "caption": {"kind": "literal", "text": "Retry"},
        "typography": {"size": 12, "weight": 600, "line_height": 1.2, "tracking": 0, "heading": 0},
        "children": [],
        "modifiers": [
          {"kind": "on_tap", "id": "cell_retry", "action": {"event_json": {"type": "retry"}, "dismiss_sheet": false}}
        ]
      }
    """.trimIndent())
    assertTrue(runCatching { DengNode.fromPassiveJson(interactiveCellJson) }.isFailure)
    val parsedInteractive = DengNode.fromPassiveJson(interactiveCellJson, allowInteractiveSlot = true)
    assertEquals("on_tap", parsedInteractive.modifiers.first().kind)
  }
}

