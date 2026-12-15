package ai.dengui.android

import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.gestures.calculateCentroid
import androidx.compose.foundation.gestures.calculateCentroidSize
import androidx.compose.foundation.gestures.calculatePan
import androidx.compose.foundation.gestures.calculateZoom
import androidx.compose.material3.TextButton
import androidx.compose.ui.graphics.drawscope.clipRect
import androidx.compose.ui.semantics.semantics
import kotlin.math.roundToInt
import androidx.compose.foundation.background
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawWithCache
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.TextMeasurer
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.drawText
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlin.math.abs
import org.json.JSONObject

/** Shape positions and chart scales are computed once in MoonBit. */
@Immutable
data class DengUiGraphic(
  val id: String, val title: DengUiText, val summary: DengUiText, val height: Int,
  val shapes: List<Shape>, val values: List<Int>?, val chart: Chart? = null,
  val actions: List<DengUiAction> = emptyList(),
  val viewport: Viewport? = null,
) {
  enum class Kind { Stroke, Fill, Dot }

  @Immutable
  data class Shape(
    val kind: Kind, val points: List<IntOffset>, val size: Int,
    val light: Int, val dark: Int, val opacity: Int,
    val square: Boolean = false,
  )

  data class Series(val name: String, val kind: String, val light: Int, val dark: Int,
                    val opacity: Int, val rightAxis: Boolean, val values: List<Double?>)
  data class Label(val x: Int, val y: Int, val text: String, val endAlign: Boolean)
  data class Tip(val x: Int, val text: String)
  data class Chart(val x: List<Double>, val series: List<Series>, val legend: String,
                   val labels: List<Label>, val tips: List<Tip>, val dashed: Set<Int>)

  data class Viewport(
    val left: Int, val right: Int, val top: Int, val bottom: Int,
    val limit: Float, val pan: Boolean, val vertical: Boolean,
    val shapes: List<Int>, val labels: List<Int>,
  )

  companion object {
    private fun readViewport(obj: JSONObject, shapes: Int, labels: Int): Viewport {
      fun modes(key: String, size: Int): List<Int> {
        val array = obj.getJSONArray(key)
        require(array.length() == size)
        return List(size) { int(array.get(it)).also { mode -> require(mode in 0..3) } }
      }
      val limit = number(obj.get("limit"))
      require(limit > 1 && limit <= 64)
      return Viewport(coordinate(obj.get("left")), coordinate(obj.get("right")),
        coordinate(obj.get("top")), coordinate(obj.get("bottom")), limit.toFloat(),
        obj.get("pan") as Boolean, obj.get("vertical") as Boolean,
        modes("shapes", shapes), modes("labels", labels)).also {
          require(it.left < it.right && it.top < it.bottom)
        }
    }

    private fun number(value: Any): Double {
      require(value is Number && value.toDouble().isFinite())
      return value.toDouble()
    }

    private fun JSONObject.text(key: String, limit: Int = 128): String {
      val value = get(key)
      require(value is String && value.length <= limit)
      return value
    }

    private fun coordinate(value: Any) = int(value).also { require(it in 0..1000) }

    private fun readChart(obj: JSONObject, shapes: List<Shape>): Chart {
      val xs = obj.getJSONArray("x")
      val fields = obj.getJSONArray("series")
      val labels = obj.getJSONArray("labels")
      val tips = obj.getJSONArray("tips")
      val dashed = obj.getJSONArray("dashed")
      val legend = obj.text("legend")
      require(legend in listOf("hidden", "top", "bottom"))
      require(xs.length() in 1..256 && fields.length() in 1..8 && labels.length() <= 512)
      require(dashed.length() <= shapes.size && (tips.length() == 0 || tips.length() == xs.length()))
      val x = List(xs.length()) { number(xs.get(it)) }
      for (i in 1 until x.size) require(x[i - 1] < x[i])
      val series = List(fields.length()) { index ->
        val field = fields.getJSONObject(index)
        val kind = field.text("kind")
        require(kind in listOf("line", "area", "bars", "scatter"))
        val paint = field.getJSONObject("color")
        val light = int(paint.get("light"))
        val dark = int(paint.get("dark"))
        val opacity = int(paint.get("opacity"))
        require(light in 0..0xffffff && dark in 0..0xffffff && opacity in 0..100)
        val values = field.getJSONArray("values")
        require(values.length() == x.size)
        Series(field.text("name"), kind, light, dark, opacity, field.get("right_axis") as Boolean,
          List(x.size) { if (values.isNull(it)) null else number(values.get(it)) })
      }
      return Chart(x, series, legend, List(labels.length()) {
        val label = labels.getJSONObject(it)
        Label(coordinate(label.get("x")), coordinate(label.get("y")), label.text("text"),
          label.get("end_align") as Boolean)
      }, List(tips.length()) {
        val tip = tips.getJSONObject(it)
        Tip(coordinate(tip.get("x")), tip.text("text", 2048))
      }, List(dashed.length()) {
        val index = int(dashed.get(it))
        require(index in shapes.indices && shapes[index].kind == Kind.Stroke)
        index
      }.toSet())
    }

    private fun int(value: Any): Int {
      require(value is Number && value.toDouble() == value.toInt().toDouble())
      return value.toInt()
    }

    fun fromJson(obj: JSONObject): DengUiGraphic {
      val id = obj.get("id")
      val height = int(obj.get("height"))
      val layers = obj.getJSONArray("shapes")
      require(id is String && id.isNotBlank() && height in 48..480 && layers.length() in 1..512)
      var remaining = 4096
      val shapes = List(layers.length()) { index ->
        val raw = layers.getJSONObject(index)
        val paint = raw.getJSONObject("paint")
        val light = int(paint.get("light"))
        val dark = int(paint.get("dark"))
        val opacity = int(paint.get("opacity"))
        require(light in 0..0xffffff && dark in 0..0xffffff && opacity in 0..100)
        val points = raw.getJSONArray("points")
        val n = points.length()
        remaining -= n
        require(remaining >= 0)
        val size = int(raw.get("size"))
        val kind = when (raw.get("kind")) {
          "stroke" -> Kind.Stroke.also { require(n >= 2 && size in 1..32) }
          "fill" -> Kind.Fill.also { require(n >= 3 && size == 0) }
          "dot" -> Kind.Dot.also { require(n == 1 && size in 1..32 && size * 2 < height) }
          else -> throw IllegalArgumentException("Unknown graphic shape")
        }
        val coords = List(n) { i ->
          val pair = points.getJSONArray(i)
          val x = int(pair.get(0))
          val y = int(pair.get(1))
          require(pair.length() == 2 && x in 0..1000 && y in 0..1000)
          IntOffset(x, y)
        }
        val square = if (raw.isNull("square")) false else {
          require(kind == Kind.Dot && raw.get("square") is Boolean)
          raw.getBoolean("square")
        }
        Shape(kind, coords, size, light, dark, opacity, square)
      }
      val values = if (obj.isNull("values")) null else {
        val array = obj.getJSONArray("values")
        require(array.length() in 1..256)
        List(array.length()) { int(array.get(it)) }
      }
      val chart = if (obj.has("chart")) readChart(obj.getJSONObject("chart"), shapes) else null
      val actions = if (!obj.has("actions")) emptyList() else {
        val entries = obj.getJSONArray("actions")
        require(entries.length() > 0 && entries.length() == chart?.tips?.size)
        List(entries.length()) { DengUiAction.fromJson(entries.getJSONObject(it)) }
      }
      return DengUiGraphic(id, DengUiText.fromJson(obj.getJSONObject("title")),
        DengUiText.fromJson(obj.getJSONObject("summary")), height, shapes, values,
        chart, actions, if (!obj.has("viewport")) null else
          readViewport(obj.getJSONObject("viewport"), shapes.size, requireNotNull(chart).labels.size))
    }
  }
}

