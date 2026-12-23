package ai.dengui.android

import android.content.ClipData
import android.content.ClipDescription
import android.graphics.BitmapFactory
import android.graphics.RenderEffect
import android.graphics.RuntimeShader
import android.os.Build
import androidx.compose.animation.AnimatedVisibilityScope
import androidx.compose.animation.ExperimentalSharedTransitionApi
import androidx.compose.animation.SharedTransitionScope
import androidx.compose.foundation.focusable
import androidx.compose.foundation.interaction.collectIsFocusedAsState
import androidx.compose.runtime.mutableDoubleStateOf
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.graphics.asComposeRenderEffect
import androidx.compose.ui.layout.boundsInWindow
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.foundation.draganddrop.dragAndDropSource
import androidx.compose.foundation.draganddrop.dragAndDropTarget
import androidx.compose.ui.draganddrop.DragAndDropEvent
import androidx.compose.ui.draganddrop.DragAndDropTarget
import androidx.compose.ui.draganddrop.DragAndDropTransferData
import androidx.compose.ui.draganddrop.mimeTypes
import androidx.compose.ui.draganddrop.toAndroidDragEvent
import androidx.compose.animation.animateContentSize
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.FastOutLinearInEasing
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.FiniteAnimationSpec
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.LinearOutSlowInEasing
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.Image
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.gestures.detectHorizontalDragGestures
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.selection.toggleable
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.LocalContentColor
import androidx.compose.material3.LocalTextStyle
import androidx.compose.material3.surfaceColorAtElevation
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.pager.HorizontalPager
import androidx.compose.foundation.pager.rememberPagerState
import androidx.compose.material3.pulltorefresh.PullToRefreshBox
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.snapshotFlow
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.produceState
import androidx.compose.ui.Alignment
import androidx.compose.foundation.hoverable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsHoveredAsState
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.blur
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.LinearGradientShader
import androidx.compose.ui.graphics.RadialGradientShader
import androidx.compose.ui.graphics.Shader
import androidx.compose.ui.graphics.ShaderBrush
import androidx.compose.ui.graphics.TileMode
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.layout.layout
import androidx.compose.ui.input.nestedscroll.NestedScrollConnection
import androidx.compose.ui.input.nestedscroll.NestedScrollSource
import androidx.compose.ui.input.nestedscroll.nestedScroll
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalWindowInfo
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.isTraversalGroup
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import java.io.IOException
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.hypot
import kotlin.math.max
import kotlin.math.sin
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.json.JSONObject

@Immutable
data class DengHostVarSource(val kind: String, val id: String, val channel: String) {
  val key: String get() = "$kind:$id:$channel"
}

@Immutable
data class DengHostExpr(
  val kind: String,
  val scale: Double? = null,
  val offset: Double? = null,
  val min: Double? = null,
  val max: Double? = null,
  val stops: List<Pair<Double, Double>> = emptyList(),
  val stiffness: Double? = null,
  val damping: Double? = null,
) {
  fun eval(input: Double): Double = when (kind) {
    "clamp" -> {
      val raw = input * (scale ?: 1.0) + (offset ?: 0.0)
      raw.coerceIn(min ?: raw, max ?: raw)
    }
    "interpolate" -> {
      if (stops.isEmpty()) input
      else if (input <= stops.first().first) stops.first().second
      else {
        var out = stops.last().second
        for (i in 0 until stops.size - 1) {
          val (x0, y0) = stops[i]
          val (x1, y1) = stops[i + 1]
          if (input <= x1) {
            val span = x1 - x0
            val t = if (span == 0.0) 0.0 else (input - x0) / span
            out = y0 + (y1 - y0) * t
            break
          }
        }
        out
      }
    }
    "spring" -> input * (scale ?: 1.0) + (offset ?: 0.0)
    else -> input
  }
}

@Immutable
data class DengHostBinding(val source: DengHostVarSource, val expr: DengHostExpr, val target: String)

@Immutable
data class DengShaderUniform(
  val name: String,
  val kind: String,
  val value: Double? = null,
  val x: Double? = null,
  val y: Double? = null,
  val paint: DengNode.Paint? = null,
)

@Immutable
data class DengShaderEffect(
  val id: String,
  val uniforms: List<DengShaderUniform>,
  val bindings: List<DengHostBinding>,
)

val LocalDengShaderEffect = staticCompositionLocalOf<(@Composable (DengShaderEffect, Modifier) -> Modifier?)?> { null }

val LocalDengHostVars = staticCompositionLocalOf<Map<String, Double>> { emptyMap() }

@OptIn(ExperimentalSharedTransitionApi::class)
val LocalDengSharedTransitionScope = staticCompositionLocalOf<SharedTransitionScope?> { null }

val LocalDengAnimatedVisibilityScope = staticCompositionLocalOf<AnimatedVisibilityScope?> { null }

internal fun resolveDengHostVar(
  source: DengHostVarSource,
  hovered: Boolean,
  pressed: Boolean,
  focused: Boolean,
  widthPx: Float,
  heightPx: Float,
  minXPx: Float,
  minYPx: Float,
  elapsedSec: Double,
  hostVars: Map<String, Double>,
): Double = when (source.kind) {
  "interaction" -> when (source.channel) {
    "hovered" -> if (hovered) 1.0 else 0.0
    "pressed" -> if (pressed) 1.0 else 0.0
    "focused" -> if (focused) 1.0 else 0.0
    else -> 0.0
  }
  "geometry" -> when (source.channel) {
    "width" -> widthPx.toDouble()
    "height" -> heightPx.toDouble()
    "min_x" -> minXPx.toDouble()
    "min_y" -> minYPx.toDouble()
    else -> 0.0
  }
  "clock" -> if (source.channel == "elapsed_sec") elapsedSec else 0.0
  else -> hostVars[source.key] ?: if (source.kind == "scroll") hostVars["scroll:main:${source.channel}"] ?: 0.0 else 0.0
}

internal object DengAgslShaders {
  private const val LIQUID_AURORA_SRC = """
    uniform shader u_content;
    uniform float2 u_resolution;
    uniform float u_time;
    uniform float u_intensity;
    half4 main(float2 fragCoord) {
      half4 color = u_content.eval(fragCoord);
      float2 safeRes = max(u_resolution, float2(1.0, 1.0));
      float2 uv = fragCoord / safeRes;
      float t = u_time * 0.85;
      float wave1 = sin(uv.x * 4.5 + t) * cos(uv.y * 3.2 - t * 0.7);
      float wave2 = sin((uv.x + uv.y) * 5.0 - t * 1.15);
      float blend = clamp(0.5 + 0.5 * (wave1 * 0.6 + wave2 * 0.4), 0.0, 1.0);
      half3 cA = half3(0.11, 0.44, 0.96);
      half3 cB = half3(0.52, 0.28, 0.94);
      half3 cC = half3(0.08, 0.78, 0.68);
      half3 aurora = mix(mix(cA, cB, half(blend)), cC, half(0.35 + 0.35 * sin(uv.y * 3.14159 + t * 0.6)));
      half mixAmt = half(clamp(u_intensity, 0.0, 1.0) * 0.42);
      half3 outRgb = mix(color.rgb, aurora * color.a + color.rgb * (1.0 - color.a), mixAmt);
      return half4(outRgb, color.a);
    }
  """

  private const val PRISM_GRID_SRC = """
    uniform shader u_content;
    uniform float2 u_resolution;
    uniform float u_time;
    uniform float u_intensity;
    half4 main(float2 fragCoord) {
      half4 color = u_content.eval(fragCoord);
      float2 safeRes = max(u_resolution, float2(1.0, 1.0));
      float2 uv = fragCoord / safeRes;
      float2 grid = abs(fract(uv * 10.0 - 0.5) - 0.5) / 0.06;
      float lineMask = 1.0 - clamp(min(grid.x, grid.y), 0.0, 1.0);
      float shimmer = 0.5 + 0.5 * sin((uv.x * 6.0 - uv.y * 4.0) + u_time * 1.4);
      half3 prism = half3(
        half(0.45 + 0.45 * sin(u_time + uv.x * 5.0)),
        half(0.45 + 0.45 * sin(u_time + uv.y * 5.0 + 2.094)),
        half(0.55 + 0.40 * sin(u_time + (uv.x + uv.y) * 4.0 + 4.188))
      );
      half amt = half(clamp(u_intensity, 0.0, 1.0) * (0.18 + 0.35 * lineMask * shimmer));
      half3 outRgb = mix(color.rgb, prism * color.a, amt);
      return half4(outRgb, color.a);
    }
  """

  fun supports(id: String): Boolean = id == "liquid_aurora" || id == "prism_grid"

  fun sourceFor(id: String): String? = when (id) {
    "liquid_aurora" -> LIQUID_AURORA_SRC
    "prism_grid" -> PRISM_GRID_SRC
    else -> null
  }
}

