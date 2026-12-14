package ai.dengui.android

import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.Immutable
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawWithCache
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.dp
import org.json.JSONObject

/** Shape positions and chart scales are computed once in MoonBit. */
@Immutable
data class DengUiGraphic(
  val id: String, val title: DengUiText, val summary: DengUiText, val height: Int,
  val shapes: List<Shape>, val values: List<Int>?,
) {
  enum class Kind { Stroke, Fill, Dot }

  @Immutable
  data class Shape(
    val kind: Kind, val points: List<IntOffset>, val size: Int,
    val light: Int, val dark: Int, val opacity: Int,
    val square: Boolean = false,
  )

  companion object {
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
      return DengUiGraphic(id, DengUiText.fromJson(obj.getJSONObject("title")),
        DengUiText.fromJson(obj.getJSONObject("summary")), height, shapes, values)
    }
  }
}

// Cache paths in device space. Animating the enclosing graphics layer
// does not rebuild paths or send display ticks over the bridge.
private fun Modifier.plot(shapes: List<DengUiGraphic.Shape>, dark: Boolean) = drawWithCache {
  val margin = shapes.maxOf { it.size * if (it.kind == DengUiGraphic.Kind.Dot) 1f else 0.5f } * density
  val width = size.width - 2 * margin
  val height = size.height - 2 * margin
  fun position(point: IntOffset) = Offset(
    margin + point.x * width / 1000f, margin + point.y * height / 1000f,
  )
  val layers = mutableListOf<DrawScope.() -> Unit>()
  if (width > 0 && height > 0) for (shape in shapes) {
    val rgb = if (dark) shape.dark else shape.light
    val color = Color(rgb or 0xff000000.toInt()).copy(alpha = shape.opacity / 100f)
    val measure = shape.size * density
    val start = position(shape.points.first())
    if (shape.kind == DengUiGraphic.Kind.Dot) {
      if (shape.square) {
        layers.add { drawRect(color, start - Offset(measure, measure), Size(2 * measure, 2 * measure)) }
      } else layers.add { drawCircle(color, measure, start) }
      continue
    }
    val path = Path()
    path.moveTo(start.x, start.y)
    for (i in 1 until shape.points.size) {
      val point = position(shape.points[i])
      path.lineTo(point.x, point.y)
    }
    if (shape.kind == DengUiGraphic.Kind.Fill) {
      path.close()
      layers.add { drawPath(path, color) }
    } else {
      val stroke = Stroke(width = measure, cap = StrokeCap.Round, join = StrokeJoin.Round)
      layers.add { drawPath(path, color, style = stroke) }
    }
  }
  onDrawBehind { for (draw in layers) draw() }
}

@Composable
internal fun DengGraphicView(
  item: DengUiGraphic, resolveText: (String, Map<String, String>) -> String, transform: Modifier,
  caption: (@Composable (String, String) -> Unit)? = null,
) {
  val title = item.title.resolve(resolveText)
  val summary = item.summary.resolve(resolveText)
  Column(
    modifier = Modifier.fillMaxWidth().testTag(item.id).clearAndSetSemantics {
      role = Role.Image
      contentDescription = title
      stateDescription = summary
    }.padding(if (caption == null) 16.dp else 0.dp),
    verticalArrangement = Arrangement.spacedBy(4.dp),
  ) {
    if (caption == null) {
      Text(title, style = MaterialTheme.typography.titleMedium)
      Text(summary, style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
    }
    Box(Modifier.fillMaxWidth().padding(top = if (caption == null) 8.dp else 0.dp).height(item.height.dp)
      .then(transform).plot(item.shapes, isSystemInDarkTheme()))
    caption?.invoke(title, summary)
  }
}