private fun DengUiGraphic.margin() = shapes.maxOf {
  it.size * if (it.kind == DengUiGraphic.Kind.Dot) 1f else 0.5f
}

internal data class ChartCamera(val scale: Float = 1f, val dx: Float = 0f, val dy: Float = 0f) {
  fun x(value: Int) = value * scale + dx
  fun y(value: Int) = value * scale + dy

  fun change(view: DengUiGraphic.Viewport, factor: Float, anchor: Offset, shift: Offset): ChartCamera {
    val next = (scale * factor).coerceIn(1f, view.limit)
    fun move(old: Float, center: Float, delta: Float, low: Int, high: Int) =
      (center + (old - center) * (next / scale) + (if (view.pan) delta else 0f))
        .coerceIn(high * (1f - next), low * (1f - next))
    return ChartCamera(next, move(dx, anchor.x, shift.x, view.left, view.right),
      move(dy, anchor.y, shift.y, view.top, view.bottom))
  }
}

// Cache paths in device space. Animating the enclosing graphics layer
// does not rebuild paths or send display ticks over the bridge.
private fun Modifier.plot(
  item: DengUiGraphic, dark: Boolean, measurer: TextMeasurer, muted: Color, selected: DengUiGraphic.Tip?,
  camera: ChartCamera,
) = drawWithCache {
  val margin = item.margin() * density
  val width = size.width - 2 * margin
  val height = size.height - 2 * margin
  val view = item.viewport
  fun position(point: IntOffset, mode: Int = 0): Offset {
    val x = if (mode and 1 != 0) camera.x(point.x) else point.x.toFloat()
    val y = if (mode and 2 != 0 && view?.vertical == true) camera.y(point.y) else point.y.toFloat()
    return Offset(margin + x * width / 1000f, margin + y * height / 1000f)
  }
  val low = position(IntOffset(view?.left ?: 0, view?.top ?: 0))
  val high = position(IntOffset(view?.right ?: 1000, view?.bottom ?: 1000))
  fun visible(p: Offset, mode: Int) =
    (mode and 1 == 0 || p.x in low.x..high.x) && (mode and 2 == 0 || p.y in low.y..high.y)
  fun DrawScope.paint(mode: Int, draw: DrawScope.() -> Unit) {
    if (mode == 3) clipRect(low.x, low.y, high.x, high.y, block = draw) else draw()
  }
  val layers = mutableListOf<DrawScope.() -> Unit>()
  if (width > 0 && height > 0) for ((index, shape) in item.shapes.withIndex()) {
    val rgb = if (dark) shape.dark else shape.light
    val color = Color(rgb or 0xff000000.toInt()).copy(alpha = shape.opacity / 100f)
    val measure = shape.size * density
    val mode = view?.shapes?.get(index) ?: 0
    val start = position(shape.points.first(), mode)
    if ((mode != 3 || shape.kind == DengUiGraphic.Kind.Dot) && !visible(start, mode)) continue
    if (shape.kind == DengUiGraphic.Kind.Dot) {
      if (shape.square) {
        layers.add { drawRect(color, start - Offset(measure, measure), Size(2 * measure, 2 * measure)) }
      } else layers.add { drawCircle(color, measure, start) }
      continue
    }
    val path = Path()
    path.moveTo(start.x, start.y)
    for (i in 1 until shape.points.size) {
      val point = position(shape.points[i], mode)
      path.lineTo(point.x, point.y)
    }
    if (shape.kind == DengUiGraphic.Kind.Fill) {
      path.close()
      layers.add { paint(mode) { drawPath(path, color) } }
    } else {
      val dash = if (item.chart?.dashed?.contains(index) == true)
        PathEffect.dashPathEffect(floatArrayOf(6 * density, 6 * density)) else null
      val stroke = Stroke(width = measure, cap = StrokeCap.Round, join = StrokeJoin.Round, pathEffect = dash)
      layers.add { paint(mode) { drawPath(path, color, style = stroke) } }
    }
  }
  for ((index, label) in item.chart?.labels.orEmpty().withIndex()) {
    val mode = view?.labels?.get(index) ?: 0
    val point = position(IntOffset(label.x, label.y), mode)
    if (!visible(point, mode)) continue
    val text = measurer.measure(label.text, style = TextStyle(color = muted, fontSize = 11.sp))
    val origin = Offset(point.x - text.size.width * (if (label.endAlign) 1f else 0.5f),
      point.y - text.size.height / 2f)
    layers.add { drawText(text, topLeft = origin) }
  }
  onDrawBehind {
    for (draw in layers) draw()
    if (selected != null) {
      val cursorTop = view?.top ?: 0
      val hasBottomTicks = item.chart?.labels?.any { it.y > 850 } == true
      val cursorBottom = view?.bottom ?: if (hasBottomTicks) 820 else 1000
      drawLine(muted, position(IntOffset(selected.x, cursorTop), 1),
        position(IntOffset(selected.x, cursorBottom), 1), strokeWidth = density)
    }
  }
}