@Composable
private fun Modifier.dengBuiltInShaderEffect(effect: DengShaderEffect): Modifier {
  val hostVars = LocalDengHostVars.current
  val motionScale = dengMotionScale()
  val interactionSource = remember { MutableInteractionSource() }
  val hovered by interactionSource.collectIsHoveredAsState()
  val pressed by interactionSource.collectIsPressedAsState()
  var widthPx by remember { mutableFloatStateOf(1f) }
  var heightPx by remember { mutableFloatStateOf(1f) }
  var minXPx by remember { mutableFloatStateOf(0f) }
  var minYPx by remember { mutableFloatStateOf(0f) }
  var elapsedSec by remember { mutableDoubleStateOf(0.0) }

  if (motionScale > 0f && Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
    LaunchedEffect(effect.id) {
      val start = withFrameNanos { it }
      while (true) {
        withFrameNanos { now ->
          elapsedSec = (now - start) / 1_000_000_000.0
        }
      }
    }
  }

  fun resolveUniform(name: String, fallback: Double): Double {
    var v = effect.uniforms.firstOrNull { it.name == name && it.kind == "float" }?.value ?: fallback
    val target = "uniform:$name"
    for (b in effect.bindings) {
      if (b.target == target) {
        val input = resolveDengHostVar(b.source, hovered, pressed, false, widthPx, heightPx, minXPx, minYPx, elapsedSec, hostVars)
        v = b.expr.eval(input)
      }
    }
    return v
  }

  val blur = resolveUniform("u_blur", 0.0)
  var out = this.hoverable(interactionSource).onGloballyPositioned { coords ->
    val b = coords.boundsInWindow()
    widthPx = max(1f, b.width)
    heightPx = max(1f, b.height)
    minXPx = b.left
    minYPx = b.top
  }
  if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
    val src = DengAgslShaders.sourceFor(effect.id)
    if (src != null) {
      val shader = remember(effect.id) { RuntimeShader(src) }
      val time = if (motionScale == 0f) 0f else resolveUniform("u_time", elapsedSec).toFloat()
      val intensity = resolveUniform("u_intensity", 0.65).toFloat()
      out = out.graphicsLayer {
        shader.setFloatUniform("u_resolution", max(1f, size.width), max(1f, size.height))
        shader.setFloatUniform("u_time", time)
        shader.setFloatUniform("u_intensity", intensity)
        renderEffect = RenderEffect.createRuntimeShaderEffect(shader, "u_content").asComposeRenderEffect()
      }
    }
  }
  if (blur > 0.0) out = out.blur(blur.toFloat().dp)
  return out
}

@Immutable
@ConsistentCopyVisibility
data class DengNode internal constructor(
  val kind: String, val slot: Int, val children: List<DengNode>,
  val gap: Int, val runGap: Int, val align: String, val axis: String, val below: Int, val weight: Int,
  val typography: Typography?, val image: Asset?,
  val control: Control?, val caption: DengUiText?,
  val custom: CustomSlot? = null,
  val gesture: DengGestureSpec? = null,
  val pager: Pager? = null, val refresh: Refresh? = null,
  val modifiers: List<NodeModifier> = emptyList(),
  val snap: String? = null,
) {
  fun hasExplicitWidth(): Boolean = modifiers.any { it.kind == "size" && (it.width ?: 0) > 0 }
  fun hasExplicitHeight(): Boolean = modifiers.any { it.kind == "size" && (it.height ?: 0) > 0 }

  @Immutable
  data class NodeModifier(
    val kind: String,
    val top: Int? = null, val trailing: Int? = null, val bottom: Int? = null, val leading: Int? = null,
    val paint: Paint? = null, val gradient: Gradient? = null, val material: String? = null,
    val width: Int? = null, val height: Int? = null, val radius: Int? = null, val elevation: Int? = null,
    val ratio: Float? = null, val alpha: Float? = null, val factor: Float? = null, val degrees: Float? = null,
    val x: Int? = null, val y: Int? = null,
    val id: String? = null, val action: DengUiAction? = null,
    val actions: List<DengUiButton> = emptyList(),
    val leadingActions: List<DengUiButton> = emptyList(),
    val trailingActions: List<DengUiButton> = emptyList(),
    val ms: Int? = null, val curve: String? = null,
    val stiffness: Float? = null, val damping: Float? = null,
    val fade: Boolean? = null, val group: String? = null,
    val dragType: String? = null, val payload: String? = null,
    val accepts: List<String> = emptyList(),
    val bindings: List<DengHostBinding> = emptyList(),
    val uniforms: List<DengShaderUniform> = emptyList(),
    val safeTop: Boolean? = null, val safeTrailing: Boolean? = null,
    val safeBottom: Boolean? = null, val safeLeading: Boolean? = null,
    val label: DengUiText? = null, val hint: DengUiText? = null, val role: String? = null,
  )
  data class Pager(val id: String, val selected: Int, val actions: List<DengUiAction>)
  data class Refresh(val id: String, val refreshing: Boolean, val action: DengUiAction)
  data class Control(val style: String, val vertical: Boolean)
  data class CustomSlot(val id: String, val slice: String, val ratio: Float)
  data class Paint(val light: Int, val dark: Int, val opacity: Int) {
    fun color(night: Boolean) =
      Color((if (night) dark else light) or 0xff000000.toInt()).copy(alpha = opacity / 100f)
  }
  data class GradientStop(val position: Int, val paint: Paint)
  data class Gradient(
    val kind: String,
    val angle: Int,
    val cx: Int,
    val cy: Int,
    val stops: List<GradientStop>,
  ) {
    fun toBrush(night: Boolean): Brush {
      val ordered = stops.sortedBy { it.position }
      val colors = ordered.map { it.paint.color(night) }
      val fractions = ordered.map { it.position / 100f }
      return object : ShaderBrush() {
        override fun createShader(size: Size): Shader {
          val w = max(1f, size.width)
          val h = max(1f, size.height)
          return if (kind == "radial") {
            val center = Offset(w * cx / 100f, h * cy / 100f)
            val radius = max(1f, hypot(w.toDouble(), h.toDouble()).toFloat() * 0.5f)
            RadialGradientShader(
              center = center,
              radius = radius,
              colors = colors,
              colorStops = fractions,
              tileMode = TileMode.Clamp,
            )
          } else {
            val rad = Math.toRadians(angle.toDouble())
            val dx = sin(rad).toFloat()
            val dy = -cos(rad).toFloat()
            val halfLen = (abs(w * dx) + abs(h * dy)) / 2f
            val start = Offset(w / 2f - dx * halfLen, h / 2f - dy * halfLen)
            val end = Offset(w / 2f + dx * halfLen, h / 2f + dy * halfLen)
            LinearGradientShader(
              from = start,
              to = end,
              colors = colors,
              colorStops = fractions,
              tileMode = TileMode.Clamp,
            )
          }
        }
      }
    }
  }
  data class Typography(
    val size: Int,
    val weight: Int,
    val line: Float,
    val tracking: Float,
    val color: Paint?,
    val heading: Int,
    val gradient: Gradient? = null,
  )
  data class Asset(val src: String, val dark: String, val fit: String, val ratio: Float)

  companion object {
    internal val remoteClient by lazy { okhttp3.OkHttpClient() }
    private fun JSONObject.containerAction(): DengUiAction {
      val action = DengUiAction.fromJson(this)
      require(action.eventJson != null && action.openSheet == null &&
        !action.dismissSheet && action.confirm == null)
      return action
    }
    private fun JSONObject.number(key: String, min: Int, max: Int): Int {
      val n = get(key) as Number
      return n.toInt().also { require(it in min..max && it.toDouble() == n.toDouble()) }
    }
    private fun JSONObject.paint(key: String) = optJSONObject(key)?.run {
      Paint(number("light", 0, 0xffffff), number("dark", 0, 0xffffff), number("opacity", 0, 100))
    }
    private fun JSONObject.gradient(key: String): Gradient? = optJSONObject(key)?.run {
      val gKind = getString("kind").also { require(it == "linear" || it == "radial") }
      val gAngle = number("angle", 0, 360)
      val gCx = number("cx", 0, 100)
      val gCy = number("cy", 0, 100)
      val rawStops = getJSONArray("stops")
      require(rawStops.length() in 2..8)
      val gStops = List(rawStops.length()) { idx ->
        val stopObj = rawStops.getJSONObject(idx)
        val pos = stopObj.number("position", 0, 100)
        val stopPaint = requireNotNull(stopObj.paint("paint"))
        GradientStop(pos, stopPaint)
      }
      Gradient(gKind, gAngle, gCx, gCy, gStops)
    }
    private fun JSONObject.asset(key: String) = getString(key).also {
      if (it.startsWith("https://")) {
        require(it.length in 9..512 && it.all { c -> c.code in 33..126 })
      } else {
        require(it.matches(Regex("[a-zA-Z0-9._/-]{1,512}")) && !it.startsWith('/') && ".." !in it && "//" !in it)
      }
    }
    private fun String.isValidSlotIdent(): Boolean =
      length in 1..128 && all { it.code in 33..126 && (it.isLetterOrDigit() || it in "._:-") }

    internal fun fromJson(json: JSONObject, items: List<DengUiItem>): DengNode {
      var next = 0
      var remaining = 512
      fun read(obj: JSONObject, depth: Int, passive: Boolean = false, inside: Boolean = false): DengNode = with(obj) {
        require(depth <= 32 && remaining-- > 0)
        val kind = getString("kind")
        val gesture = if (isNull("gesture")) null else DengGestureSpec.read(getJSONObject("gesture"))
        require(gesture == null || (!passive && !inside))
        val surface = inside || gesture != null
        require(!surface || kind !in setOf("pager", "refresh", "scroll", "custom"))
        val slot = number("slot", -1, 511)
        val nodes = getJSONArray("children")
        require(nodes.length() <= remaining)
        require((kind == "pager") == !isNull("pager") && (kind == "refresh") == !isNull("refresh"))
        val pager = optJSONObject("pager")?.run {
          val actions = getJSONArray("actions")
          require(actions.length() == nodes.length() && nodes.length() > 0)
          Pager((get("id") as String).also { require(it.isValidSlotIdent()) },
            number("selected", 0, nodes.length() - 1),
            List(actions.length()) { actions.getJSONObject(it).containerAction() })
        }
        val refresh = optJSONObject("refresh")?.run {
          require(nodes.length() == 1)
          Refresh((get("id") as String).also { require(it.isValidSlotIdent()) },
            get("refreshing") as Boolean, getJSONObject("action").containerAction())
        }
        val caption = obj.optJSONObject("caption")?.let { DengUiText.fromJson(it) }
        val control = obj.optJSONObject("control")?.run {
          val style = getString("style")
          require(style in setOf("automatic", "plain", "outlined", "filled"))
          Control(style, get("vertical") as Boolean)
        }
        val axis = getString("axis")
        val snap = if (isNull("snap")) null else getString("snap")
        require(kind == "scroll" || snap == null)
        require(control == null || kind == "item" && !passive)
        require((caption != null) == (passive && (kind == "text" || kind == "image")))
        when (kind) {
          "row", "column", "overlay", "wrap", "pager", "refresh" -> require(slot == -1)
          "scroll" -> require(slot == -1 && (axis == "horizontal" || axis == "vertical") && (snap == null || snap == "page" || snap == "aligned") && nodes.length() == 1)
          "spacer" -> require(slot == -1 && nodes.length() == 0)
          "text", "image" -> {
            require(nodes.length() == 0)
            if (passive) require(slot == -1)
            else {
              require(slot == next && items.getOrNull(slot) is DengUiItem.Row)
              next++
            }
          }
          "custom" -> {
            require(!passive && nodes.length() == 0 && slot == next && items.getOrNull(slot) is DengUiItem.Row)
            next++
          }
          "item" -> {
            require(!passive && slot == next && slot < items.size)
            require(!surface || items[slot] is DengUiItem.Button)
            if (control == null) require(nodes.length() == 0)
            else {
              val count = when (val item = items[slot]) {
                is DengUiItem.Button, is DengUiItem.Toggle, is DengUiItem.Row, is DengUiItem.Menu -> 1
                is DengUiItem.Picker -> item.options.size.also { require(it >= 2) }
                else -> error("Unsupported control")
              }
              require(nodes.length() == count || nodes.length() == 0 && control.style != "automatic")
            }
            next++
          }
          else -> error("Unknown composition node")
        }
        val type = optJSONObject("typography")?.run {
          Typography(number("size", 8, 256), number("weight", 100, 900),
            getDouble("line_height").also { require(it in 1.0..4.0) }.toFloat(),
            getDouble("tracking").also { require(it in -8.0..32.0) }.toFloat(),
            paint("color"), number("heading", 0, 6), gradient("gradient"))
        }
        val image = optJSONObject("image")?.run {
          Asset(asset("src"), asset("dark"), getString("fit").also { require(it == "contain" || it == "cover") },
            getDouble("ratio").also { require(it in 0.05..20.0) }.toFloat())
        }
        val custom = optJSONObject("custom")?.run {
          val cid = getString("id").also { require(it.isValidSlotIdent()) }
          val slice = getString("slice").also { require(it.isValidSlotIdent()) }
          val ratio = getDouble("ratio").toFloat()
          require(ratio == 0f || ratio in 0.05f..20f)
          CustomSlot(cid, slice, ratio)
        }
        require((kind == "text") == (type != null) && (kind == "image") == (image != null) && (kind == "custom") == (custom != null))
        val alignment = getString("align")
        require(alignment in setOf("start", "center", "end", "stretch"))
        val modifiers = optJSONArray("modifiers")?.let { arr ->
          parseModifiers(arr, passive)
        } ?: emptyList()
        if (kind == "pager" || kind == "refresh") {
          require(!passive && modifiers.any { it.kind == "size" && (it.height ?: 0) > 0 } && axis.isEmpty())
        }
        DengNode(
          kind, slot, List(nodes.length()) { read(nodes.getJSONObject(it), depth + 1, passive || control != null, surface) },
          number("gap", 0, 512), number("run_gap", 0, 512), alignment, axis,
          number("below", 0, 8192), number("weight", 0, 12),
          type, image, control, caption,
          custom, gesture, pager, refresh, modifiers, snap,
        )
      }
      return read(json, 1).also { require(next == items.size) }
    }

    internal fun fromPassiveJson(json: JSONObject, allowInteractiveSlot: Boolean = false): DengNode {
      var remaining = 256
      fun readPassive(obj: JSONObject, depth: Int): DengNode = with(obj) {
        require(depth <= 24 && remaining-- > 0)
        val kind = getString("kind")
        require(isNull("gesture") && isNull("pager") && isNull("refresh") && isNull("control") && isNull("custom"))
        val slot = number("slot", -1, -1)
        val nodes = getJSONArray("children")
        require(nodes.length() <= remaining)
        val caption = obj.optJSONObject("caption")?.let { DengUiText.fromJson(it) }
        val axis = getString("axis")
        val snap = if (isNull("snap")) null else getString("snap")
        require(kind == "scroll" || snap == null)
        require((caption != null) == (kind == "text" || kind == "image"))
        when (kind) {
          "row", "column", "overlay", "wrap" -> Unit
          "scroll" -> require((axis == "horizontal" || axis == "vertical") && (snap == null || snap == "page" || snap == "aligned") && nodes.length() == 1)
          "spacer", "text", "image" -> require(nodes.length() == 0)
          else -> error("Unsupported passive node kind: $kind")
        }
        val type = optJSONObject("typography")?.run {
          Typography(number("size", 8, 256), number("weight", 100, 900),
            getDouble("line_height").also { require(it in 1.0..4.0) }.toFloat(),
            getDouble("tracking").also { require(it in -8.0..32.0) }.toFloat(),
            paint("color"), number("heading", 0, 6), gradient("gradient"))
        }
        val image = optJSONObject("image")?.run {
          Asset(asset("src"), asset("dark"), getString("fit").also { require(it == "contain" || it == "cover") },
            getDouble("ratio").also { require(it in 0.05..20.0) }.toFloat())
        }
        require((kind == "text") == (type != null) && (kind == "image") == (image != null))
        val alignment = getString("align")
        require(alignment in setOf("start", "center", "end", "stretch"))
        val modifiers = optJSONArray("modifiers")?.let { arr ->
          parseModifiers(arr, passive = true, allowInteractiveSlot = allowInteractiveSlot)
        } ?: emptyList()
        DengNode(
          kind, slot, List(nodes.length()) { readPassive(nodes.getJSONObject(it), depth + 1) },
          number("gap", 0, 512), number("run_gap", 0, 512), alignment, axis,
          number("below", 0, 8192), number("weight", 0, 12),
          type, image, null, caption,
          null, null, null, null, modifiers, snap,
        )
      }
      return readPassive(json, 1)
    }

    private fun validAnimCurve(curve: String?, ms: Int?, stiffness: Float?, damping: Float?): Boolean = when (curve) {
      "linear", "ease_in", "ease_out", "ease_in_out" -> ms != null && ms in 0..5000
      "spring" -> (ms == null || ms in 0..5000) &&
        stiffness != null && stiffness.isFinite() && stiffness in 10f..2000f &&
        damping != null && damping.isFinite() && damping in 1f..100f
      else -> false
    }

    private fun parseButtonList(
      raw: org.json.JSONArray?,
      maxCount: Int,
      seen: MutableSet<String>,
    ): List<DengUiButton> {
      if (raw == null) return emptyList()
      require(raw.length() <= maxCount)
      return List(raw.length()) { idx ->
        val btn = DengUiButton.fromJson(raw.getJSONObject(idx))
        require(btn.id.isValidSlotIdent() && seen.add(btn.id))
        btn
      }
    }

    private fun parseHostSource(obj: JSONObject): DengHostVarSource {
      val kind = obj.getString("kind")
      val id = obj.getString("id").also { require(it.isValidSlotIdent()) }
      val channel = obj.getString("channel")
      val valid = when (kind) {
        "gesture" -> channel in setOf("dx", "dy", "scale", "rotation", "velocity_x", "velocity_y")
        "scroll" -> channel in setOf("offset_x", "offset_y", "progress")
        "geometry" -> channel in setOf("width", "height", "min_x", "min_y")
        "interaction" -> channel in setOf("hovered", "pressed", "focused")
        "clock" -> channel == "elapsed_sec"
        else -> false
      }
      require(valid)
      return DengHostVarSource(kind, id, channel)
    }

    private fun parseHostExpr(obj: JSONObject): DengHostExpr {
      val kind = obj.getString("kind")
      return when (kind) {
        "clamp" -> {
          val s = obj.getDouble("scale").also { require(it.isFinite()) }
          val o = obj.getDouble("offset").also { require(it.isFinite()) }
          val lo = obj.getDouble("min").also { require(it.isFinite()) }
          val hi = obj.getDouble("max").also { require(it.isFinite() && lo <= it) }
          DengHostExpr(kind, scale = s, offset = o, min = lo, max = hi)
        }
        "interpolate" -> {
          val rawStops = obj.getJSONArray("stops")
          require(rawStops.length() in 2..16)
          var prevX: Double? = null
          val stops = List(rawStops.length()) { i ->
            val pair = rawStops.getJSONArray(i)
            require(pair.length() == 2)
            val x = pair.getDouble(0).also { require(it.isFinite()) }
            val y = pair.getDouble(1).also { require(it.isFinite()) }
            prevX?.let { require(x > it) }
            prevX = x
            x to y
          }
          DengHostExpr(kind, stops = stops)
        }
        "spring" -> {
          val s = obj.getDouble("scale").also { require(it.isFinite()) }
          val o = obj.getDouble("offset").also { require(it.isFinite()) }
          val k = obj.getDouble("stiffness").also { require(it.isFinite() && it in 10.0..2000.0) }
          val c = obj.getDouble("damping").also { require(it.isFinite() && it in 1.0..100.0) }
          DengHostExpr(kind, scale = s, offset = o, stiffness = k, damping = c)
        }
        else -> error("Unknown host expr kind: $kind")
      }
    }

    private fun parseHostBindings(raw: org.json.JSONArray?, minCount: Int, maxCount: Int): List<DengHostBinding> {
      if (raw == null) {
        require(minCount == 0)
        return emptyList()
      }
      require(raw.length() in minCount..maxCount)
      return List(raw.length()) { i ->
        val b = raw.getJSONObject(i)
        val source = parseHostSource(b.getJSONObject("source"))
        val expr = parseHostExpr(b.getJSONObject("expr"))
        val target = b.getString("target")
        val validTarget = target in setOf(
          "offset_x", "offset_y", "scale", "rotation", "opacity", "corner_radius", "blur_radius",
        ) || (target.startsWith("uniform:") && target.removePrefix("uniform:").isValidSlotIdent())
        require(validTarget)
        DengHostBinding(source, expr, target)
      }
    }

    private fun parseShaderUniforms(raw: org.json.JSONArray?): List<DengShaderUniform> {
      if (raw == null) return emptyList()
      require(raw.length() <= 16)
      val seen = mutableSetOf<String>()
      return List(raw.length()) { i ->
        val u = raw.getJSONObject(i)
        val name = u.getString("name").also { require(it.isValidSlotIdent() && seen.add(it)) }
        when (val uk = u.getString("kind")) {
          "float" -> DengShaderUniform(name, uk, value = u.getDouble("value").also { require(it.isFinite()) })
          "vec2" -> DengShaderUniform(
            name, uk,
            x = u.getDouble("x").also { require(it.isFinite()) },
            y = u.getDouble("y").also { require(it.isFinite()) },
          )
          "color" -> DengShaderUniform(name, uk, paint = requireNotNull(u.paint("paint")))
          else -> error("Unknown shader uniform kind: $uk")
        }
      }
    }

    private fun parseModifiers(
      arr: org.json.JSONArray,
      passive: Boolean,
      allowInteractiveSlot: Boolean = false,
    ): List<NodeModifier> {
      require(arr.length() <= 32)
      return List(arr.length()) { idx ->
        val m = arr.getJSONObject(idx)
        val mk = m.getString("kind")
        when (mk) {
          "padding" -> NodeModifier(
            mk,
            top = if (m.isNull("top")) null else m.number("top", 0, 512),
            trailing = if (m.isNull("trailing")) null else m.number("trailing", 0, 512),
            bottom = if (m.isNull("bottom")) null else m.number("bottom", 0, 512),
            leading = if (m.isNull("leading")) null else m.number("leading", 0, 512),
          )
          "background" -> NodeModifier(mk, paint = requireNotNull(m.paint("paint")))
          "gradient" -> NodeModifier(mk, gradient = requireNotNull(m.gradient("gradient")))
          "material" -> NodeModifier(mk, material = m.getString("material").also { require(it in setOf("thin", "regular", "thick")) })
          "border" -> NodeModifier(
            mk,
            paint = requireNotNull(m.paint("paint")),
            width = if (m.isNull("width")) null else m.number("width", 1, 16),
            radius = if (m.isNull("radius")) null else m.number("radius", 0, 512),
          )
          "clip_rounded" -> NodeModifier(mk, radius = m.number("radius", 0, 512))
          "clip_circle" -> NodeModifier(mk)
          "shadow" -> NodeModifier(mk, elevation = m.number("elevation", 0, 3))
          "size", "min_size", "max_size" -> {
            val w = if (m.isNull("width")) null else m.number("width", 0, 8192)
            val h = if (m.isNull("height")) null else m.number("height", 0, 8192)
            require(w != null || h != null)
            NodeModifier(mk, width = w, height = h)
          }
          "aspect_ratio" -> NodeModifier(mk, ratio = m.getDouble("ratio").also { require(it.isFinite() && it in 0.05..20.0) }.toFloat())
          "opacity" -> NodeModifier(mk, alpha = m.getDouble("alpha").also { require(it.isFinite() && it in 0.0..1.0) }.toFloat())
          "offset" -> NodeModifier(
            mk,
            x = if (m.isNull("x")) null else m.number("x", -2048, 2048),
            y = if (m.isNull("y")) null else m.number("y", -2048, 2048),
          )
          "scale" -> NodeModifier(mk, factor = m.getDouble("factor").also { require(it.isFinite() && it in 0.01..10.0) }.toFloat())
          "rotation" -> NodeModifier(mk, degrees = m.getDouble("degrees").also { require(it.isFinite() && it in -3600.0..3600.0) }.toFloat())
          "on_tap" -> {
            require(!passive || allowInteractiveSlot)
            val id = m.getString("id").also { require(it.isValidSlotIdent()) }
            NodeModifier(mk, id = id, action = DengUiAction.fromJson(m.getJSONObject("action")))
          }
          "context_menu" -> {
            require(!passive || allowInteractiveSlot)
            val actions = parseButtonList(m.optJSONArray("actions"), 16, mutableSetOf())
            require(actions.isNotEmpty())
            NodeModifier(mk, actions = actions)
          }
          "swipe_actions" -> {
            require(!passive)
            val seen = mutableSetOf<String>()
            val leading = parseButtonList(m.optJSONArray("leading_actions"), 4, seen)
            val trailing = parseButtonList(m.optJSONArray("trailing_actions"), 4, seen)
            require(leading.isNotEmpty() || trailing.isNotEmpty())
            NodeModifier(mk, leadingActions = leading, trailingActions = trailing)
          }
          "animate" -> {
            val ms = if (m.isNull("ms")) null else m.number("ms", 0, 5000)
            val curve = if (m.isNull("curve")) null else m.getString("curve")
            val stiffness = if (m.isNull("stiffness")) null else m.getDouble("stiffness").toFloat()
            val damping = if (m.isNull("damping")) null else m.getDouble("damping").toFloat()
            require(validAnimCurve(curve, ms, stiffness, damping))
            NodeModifier(mk, ms = ms, curve = curve, stiffness = stiffness, damping = damping)
          }
          "transition" -> {
            val ms = if (m.isNull("ms")) null else m.number("ms", 0, 5000)
            val curve = if (m.isNull("curve")) null else m.getString("curve")
            val stiffness = if (m.isNull("stiffness")) null else m.getDouble("stiffness").toFloat()
            val damping = if (m.isNull("damping")) null else m.getDouble("damping").toFloat()
            val x = if (m.isNull("x")) null else m.number("x", -512, 512)
            val y = if (m.isNull("y")) null else m.number("y", -512, 512)
            val factor = if (m.isNull("factor")) null else m.getDouble("factor").also { require(it.isFinite() && it in 0.1..2.0) }.toFloat()
            val fade = if (m.isNull("fade")) null else m.getBoolean("fade")
            require(validAnimCurve(curve, ms, stiffness, damping))
            NodeModifier(mk, factor = factor, x = x, y = y, ms = ms, curve = curve, stiffness = stiffness, damping = damping, fade = fade)
          }
          "matched_id" -> {
            val id = m.getString("id").also { require(it.isValidSlotIdent()) }
            val group = if (m.isNull("group")) null else m.getString("group").also { require(it.isValidSlotIdent()) }
            NodeModifier(mk, id = id, group = group)
          }
          "draggable" -> {
            require(!passive)
            val id = m.getString("id").also { require(it.isValidSlotIdent()) }
            val dragType = m.getString("drag_type").also { require(it.isValidSlotIdent()) }
            val payload = m.getString("payload")
            NodeModifier(mk, id = id, dragType = dragType, payload = payload)
          }
          "drop_target" -> {
            require(!passive)
            val id = m.getString("id").also { require(it.isValidSlotIdent()) }
            val rawAccepts = m.getJSONArray("accepts")
            require(rawAccepts.length() in 1..16)
            val accepts = List(rawAccepts.length()) { i ->
              rawAccepts.getString(i).also { require(it.isValidSlotIdent()) }
            }
            val action = if (m.isNull("action")) null else m.optJSONObject("action")?.let(DengUiAction::fromJson)
            NodeModifier(mk, id = id, action = action, accepts = accepts)
          }
          "host_bind" -> {
            val bindings = parseHostBindings(m.optJSONArray("bindings"), minCount = 1, maxCount = 16)
            NodeModifier(mk, bindings = bindings)
          }
          "effect" -> {
            val id = m.getString("id").also { require(it.isValidSlotIdent()) }
            val uniforms = parseShaderUniforms(m.optJSONArray("uniforms"))
            val bindings = parseHostBindings(m.optJSONArray("bindings"), minCount = 0, maxCount = 8)
            NodeModifier(mk, id = id, uniforms = uniforms, bindings = bindings)
          }
          "safe_area_inset" -> {
            val st = if (m.isNull("safe_top")) null else m.getBoolean("safe_top")
            val str = if (m.isNull("safe_trailing")) null else m.getBoolean("safe_trailing")
            val sb = if (m.isNull("safe_bottom")) null else m.getBoolean("safe_bottom")
            val sl = if (m.isNull("safe_leading")) null else m.getBoolean("safe_leading")
            require(st == true || str == true || sb == true || sl == true)
            NodeModifier(mk, safeTop = st, safeTrailing = str, safeBottom = sb, safeLeading = sl)
          }
          "hover_style" -> {
            val p = m.paint("paint")
            val f = if (m.isNull("factor")) null else m.getDouble("factor").also { require(it.isFinite() && it in 0.01..10.0) }.toFloat()
            val a = if (m.isNull("alpha")) null else m.getDouble("alpha").also { require(it.isFinite() && it in 0.0..1.0) }.toFloat()
            require(p != null || f != null || a != null)
            NodeModifier(mk, paint = p, factor = f, alpha = a)
          }
          "accessibility" -> {
            val lbl = m.optJSONObject("label")?.let(DengUiText::fromJson)
            val hnt = m.optJSONObject("hint")?.let(DengUiText::fromJson)
            val r = if (m.isNull("role")) null else m.getString("role").also {
              require(it in setOf("button", "header", "link", "image", "summary"))
            }
            require(lbl != null || hnt != null || r != null)
            NodeModifier(mk, label = lbl, hint = hnt, role = r)
          }
          else -> error("Unknown modifier kind: $mk")
        }
      }
    }
  }
}