@Composable
private fun Legend(chart: DengUiGraphic.Chart, title: String, dark: Boolean) {
  FlowRow(horizontalArrangement = Arrangement.spacedBy(14.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
    for (field in chart.series) {
      val rgb = if (dark) field.dark else field.light
      val color = Color(rgb or 0xff000000.toInt()).copy(alpha = field.opacity / 100f)
      Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(5.dp)) {
        Box(Modifier.size(9.dp).clip(CircleShape).background(color))
        Text(field.name.ifEmpty { title }, style = MaterialTheme.typography.labelMedium, color = MaterialTheme.colorScheme.onSurface)
      }
    }
  }
}

@Composable
internal fun DengGraphicView(
  item: DengUiGraphic, resolveText: (String, Map<String, String>) -> String, transform: Modifier,
  onTrigger: (DengUiAction) -> Unit,
  caption: (@Composable (String, String) -> Unit)? = null,
) {
  val trigger by rememberUpdatedState(onTrigger)
  val title = item.title.resolve(resolveText)
  val summary = item.summary.resolve(resolveText)
  val chart = item.chart
  val dark = isSystemInDarkTheme()
  val measurer = rememberTextMeasurer()
  val view = item.viewport
  var camera by remember(item.id, view?.left, view?.right, view?.top, view?.bottom, view?.limit, view?.pan, view?.vertical) {
    mutableStateOf(ChartCamera())
  }
  var selected by remember(item.id, chart) { mutableStateOf<DengUiGraphic.Tip?>(null) }
  fun change(factor: Float, anchor: Offset, shift: Offset = Offset.Zero) {
    if (view == null) return
    selected = null
    camera = camera.change(view, factor, anchor, shift)
  }
  val gestures = if (view == null) Modifier else Modifier.pointerInput(item) {
    val margin = item.margin() * density
    // Leave vertical drags to a scrolling parent until a pinch or a
    // permitted pan crosses touch slop. A drag must never trigger a tap.
    awaitEachGesture {
      awaitFirstDown(requireUnconsumed = false)
      var moved = Offset.Zero
      var factor = 1f
      var active = false
      do {
        val event = awaitPointerEvent()
        if (event.changes.any { it.isConsumed && it.pressed }) break
        val zoom = event.calculateZoom()
        val shift = event.calculatePan()
        if (!active) {
          moved += shift
          factor *= zoom
          val pan = if (view.vertical) moved.getDistance() else abs(moved.x)
          val slop = viewConfiguration.touchSlop
          active = abs(factor - 1f) * event.calculateCentroidSize(false) > slop ||
            (view.pan && camera.scale > 1f && pan > slop)
        }
        if (active) {
          val center = event.calculateCentroid(false)
          if (center != Offset.Unspecified) {
            val sx = 1000f / (size.width - 2 * margin).coerceAtLeast(1f)
            val sy = 1000f / (size.height - 2 * margin).coerceAtLeast(1f)
            change(zoom, Offset((center.x - margin) * sx, (center.y - margin) * sy),
              Offset(shift.x * sx, shift.y * sy))
          }
          event.changes.forEach { it.consume() }
        }
      } while (event.changes.any { it.pressed })
    }
  }
  val interaction = if (chart == null || chart.tips.isEmpty()) Modifier else Modifier.pointerInput(item) {
    val margin = item.margin() * density
    detectTapGestures { point ->
      val x = (point.x - margin) * 1000f / (size.width - 2 * margin).coerceAtLeast(1f)
      val index = chart.tips.indices.filter {
        view == null || camera.x(chart.tips[it].x) in view.left.toFloat()..view.right.toFloat()
      }.minByOrNull { abs(camera.x(chart.tips[it].x) - x) } ?: return@detectTapGestures
      selected = chart.tips[index]
      item.actions.getOrNull(index)?.let(trigger)
    }
  }
  val accessibility = if (view != null) Modifier.semantics {
    contentDescription = title
    stateDescription = selected?.text ?: summary
  } else Modifier.clearAndSetSemantics {
    role = Role.Image
    contentDescription = title
    stateDescription = selected?.text ?: summary
  }
  Column(
    modifier = Modifier.fillMaxWidth().testTag(item.id).then(accessibility).padding(if (caption == null) 16.dp else 0.dp),
    verticalArrangement = Arrangement.spacedBy(4.dp),
  ) {
    if (caption == null) {
      Text(title, style = MaterialTheme.typography.titleMedium)
      Text(summary, style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
    }
    if (chart?.legend == "top") Legend(chart, title, dark)
    Box(Modifier.fillMaxWidth().padding(top = if (caption == null) 8.dp else 0.dp).height(item.height.dp)
      .then(transform).then(interaction).then(gestures)
      .plot(item, dark, measurer, MaterialTheme.colorScheme.onSurfaceVariant, selected, camera))
    selected?.let { Text(it.text, style = MaterialTheme.typography.bodySmall) }
    if (view != null) {
      val center = Offset((view.left + view.right) / 2f, (view.top + view.bottom) / 2f)
      FlowRow {
        TextButton(enabled = camera.scale > 1, onClick = { change(1f / 1.5f, center) }) { Text("−") }
        TextButton(enabled = camera.scale > 1, onClick = { camera = ChartCamera(); selected = null }) {
          Text("${(camera.scale * 100).roundToInt() / 100f}×")
        }
        TextButton(enabled = camera.scale < view.limit, onClick = { change(1.5f, center) }) { Text("+") }
      }
    }
    if (chart?.legend == "bottom") Legend(chart, title, dark)
    caption?.invoke(title, summary)
  }
}