private sealed interface ImageLoadState {
  data object Loading : ImageLoadState
  data class Loaded(val bitmap: ImageBitmap) : ImageLoadState
  data object Failed : ImageLoadState
}

@Composable
private fun LocalImage(asset: DengNode.Asset, night: Boolean, alt: String, modifier: Modifier) {
  val assets = LocalContext.current.assets
  val path = if (night) asset.dark else asset.src
  val loadState by produceState<ImageLoadState>(ImageLoadState.Loading, assets, path) {
    value = ImageLoadState.Loading
    val loaded = withContext(Dispatchers.IO) {
      if (path.startsWith("https://")) {
        try {
          val req = okhttp3.Request.Builder().url(path).build()
          DengNode.remoteClient.newCall(req).execute().use { res ->
            if (res.isSuccessful) res.body?.bytes()?.let { bytes ->
              BitmapFactory.decodeByteArray(bytes, 0, bytes.size)?.asImageBitmap()
            } else null
          }
        } catch (_: IOException) { null }
      } else {
        try {
          assets.open(path).use { BitmapFactory.decodeStream(it)?.asImageBitmap() }
        } catch (_: IOException) { null }
      }
    }
    value = if (loaded != null) ImageLoadState.Loaded(loaded) else ImageLoadState.Failed
  }
  val frame = modifier.fillMaxWidth().aspectRatio(asset.ratio)
  when (val state = loadState) {
    is ImageLoadState.Loaded ->
      Image(state.bitmap, alt, frame, contentScale = if (asset.fit == "cover") ContentScale.Crop else ContentScale.Fit)
    ImageLoadState.Loading ->
      Box(
        frame
          .background(MaterialTheme.colorScheme.surfaceVariant.copy(alpha = 0.55f))
          .semantics { contentDescription = alt },
        contentAlignment = Alignment.Center,
      ) {
        CircularProgressIndicator(Modifier.size(20.dp), strokeWidth = 2.dp)
      }
    ImageLoadState.Failed ->
      Box(
        frame
          .background(MaterialTheme.colorScheme.surfaceVariant.copy(alpha = 0.72f))
          .semantics { contentDescription = alt },
        contentAlignment = Alignment.Center,
      ) {
        Text(
          alt,
          color = MaterialTheme.colorScheme.onSurfaceVariant,
          style = MaterialTheme.typography.bodySmall,
          modifier = Modifier.padding(8.dp),
        )
      }
  }
}

@Composable
internal fun DengComposition(
  n: DengNode, items: List<DengUiItem>, resolve: (String, Map<String, String>) -> String,
  activate: (DengUiAction) -> Unit, modifier: Modifier = Modifier, navigation: DengUiNavigation? = null,
  render: @Composable (Int) -> Unit,
) {
  NodeScope(items, resolve, activate, navigation, render).Node(n, modifier)
}

private class NodeScope(
  val items: List<DengUiItem>, val resolve: (String, Map<String, String>) -> String,
  val activate: (DengUiAction) -> Unit, val navigation: DengUiNavigation?,
  val render: @Composable (Int) -> Unit,
) {
  fun label(n: DengNode) = (n.caption ?: (items[n.slot] as DengUiItem.Row).title).resolve(resolve)
}

private fun <T> modifierAnimSpec(m: DengNode.NodeModifier): FiniteAnimationSpec<T> = when (m.curve) {
  "spring" -> {
    val k = m.stiffness ?: 300f
    val d = m.damping ?: 24f
    val ratio = (d / (2f * kotlin.math.sqrt(k.toDouble()).toFloat())).coerceIn(0.1f, 2f)
    spring(dampingRatio = ratio, stiffness = k)
  }
  "linear" -> tween(durationMillis = m.ms ?: 220, easing = LinearEasing)
  "ease_in" -> tween(durationMillis = m.ms ?: 220, easing = FastOutLinearInEasing)
  "ease_out" -> tween(durationMillis = m.ms ?: 220, easing = LinearOutSlowInEasing)
  else -> tween(durationMillis = m.ms ?: 220, easing = FastOutSlowInEasing)
}

@Composable
@OptIn(androidx.compose.material3.ExperimentalMaterial3Api::class, ExperimentalFoundationApi::class, ExperimentalSharedTransitionApi::class)
private fun NodeScope.Node(n: DengNode, modifier: Modifier = Modifier) {
  val night = isSystemInDarkTheme()
  val contextMenuMod = n.modifiers.lastOrNull { it.kind == "context_menu" }
  val swipeMod = n.modifiers.lastOrNull { it.kind == "swipe_actions" }
  val transitionMod = n.modifiers.lastOrNull { it.kind == "transition" }
  val tapMod = n.modifiers.lastOrNull { it.kind == "on_tap" }
  var contextMenuOpen by remember { mutableStateOf(false) }
  var swipeOffset by remember { mutableStateOf(0f) }
  var box = modifier
  if (transitionMod != null) {
    val progress = remember { Animatable(0f) }
    LaunchedEffect(Unit) {
      progress.animateTo(1f, animationSpec = modifierAnimSpec(transitionMod))
    }
    val p = progress.value
    val density = LocalDensity.current.density
    val startAlpha = if (transitionMod.fade != false) 0f else 1f
    val startX = (transitionMod.x ?: 0) * density
    val startY = (transitionMod.y ?: 0) * density
    val startScale = transitionMod.factor ?: 1f
    box = box.graphicsLayer {
      alpha = startAlpha + (1f - startAlpha) * p
      translationX = startX * (1f - p)
      translationY = startY * (1f - p)
      val s = startScale + (1f - startScale) * p
      scaleX = s
      scaleY = s
    }
  }
  if (n.gesture != null) box = box.dengGestures(n.gesture, activate)
  for (m in n.modifiers) {
    box = when (m.kind) {
      "padding" -> box.padding(
        start = (m.leading ?: 0).dp, top = (m.top ?: 0).dp,
        end = (m.trailing ?: 0).dp, bottom = (m.bottom ?: 0).dp,
      )
      "background" -> m.paint?.let { box.background(it.color(night)) } ?: box
      "gradient" -> m.gradient?.let { box.background(it.toBrush(night)) } ?: box
      "material" -> when (m.material) {
        "thin" -> box.background(MaterialTheme.colorScheme.surfaceColorAtElevation(2.dp).copy(alpha = 0.72f))
        "regular" -> box.background(MaterialTheme.colorScheme.surfaceColorAtElevation(4.dp).copy(alpha = 0.84f))
        "thick" -> box.background(MaterialTheme.colorScheme.surfaceColorAtElevation(8.dp).copy(alpha = 0.92f))
        else -> box
      }
      "border" -> m.paint?.let {
        box.border((m.width ?: 1).dp, it.color(night), RoundedCornerShape((m.radius ?: 0).dp))
      } ?: box
      "clip_rounded" -> box.clip(RoundedCornerShape((m.radius ?: 0).dp))
      "clip_circle" -> box.clip(CircleShape)
      "shadow" -> {
        val e = m.elevation ?: 0
        if (e > 0) box.shadow((e * 3).dp, RoundedCornerShape(0.dp)) else box
      }
      "size" -> {
        var s = box
        m.width?.let { s = s.width(it.dp) }
        m.height?.let { s = s.height(it.dp) }
        s
      }
      "min_size" -> {
        var s = box
        m.width?.let { s = s.widthIn(min = it.dp) }
        m.height?.let { s = s.heightIn(min = it.dp) }
        s
      }
      "max_size" -> {
        var s = box
        m.width?.let { s = s.widthIn(max = it.dp) }
        m.height?.let { s = s.heightIn(max = it.dp) }
        s
      }
      "aspect_ratio" -> m.ratio?.let { box.aspectRatio(it) } ?: box
      "opacity" -> m.alpha?.let { box.alpha(it) } ?: box
      "offset" -> box.offset(x = (m.x ?: 0).dp, y = (m.y ?: 0).dp)
      "scale" -> m.factor?.let { f -> box.graphicsLayer(scaleX = f, scaleY = f) } ?: box
      "rotation" -> m.degrees?.let { d -> box.graphicsLayer(rotationZ = d) } ?: box
      "on_tap" -> {
        val id = m.id
        val act = m.action
        if (id != null && act != null && contextMenuMod == null) {
          box.testTag(id).clickable(role = Role.Button) { activate(act) }
        } else if (id != null) {
          box.testTag(id)
        } else box
      }
      "animate" -> box.animateContentSize(animationSpec = modifierAnimSpec(m))
      "matched_id" -> m.id?.let { mid ->
        val key = "${m.group ?: "default"}:$mid"
        val tagged = box.testTag("matched:$key")
        val sharedScope = LocalDengSharedTransitionScope.current
        val animScope = LocalDengAnimatedVisibilityScope.current
        if (sharedScope != null && animScope != null) {
          with(sharedScope) {
            tagged.sharedElement(rememberSharedContentState(key = key), animatedVisibilityScope = animScope)
          }
        } else tagged
      } ?: box
      "draggable" -> {
        val id = m.id
        val dt = m.dragType
        val payload = m.payload
        if (id != null && dt != null && payload != null) {
          val wire = "dengui:$dt:$id:$payload"
          box.testTag(id).dragAndDropSource(
            transferData = { _ ->
              DragAndDropTransferData(ClipData.newPlainText("dengui", wire))
            },
          )
        } else box
      }
      "drop_target" -> {
        val id = m.id
        val accepts = m.accepts
        val dropAction = m.action
        if (id != null && accepts.isNotEmpty()) {
          val target = remember(id, accepts, dropAction) {
            object : DragAndDropTarget {
              override fun onDrop(event: DragAndDropEvent): Boolean {
                val clip = event.toAndroidDragEvent().clipData ?: return false
                if (clip.itemCount <= 0) return false
                val raw = clip.getItemAt(0)?.text?.toString() ?: return false
                if (!raw.startsWith("dengui:")) return false
                val rest = raw.removePrefix("dengui:")
                val first = rest.indexOf(':')
                if (first <= 0) return false
                val dt = rest.substring(0, first)
                val tail = rest.substring(first + 1)
                val second = tail.indexOf(':')
                if (second <= 0) return false
                val srcId = tail.substring(0, second)
                val payload = tail.substring(second + 1)
                if (dt !in accepts) return false
                if (dropAction != null) {
                  activate(dropAction)
                } else {
                  val value = JSONObject()
                    .put("drag_type", dt)
                    .put("payload", payload)
                    .apply { if (srcId.isNotEmpty()) put("source_id", srcId) }
                  activate(inputEventAction(id, "drop", value))
                }
                return true
              }
            }
          }
          box.testTag(id).dragAndDropTarget(
            shouldStartDragAndDrop = { event -> event.mimeTypes().contains(ClipDescription.MIMETYPE_TEXT_PLAIN) },
            target = target,
          )
        } else box
      }
      "host_bind" -> {
        if (m.bindings.isNotEmpty()) {
          val hostVars = LocalDengHostVars.current
          val interactionSource = remember { MutableInteractionSource() }
          val hovered by interactionSource.collectIsHoveredAsState()
          val pressed by interactionSource.collectIsPressedAsState()
          val focused by interactionSource.collectIsFocusedAsState()
          val needsFocused = remember(m.bindings) { m.bindings.any { it.source.kind == "interaction" && it.source.channel == "focused" } }
          val needsGeometry = remember(m.bindings) { m.bindings.any { it.source.kind == "geometry" } }
          val needsClock = remember(m.bindings) { m.bindings.any { it.source.kind == "clock" } }
          var widthPx by remember { mutableFloatStateOf(0f) }
          var heightPx by remember { mutableFloatStateOf(0f) }
          var minXPx by remember { mutableFloatStateOf(0f) }
          var minYPx by remember { mutableFloatStateOf(0f) }
          var elapsedSec by remember { mutableDoubleStateOf(0.0) }
          if (needsClock) {
            LaunchedEffect(m.bindings) {
              val start = withFrameNanos { it }
              while (true) {
                withFrameNanos { now -> elapsedSec = (now - start) / 1_000_000_000.0 }
              }
            }
          }
          var ox = 0f
          var oy = 0f
          var sc = 1f
          var rot = 0f
          var op = 1f
          var cr = 0f
          var br = 0f
          for (b in m.bindings) {
            val input = resolveDengHostVar(b.source, hovered, pressed, focused, widthPx, heightPx, minXPx, minYPx, elapsedSec, hostVars)
            val v = b.expr.eval(input).toFloat()
            when (b.target) {
              "offset_x" -> ox = v
              "offset_y" -> oy = v
              "scale" -> sc = v.coerceAtLeast(0.01f)
              "rotation" -> rot = v
              "opacity" -> op = v.coerceIn(0f, 1f)
              "corner_radius" -> cr = v.coerceAtLeast(0f)
              "blur_radius" -> br = v.coerceAtLeast(0f)
            }
          }
          var next = box.hoverable(interactionSource)
          if (needsFocused) next = next.focusable(interactionSource = interactionSource)
          if (needsGeometry) {
            next = next.onGloballyPositioned { coords ->
              val bounds = coords.boundsInWindow()
              widthPx = bounds.width
              heightPx = bounds.height
              minXPx = bounds.left
              minYPx = bounds.top
            }
          }
          if (ox != 0f || oy != 0f || sc != 1f || rot != 0f || op != 1f) {
            next = next.graphicsLayer {
              translationX = ox
              translationY = oy
              scaleX = sc
              scaleY = sc
              rotationZ = rot
              alpha = op
            }
          }
          if (cr > 0f) next = next.clip(RoundedCornerShape(cr.dp))
          if (br > 0f) next = next.blur(br.dp)
          next
        } else box
      }
      "effect" -> {
        val id = m.id
        if (id != null) {
          val info = DengShaderEffect(id = id, uniforms = m.uniforms, bindings = m.bindings)
          val hook = LocalDengShaderEffect.current
          val custom = hook?.invoke(info, box)
          when {
            custom != null -> custom
            DengAgslShaders.supports(id) -> box.dengBuiltInShaderEffect(info)
            else -> {
              val blurVal = m.uniforms.firstOrNull { it.name == "u_blur" && it.kind == "float" }?.value
              if (blurVal != null && blurVal > 0.0) box.blur(blurVal.toFloat().dp) else box
            }
          }
        } else box
      }
      "safe_area_inset" -> {
        var sides: WindowInsetsSides? = null
        fun addSide(s: WindowInsetsSides) { sides = sides?.plus(s) ?: s }
        if (m.safeTop == true) addSide(WindowInsetsSides.Top)
        if (m.safeTrailing == true) addSide(WindowInsetsSides.End)
        if (m.safeBottom == true) addSide(WindowInsetsSides.Bottom)
        if (m.safeLeading == true) addSide(WindowInsetsSides.Start)
        sides?.let { box.windowInsetsPadding(WindowInsets.safeDrawing.only(it)) } ?: box
      }
      "hover_style" -> {
        val interactionSource = remember { MutableInteractionSource() }
        val hovered by interactionSource.collectIsHoveredAsState()
        var next = box.hoverable(interactionSource)
        if (hovered) {
          m.paint?.let { next = next.background(it.color(night)) }
          if (m.factor != null || m.alpha != null) {
            next = next.graphicsLayer {
              m.factor?.let { f -> scaleX = f; scaleY = f }
              m.alpha?.let { a -> alpha = a }
            }
          }
        }
        next
      }
      "accessibility" -> {
        box.semantics {
          m.label?.let { contentDescription = it.resolve(resolve) }
          m.hint?.let { stateDescription = it.resolve(resolve) }
          when (m.role) {
            "button" -> role = Role.Button
            "image" -> role = Role.Image
            "header" -> heading()
            "summary" -> isTraversalGroup = true
          }
        }
      }
      else -> box
    }
  }
  if (contextMenuMod != null) {
    box = box.combinedClickable(
      onClick = { tapMod?.action?.let(activate) },
      onLongClick = { contextMenuOpen = true },
    )
  }
  if (swipeMod != null) {
    box = box.pointerInput(swipeMod) {
      detectHorizontalDragGestures(
        onHorizontalDrag = { _, dragAmount ->
          val minX = if (swipeMod.trailingActions.isNotEmpty()) -180f else 0f
          val maxX = if (swipeMod.leadingActions.isNotEmpty()) 180f else 0f
          swipeOffset = (swipeOffset + dragAmount).coerceIn(minX, maxX)
        },
        onDragEnd = {
          swipeOffset = when {
            swipeOffset > 48f && swipeMod.leadingActions.isNotEmpty() -> 120f
            swipeOffset < -48f && swipeMod.trailingActions.isNotEmpty() -> -120f
            else -> 0f
          }
        },
      )
    }
  }
  if (contextMenuMod != null || swipeMod != null) {
    Box {
      if (swipeMod != null && swipeOffset != 0f) {
        Row(
          modifier = Modifier.align(if (swipeOffset > 0f) Alignment.CenterStart else Alignment.CenterEnd).padding(horizontal = 6.dp),
          horizontalArrangement = Arrangement.spacedBy(6.dp),
        ) {
          val activeButtons = if (swipeOffset > 0f) swipeMod.leadingActions else swipeMod.trailingActions
          activeButtons.forEach { btn ->
            Button(
              onClick = { swipeOffset = 0f; activate(btn.action) },
              enabled = !btn.disabled,
              colors = if (btn.role == DengUiButtonRole.Destructive) {
                ButtonDefaults.buttonColors(containerColor = MaterialTheme.colorScheme.error, contentColor = MaterialTheme.colorScheme.onError)
              } else {
                ButtonDefaults.buttonColors()
              },
              modifier = Modifier.testTag(btn.id),
            ) {
              Text(btn.label.resolve(resolve))
            }
          }
        }
      }
      NodeContent(n, if (swipeOffset != 0f) box.graphicsLayer { translationX = swipeOffset } else box, night)
      if (contextMenuMod != null) {
        DropdownMenu(expanded = contextMenuOpen, onDismissRequest = { contextMenuOpen = false }) {
          contextMenuMod.actions.forEach { btn ->
            DropdownMenuItem(
              text = { Text(btn.label.resolve(resolve)) },
              enabled = !btn.disabled,
              onClick = { contextMenuOpen = false; activate(btn.action) },
              modifier = Modifier.testTag(btn.id),
            )
          }
        }
      }
    }
  } else {
    NodeContent(n, box, night)
  }
}

@Composable
@OptIn(androidx.compose.material3.ExperimentalMaterial3Api::class)
private fun NodeScope.NodeContent(n: DengNode, initialBox: Modifier, night: Boolean) {
  var box = initialBox
  when (n.kind) {
    "text" -> {
      val t = requireNotNull(n.typography)
      if (t.heading > 0) box = box.semantics { heading() }
      val rowItem = items.getOrNull(n.slot) as? DengUiItem.Row
      if (n.caption == null && rowItem != null) {
        NodeSlotText(rowItem.id, rowItem.title, resolve, t, night, box)
      } else {
        val textBrush = t.gradient?.toBrush(night)
        if (textBrush != null) {
          Text(label(n), box, color = Color.Unspecified,
            style = LocalTextStyle.current.copy(brush = textBrush),
            fontSize = t.size.sp, fontWeight = FontWeight(t.weight),
            lineHeight = (t.size * t.line).sp, letterSpacing = t.tracking.sp)
        } else {
          Text(label(n), box, color = t.color?.color(night) ?: Color.Unspecified,
            fontSize = t.size.sp, fontWeight = FontWeight(t.weight),
            lineHeight = (t.size * t.line).sp, letterSpacing = t.tracking.sp)
        }
      }
    }
    "image" -> LocalImage(requireNotNull(n.image), night, label(n), box)
    "custom" -> {
      val spec = requireNotNull(n.custom)
      val fallback = label(n)
      val info = DengCustomSlot(spec.id, spec.slice, spec.ratio, fallback)
      val customContent = LocalDengCustomSlot.current?.invoke(info)
      val slotModifier = if (spec.ratio > 0f) box.fillMaxWidth().aspectRatio(spec.ratio) else box.fillMaxWidth()
      if (customContent != null) {
        Box(slotModifier) { customContent() }
      } else {
        Box(
          slotModifier
            .defaultMinSize(minHeight = 48.dp)
            .background(MaterialTheme.colorScheme.surfaceVariant.copy(alpha = 0.45f))
            .padding(12.dp),
          contentAlignment = Alignment.Center,
        ) {
          Text(fallback, color = MaterialTheme.colorScheme.onSurfaceVariant, style = MaterialTheme.typography.bodySmall)
        }
      }
    }
    "item" -> if (n.control == null) Box(box) { render(n.slot) }
              else StyledItem(n, box, n.control)
    "spacer" -> Spacer(box)
    "overlay" -> Box(box, contentAlignment = when (n.align) {
      "start" -> Alignment.TopStart
      "end" -> Alignment.BottomEnd
      else -> Alignment.Center
    }) {
      n.children.forEach { Node(it) }
    }
    "wrap" -> FlowRow(
      modifier = box,
      horizontalArrangement = Arrangement.spacedBy(n.gap.dp),
      verticalArrangement = Arrangement.spacedBy(n.runGap.dp),
      itemVerticalAlignment = when (n.align) {
        "center" -> Alignment.CenterVertically
        "end" -> Alignment.Bottom
        else -> Alignment.Top
      },
    ) {
      n.children.forEach { Node(it) }
    }
    "pager" -> {
      val spec = requireNotNull(n.pager)
      key(spec.id) {
        val state = rememberPagerState(initialPage = spec.selected) { n.children.size }
        val latest by rememberUpdatedState(spec)
        val dispatch by rememberUpdatedState(activate)
        LaunchedEffect(spec.selected, n.children.size) {
          if (state.settledPage != spec.selected) state.scrollToPage(spec.selected)
          snapshotFlow { state.settledPage }.collect { page ->
            if (page != latest.selected) latest.actions.getOrNull(page)?.let(dispatch)
          }
        }
        HorizontalPager(state, modifier = box.viewportBound(false).fillMaxWidth().testTag(spec.id),
          beyondViewportPageCount = minOf(1, n.children.lastIndex)) { index ->
          Box(Modifier.fillMaxSize()) { Node(n.children[index], Modifier.fillMaxWidth()) }
        }
      }
    }
    "refresh" -> {
      val spec = requireNotNull(n.refresh)
      key(spec.id) {
        PullToRefreshBox(
          isRefreshing = spec.refreshing,
          onRefresh = { if (!spec.refreshing) activate(spec.action) },
          modifier = box.fillMaxWidth().testTag(spec.id).nestedScroll(RefreshBoundary),
        ) {
          val child = n.children.single()
          if (child.kind == "scroll" && child.axis == "vertical") {
            Node(child, Modifier.fillMaxSize())
          } else {
            Box(Modifier.fillMaxSize().verticalScroll(rememberScrollState())) {
              Node(child, Modifier.fillMaxWidth())
            }
          }
        }
      }
    }
    "scroll" -> {
      val child = n.children.first()
      val scrollBox = if (n.snap != null) box.testTag("scroll:snap:${n.snap}") else box
      if (n.axis == "vertical") {
        Box(scrollBox.viewportBound(true).verticalScroll(rememberScrollState())) { Node(child) }
      } else {
        Box(scrollBox.viewportBound(false).horizontalScroll(rememberScrollState())) { Node(child) }
      }
    }
    "column" -> NodeColumn(n, n.align, box)
    // A nested row with no growing children uses its intrinsic width.
    // This leaves room for siblings such as a trailing theme control.
    "row" -> BoxWithConstraints(box) {
      if (maxWidth < n.below.dp * LocalDensity.current.fontScale.coerceAtLeast(1f)) {
        NodeColumn(n, "stretch", Modifier.fillMaxWidth())
      } else {
        Row(horizontalArrangement = Arrangement.spacedBy(n.gap.dp),
          verticalAlignment = when (n.align) {
            "center" -> Alignment.CenterVertically
            "end" -> Alignment.Bottom
            else -> Alignment.Top
          }) {
          n.children.forEach { child ->
            val cell = if (child.weight > 0) Modifier.weight(child.weight.toFloat()) else Modifier
            Node(child, cell)
          }
        }
      }
    }
  }
}

// A same-axis scroll ancestor measures children with an infinite maximum.
// Keep explicit sizes and use the window only when there is no finite limit.
@Composable
private fun Modifier.viewportBound(vertical: Boolean): Modifier {
  val window = LocalWindowInfo.current
  return layout { measurable, constraints ->
    val bounds = when {
      vertical && !constraints.hasBoundedHeight ->
        constraints.copy(maxHeight = max(constraints.minHeight, window.containerSize.height))
      !vertical && !constraints.hasBoundedWidth ->
        constraints.copy(maxWidth = max(constraints.minWidth, window.containerSize.width))
      else -> constraints
    }
    val child = measurable.measure(bounds)
    layout(child.width, child.height) { child.place(0, 0) }
  }
}

// The inner pull modifier has already consumed its portion. In particular,
// a busy refresh box must not start a second refresh on the enclosing page.
internal object RefreshBoundary : NestedScrollConnection {
  override fun onPostScroll(consumed: Offset, available: Offset, source: NestedScrollSource) =
    Offset(0f, available.y.coerceAtLeast(0f))
}

@Composable
private fun NodeSlotText(
  slotId: String,
  fallback: DengUiText,
  resolve: (String, Map<String, String>) -> String,
  t: DengNode.Typography,
  night: Boolean,
  modifier: Modifier,
) {
  val slots = LocalDengSlots.current
  val active = slots?.cell(slotId)?.title ?: fallback
  val textBrush = t.gradient?.toBrush(night)
  if (textBrush != null) {
    Text(
      active.resolve(resolve),
      modifier,
      color = Color.Unspecified,
      style = LocalTextStyle.current.copy(brush = textBrush),
      fontSize = t.size.sp,
      fontWeight = FontWeight(t.weight),
      lineHeight = (t.size * t.line).sp,
      letterSpacing = t.tracking.sp,
    )
  } else {
    Text(
      active.resolve(resolve),
      modifier,
      color = t.color?.color(night) ?: Color.Unspecified,
      fontSize = t.size.sp,
      fontWeight = FontWeight(t.weight),
      lineHeight = (t.size * t.line).sp,
      letterSpacing = t.tracking.sp,
    )
  }
}

@Composable
private fun NodeScope.NodeColumn(n: DengNode, align: String, modifier: Modifier) {
  Column(modifier, verticalArrangement = Arrangement.spacedBy(n.gap.dp), horizontalAlignment = when (align) {
    "center" -> Alignment.CenterHorizontally
    "end" -> Alignment.End
    else -> Alignment.Start
  }) {
    n.children.forEach { child ->
      var cell: Modifier = if (align == "stretch" && !child.hasExplicitWidth()) Modifier.fillMaxWidth() else Modifier
      if (child.weight > 0) cell = cell.weight(child.weight.toFloat())
      Node(child, cell)
    }
  }
}

@Composable
private fun NodeScope.StyledItem(n: DengNode, box: Modifier, appearance: DengNode.Control) {
  val item = items[n.slot]
  if (item is DengUiItem.Picker) {
    val group = box.selectableGroup().testTag(item.id).semantics { contentDescription = item.title.resolve(resolve) }
    val option = @Composable { i: Int, cell: Modifier ->
      val choice = item.options[i]
      key(choice.value) {
        Target(n, i, cell, appearance.style, item.id + ":" + choice.value,
          choice.label.resolve(resolve), choice.action, Role.RadioButton, choice.value == item.selected)
      }
    }
    if (appearance.vertical) {
      Column(group, verticalArrangement = Arrangement.spacedBy(n.gap.dp)) {
        item.options.indices.forEach { option(it, Modifier.fillMaxWidth()) }
      }
    } else {
      Row(group, horizontalArrangement = Arrangement.spacedBy(n.gap.dp)) {
        item.options.indices.forEach { option(it, Modifier.weight(1f)) }
      }
    }
  } else if (item is DengUiItem.Toggle) {
    Target(n, 0, box, appearance.style, item.id, item.title.resolve(resolve),
      item.action, Role.Switch, item.checked)
  } else if (item is DengUiItem.Row) {
    if (item.action != null) {
      Target(n, 0, box, appearance.style, item.id, item.title.resolve(resolve),
        item.action, Role.Button, false, item.disabled, item.tone == DengUiTone.Destructive)
    } else {
      Box(box.testTag(item.id).semantics { contentDescription = item.title.resolve(resolve) }) {
        n.children.firstOrNull()?.let { Node(it) } ?: Text(item.title.resolve(resolve))
      }
    }
  } else if (item is DengUiItem.Menu) {
    var expanded by remember(item.id) { mutableStateOf(false) }
    Box(box) {
      Box(
        modifier = Modifier
          .testTag(item.id)
          .semantics { contentDescription = item.title.resolve(resolve) }
          .clickable(enabled = !item.disabled, role = Role.Button) { expanded = true },
      ) {
        n.children.firstOrNull()?.let { Node(it) } ?: Text(item.title.resolve(resolve))
      }
      DropdownMenu(expanded = expanded, onDismissRequest = { expanded = false }) {
        item.actions.forEach { btn ->
          DropdownMenuItem(
            text = { Text(btn.label.resolve(resolve)) },
            enabled = !btn.disabled,
            onClick = { expanded = false; activate(btn.action) },
          )
        }
      }
    }
  } else if (item is DengUiItem.Button) {
    val b = item.button
    if (b.look != null && navigation?.destinations?.contains(b.id) != true) {
      DengSemanticButtonRow(b, resolve, activate, box,
        customLabel = n.children.firstOrNull()?.let { label -> @Composable { Node(label) } })
      return
    }
    val role = if (navigation?.destinations?.contains(b.id) == true) Role.Tab else Role.Button
    Target(n, 0, box, appearance.style, b.id, b.label.resolve(resolve), b.action,
      role, b.id == navigation?.selected, b.disabled, b.role == DengUiButtonRole.Destructive)
  }
}

@Composable
private fun NodeScope.Target(
  n: DengNode, index: Int, modifier: Modifier, style: String, id: String,
  title: String, action: DengUiAction, role: Role, selected: Boolean,
  disabled: Boolean = false, destructive: Boolean = false,
) {
  val colors = MaterialTheme.colorScheme
  val filled = style == "filled" && (role == Role.Button || selected)
  val accent = if (destructive) colors.error else colors.primary
  val ink = when {
    disabled -> colors.onSurface.copy(alpha = .38f)
    filled -> if (destructive) colors.onError else colors.onPrimary
    else -> accent
  }
  val shape = RoundedCornerShape(12.dp)
  var target = modifier.testTag(id).clip(shape)
    .background(when {
      disabled && filled -> colors.onSurface.copy(alpha = .12f)
      filled -> accent
      selected -> colors.secondaryContainer
      style == "filled" -> colors.surfaceVariant
      else -> Color.Transparent
    })
  if (style == "outlined") target = target.border(1.dp, ink, shape)
  target = target.semantics { contentDescription = title }
  target = when (role) {
    Role.Switch -> target.toggleable(selected, role = role) { activate(action) }
    Role.Tab -> target.selectable(selected, enabled = !disabled, role = role) { activate(action) }
    Role.RadioButton -> target.selectable(selected, role = role) { if (!selected) activate(action) }
    else -> target.clickable(enabled = !disabled, role = role) { activate(action) }
  }
  Box(target.defaultMinSize(48.dp, 48.dp).padding(horizontal = 12.dp, vertical = 6.dp),
      contentAlignment = Alignment.Center) {
    CompositionLocalProvider(LocalContentColor provides ink) {
      Box(Modifier.clearAndSetSemantics {}) {
        val label = n.children.getOrNull(index)
        if (label == null) Text(if (selected) "✓ $title" else title)
        else Node(label)
      }
    }
  }
}
