package ai.dengui.android

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.gestures.detectDragGestures
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Add
import androidx.compose.material.icons.rounded.Check
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material.icons.rounded.Favorite
import androidx.compose.material.icons.rounded.FavoriteBorder
import androidx.compose.material.icons.rounded.Home
import androidx.compose.material.icons.rounded.MusicNote
import androidx.compose.material.icons.rounded.Pause
import androidx.compose.material.icons.rounded.PlayArrow
import androidx.compose.material.icons.rounded.QueueMusic
import androidx.compose.material.icons.rounded.Repeat
import androidx.compose.material.icons.rounded.RepeatOne
import androidx.compose.material.icons.rounded.Search
import androidx.compose.material.icons.rounded.Settings
import androidx.compose.material.icons.rounded.Shuffle
import androidx.compose.material.icons.rounded.SkipNext
import androidx.compose.material.icons.rounded.SkipPrevious
import androidx.compose.material.icons.rounded.Star
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.LocalContentColor
import androidx.compose.material3.Slider
import androidx.compose.material3.SliderDefaults
import androidx.compose.material3.Text
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.MutableState
import androidx.compose.runtime.State
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.boundsInRoot
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import androidx.compose.ui.zIndex
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.TransformOrigin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.semantics.testTag
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.input.VisualTransformation
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import android.graphics.BitmapFactory
import android.os.Handler
import android.os.Looper
import android.util.LruCache
import androidx.compose.foundation.Image
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.WindowInsetsSides
import androidx.compose.foundation.layout.only
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardType
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import okhttp3.OkHttpClient
import okhttp3.Request
import org.json.JSONArray
import org.json.JSONObject
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.ConcurrentLinkedQueue
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicBoolean
import kotlin.math.cos
import kotlin.math.exp
import kotlin.math.sin
import kotlin.math.sqrt

data class DengV3SpringConfig(
  val stiffness: Double = 320.0,
  val damping: Double = 28.0,
  val mass: Double = 1.0,
) {
  /**
   * Closed-form damped harmonic oscillator matching MoonBit `SpringConfig::evaluate`.
   */
  fun evaluate(from: Double, to: Double, elapsedSec: Double): Double {
    if (elapsedSec <= 0.0) return from
    val x0 = from - to
    if (x0 == 0.0) return to
    val safeStiffness = if (stiffness > 0.0) stiffness else 320.0
    val safeDamping = if (damping >= 0.0) damping else 28.0
    val safeMass = if (mass > 0.0) mass else 1.0
    val omega0 = sqrt(safeStiffness / safeMass)
    val zeta = safeDamping / (2.0 * sqrt(safeStiffness * safeMass))
    val displacement = when {
      zeta < 1.0 -> {
        val omegaD = omega0 * sqrt(1.0 - zeta * zeta)
        val decay = exp(-zeta * omega0 * elapsedSec)
        x0 * decay * (cos(omegaD * elapsedSec) + (zeta * omega0 / omegaD) * sin(omegaD * elapsedSec))
      }
      zeta == 1.0 -> {
        val decay = exp(-omega0 * elapsedSec)
        x0 * decay * (1.0 + omega0 * elapsedSec)
      }
      else -> {
        val root = sqrt(zeta * zeta - 1.0)
        val r1 = -omega0 * (zeta - root)
        val r2 = -omega0 * (zeta + root)
        val c2 = (r1 * x0) / (r1 - r2)
        val c1 = x0 - c2
        c1 * exp(r1 * elapsedSec) + c2 * exp(r2 * elapsedSec)
      }
    }
    return to + displacement
  }

  companion object {
    fun fromJson(obj: JSONObject): DengV3SpringConfig = DengV3SpringConfig(
      stiffness = obj.optDouble("stiffness", 320.0),
      damping = obj.optDouble("damping", 28.0),
      mass = obj.optDouble("mass", 1.0),
    )
  }
}

data class DengV3Semantics(
  val role: DengV3SemanticRole = DengV3SemanticRole.None,
  val label: String? = null,
  val hint: String? = null,
  val value: String? = null,
  val liveRegion: DengV3LiveRegion = DengV3LiveRegion.Off,
  val disabled: Boolean = false,
) {
  companion object {
    fun fromJson(obj: JSONObject): DengV3Semantics = DengV3Semantics(
      role = DengV3SemanticRole.fromWire(obj.optString("role", "none")),
      label = if (obj.has("label") && !obj.isNull("label")) obj.getString("label") else null,
      hint = if (obj.has("hint") && !obj.isNull("hint")) obj.getString("hint") else null,
      value = if (obj.has("value") && !obj.isNull("value")) obj.getString("value") else null,
      liveRegion = DengV3LiveRegion.fromWire(obj.optString("live_region", "off")),
      disabled = obj.optBoolean("disabled", false),
    )
  }
}

data class DengV3ContextMenuItem(
  val label: String,
  val action: String,
  val destructive: Boolean = false,
) {
  companion object {
    fun fromJson(obj: JSONObject): DengV3ContextMenuItem = DengV3ContextMenuItem(
      label = obj.getString("label"),
      action = obj.getString("action"),
      destructive = obj.optBoolean("destructive", false),
    )
  }
}

sealed interface DengV3Modifier {
  data class Padding(val top: Double, val right: Double, val bottom: Double, val left: Double) : DengV3Modifier
  data class Gap(val value: Double) : DengV3Modifier
  data class AlignItems(val value: DengV3Align) : DengV3Modifier
  data class JustifyContent(val value: DengV3Justify) : DengV3Modifier
  data class Width(val value: Double) : DengV3Modifier
  data class Height(val value: Double) : DengV3Modifier
  data class MinWidth(val value: Double) : DengV3Modifier
  data class MaxWidth(val value: Double) : DengV3Modifier
  data class Flex(val value: Double) : DengV3Modifier
  data class Background(val color: String) : DengV3Modifier
  data class Foreground(val color: String) : DengV3Modifier
  data class CornerRadius(val value: Double) : DengV3Modifier
  data class Opacity(val value: Double) : DengV3Modifier
  data class FontSize(val value: Double) : DengV3Modifier
  data class FontWeightMod(val value: DengV3FontWeight) : DengV3Modifier
  data class MaxLines(val value: Int) : DengV3Modifier
  data class TextAlignMod(val value: DengV3TextAlign) : DengV3Modifier
  data class LineHeight(val value: Double) : DengV3Modifier
  data class Border(val width: Double, val color: String) : DengV3Modifier
  data class Spring(val prop: DengV3SpringProp, val target: Double, val config: DengV3SpringConfig) : DengV3Modifier
  data class A11y(val semantics: DengV3Semantics) : DengV3Modifier
  data class TestId(val id: String) : DengV3Modifier
  data class Gradient(val angle: Double, val colors: List<String>) : DengV3Modifier
  data class Material(val value: DengV3MaterialStyle) : DengV3Modifier
  data class Shadow(val elevation: Int) : DengV3Modifier
  data object ClipCircle : DengV3Modifier
  data object ClipBounds : DengV3Modifier
  data class AspectRatio(val value: Double) : DengV3Modifier
  data class ImageFit(val value: DengV3ImageFit) : DengV3Modifier
  data class SafeAreaInset(val top: Boolean, val right: Boolean, val bottom: Boolean, val left: Boolean) : DengV3Modifier
  data class OnTap(val action: String) : DengV3Modifier
  data class HoverStyle(val background: String?, val scale: Double?, val opacity: Double?, val rotate: Double?) : DengV3Modifier
  data class PressStyle(val scale: Double?, val opacity: Double?, val rotate: Double?) : DengV3Modifier
  data class Rotate(val degrees: Double) : DengV3Modifier
  data class Presentation(val style: DengV3ModalStyle, val anchorId: String?) : DengV3Modifier
  data class MatchedId(val id: String) : DengV3Modifier
  data class ContextMenu(val items: List<DengV3ContextMenuItem>) : DengV3Modifier
  data class Draggable(val payload: String) : DengV3Modifier
  data class DropTarget(val action: String) : DengV3Modifier

  companion object {
    fun fromJson(obj: JSONObject): DengV3Modifier = when (val kind = obj.getString("kind")) {
      "padding" -> Padding(obj.getDouble("top"), obj.getDouble("right"), obj.getDouble("bottom"), obj.getDouble("left"))
      "gap" -> Gap(obj.getDouble("value"))
      "align_items" -> AlignItems(DengV3Align.fromWire(obj.getString("value")))
      "justify_content" -> JustifyContent(DengV3Justify.fromWire(obj.getString("value")))
      "width" -> Width(obj.getDouble("value"))
      "height" -> Height(obj.getDouble("value"))
      "min_width" -> MinWidth(obj.getDouble("value"))
      "max_width" -> MaxWidth(obj.getDouble("value"))
      "flex" -> Flex(obj.getDouble("value"))
      "background" -> Background(obj.getString("color"))
      "foreground" -> Foreground(obj.getString("color"))
      "corner_radius" -> CornerRadius(obj.getDouble("value"))
      "opacity" -> Opacity(obj.getDouble("value"))
      "font_size" -> FontSize(obj.getDouble("value"))
      "font_weight" -> FontWeightMod(DengV3FontWeight.fromWire(obj.getString("value")))
      "max_lines" -> MaxLines(obj.getDouble("value").toInt())
      "text_align" -> TextAlignMod(DengV3TextAlign.fromWire(obj.getString("value")))
      "line_height" -> LineHeight(obj.getDouble("value"))
      "border" -> Border(obj.getDouble("width"), obj.getString("color"))
      "spring" -> Spring(
        prop = DengV3SpringProp.fromWire(obj.getString("prop")),
        target = obj.getDouble("target"),
        config = DengV3SpringConfig.fromJson(obj.getJSONObject("config")),
      )
      "a11y" -> A11y(DengV3Semantics.fromJson(obj.getJSONObject("semantics")))
      "test_id" -> TestId(obj.getString("id"))
      "gradient" -> {
        val arr = obj.getJSONArray("colors")
        val colors = List(arr.length()) { idx -> arr.getString(idx) }
        Gradient(obj.optDouble("angle", 135.0), colors)
      }
      "material" -> Material(DengV3MaterialStyle.fromWire(obj.getString("value")))
      "shadow" -> Shadow(obj.getInt("elevation"))
      "clip_circle" -> ClipCircle
      "clip_bounds" -> ClipBounds
      "aspect_ratio" -> AspectRatio(obj.getDouble("value"))
      "image_fit" -> ImageFit(DengV3ImageFit.fromWire(obj.getString("value")))
      "safe_area_inset" -> SafeAreaInset(
        top = obj.optBoolean("top", false),
        right = obj.optBoolean("right", false),
        bottom = obj.optBoolean("bottom", false),
        left = obj.optBoolean("left", false),
      )
      "on_tap" -> OnTap(obj.getString("action"))
      "hover_style" -> HoverStyle(
        background = if (obj.has("background") && !obj.isNull("background")) obj.getString("background") else null,
        scale = if (obj.has("scale") && !obj.isNull("scale")) obj.getDouble("scale") else null,
        opacity = if (obj.has("opacity") && !obj.isNull("opacity")) obj.getDouble("opacity") else null,
        rotate = if (obj.has("rotate") && !obj.isNull("rotate")) obj.getDouble("rotate") else null,
      )
      "press_style" -> PressStyle(
        scale = if (obj.has("scale") && !obj.isNull("scale")) obj.getDouble("scale") else null,
        opacity = if (obj.has("opacity") && !obj.isNull("opacity")) obj.getDouble("opacity") else null,
        rotate = if (obj.has("rotate") && !obj.isNull("rotate")) obj.getDouble("rotate") else null,
      )
      "rotate" -> Rotate(obj.getDouble("degrees"))
      "presentation" -> Presentation(
        style = DengV3ModalStyle.fromWire(obj.optString("style", "center")),
        anchorId = if (obj.has("anchor_id") && !obj.isNull("anchor_id")) obj.getString("anchor_id") else null,
      )
      "matched_id" -> MatchedId(obj.getString("id"))
      "context_menu" -> {
        val arr = obj.optJSONArray("items")
        val items = if (arr == null) emptyList() else List(arr.length()) { idx ->
          DengV3ContextMenuItem.fromJson(arr.getJSONObject(idx))
        }
        ContextMenu(items)
      }
      "draggable" -> Draggable(obj.getString("payload"))
      "drop_target" -> DropTarget(obj.getString("action"))
      else -> throw IllegalArgumentException("Unknown Wire v3 modifier: $kind")
    }

    fun listFromJson(arr: JSONArray?): List<DengV3Modifier> {
      if (arr == null) return emptyList()
      return List(arr.length()) { idx -> fromJson(arr.getJSONObject(idx)) }
    }
  }
}

sealed interface DengV3NodeSpec {
  data object Column : DengV3NodeSpec
  data object Row : DengV3NodeSpec
  data object Overlay : DengV3NodeSpec
  data object Wrap : DengV3NodeSpec
  data class Text(val text: String) : DengV3NodeSpec
  data class Button(val label: String, val action: String, val disabled: Boolean) : DengV3NodeSpec
  data class Input(
    val value: String,
    val placeholder: String,
    val action: String,
    val inputKind: DengV3InputKind,
    val disabled: Boolean,
    val onSubmit: String = "",
  ) : DengV3NodeSpec
  data class Scroll(val horizontal: Boolean) : DengV3NodeSpec
  data class VirtualList(val horizontal: Boolean, val itemExtent: Double, val overscan: Int) : DengV3NodeSpec
  data class Image(val src: String, val alt: String) : DengV3NodeSpec
  data class Path(val d: String, val color: String, val strokeWidth: Double) : DengV3NodeSpec
  data class Modal(val open: Boolean, val onDismiss: String) : DengV3NodeSpec
  data class CustomSlot(val slotKind: String, val sliceKey: String) : DengV3NodeSpec
  data class Slider(val value: Double, val min: Double, val max: Double, val action: String, val disabled: Boolean) : DengV3NodeSpec

  companion object {
    fun fromJson(obj: JSONObject): DengV3NodeSpec = when (val kind = obj.getString("kind")) {
      "column" -> Column
      "row" -> Row
      "overlay" -> Overlay
      "wrap" -> Wrap
      "text" -> Text(obj.optString("text", ""))
      "button" -> Button(
        label = obj.optString("label", ""),
        action = obj.getString("action"),
        disabled = obj.optBoolean("disabled", false),
      )
      "input" -> Input(
        value = obj.optString("value", ""),
        placeholder = obj.optString("placeholder", ""),
        action = obj.getString("action"),
        inputKind = DengV3InputKind.fromWire(obj.optString("input_kind", "plain")),
        disabled = obj.optBoolean("disabled", false),
        onSubmit = obj.optString("on_submit", ""),
      )
      "scroll" -> Scroll(obj.optBoolean("horizontal", false))
      "virtual_list" -> VirtualList(
        horizontal = obj.optBoolean("horizontal", false),
        itemExtent = obj.optDouble("item_extent", 48.0),
        overscan = obj.optInt("overscan", 4),
      )
      "image" -> Image(obj.optString("src", ""), obj.optString("alt", ""))
      "path" -> Path(
        d = obj.optString("d", ""),
        color = obj.optString("color", "currentColor"),
        strokeWidth = obj.optDouble("stroke_width", 1.5),
      )
      "modal" -> Modal(obj.optBoolean("open", false), obj.optString("on_dismiss", ""))
      "custom_slot" -> CustomSlot(obj.getString("slot_kind"), obj.getString("slice_key"))
      "slider" -> Slider(
        value = obj.optDouble("value", 0.0),
        min = obj.optDouble("min", 0.0),
        max = obj.optDouble("max", 1.0),
        action = obj.getString("action"),
        disabled = obj.optBoolean("disabled", false),
      )
      else -> throw IllegalArgumentException("Unknown Wire v3 primitive: $kind")
    }
  }
}

data class DengV3SnapshotNode(
  val spec: DengV3NodeSpec,
  val modifiers: List<DengV3Modifier>,
  val children: List<DengV3SnapshotNode>,
) {
  companion object {
    fun fromJson(obj: JSONObject): DengV3SnapshotNode {
      val childrenArr = obj.optJSONArray("children")
      val kids = if (childrenArr == null) emptyList() else List(childrenArr.length()) { idx ->
        fromJson(childrenArr.getJSONObject(idx))
      }
      return DengV3SnapshotNode(
        spec = DengV3NodeSpec.fromJson(obj.getJSONObject("spec")),
        modifiers = DengV3Modifier.listFromJson(obj.optJSONArray("modifiers")),
        children = kids,
      )
    }
  }
}

sealed interface DengV3TreeOp {
  data class Mount(
    val id: Int,
    val parent: Int,
    val index: Int,
    val spec: DengV3NodeSpec,
    val modifiers: List<DengV3Modifier>,
  ) : DengV3TreeOp
  data class UpdateProps(
    val id: Int,
    val spec: DengV3NodeSpec,
    val modifiers: List<DengV3Modifier>,
  ) : DengV3TreeOp
  data class Move(val id: Int, val parent: Int, val index: Int) : DengV3TreeOp
  data class Remove(val id: Int) : DengV3TreeOp
  data class Reset(val root: DengV3SnapshotNode) : DengV3TreeOp

  companion object {
    fun fromJson(obj: JSONObject): DengV3TreeOp = when (val op = obj.getString("op")) {
      "mount" -> Mount(
        id = obj.getInt("id"),
        parent = obj.getInt("parent"),
        index = obj.getInt("index"),
        spec = DengV3NodeSpec.fromJson(obj.getJSONObject("spec")),
        modifiers = DengV3Modifier.listFromJson(obj.optJSONArray("modifiers")),
      )
      "update_props" -> UpdateProps(
        id = obj.getInt("id"),
        spec = DengV3NodeSpec.fromJson(obj.getJSONObject("spec")),
        modifiers = DengV3Modifier.listFromJson(obj.optJSONArray("modifiers")),
      )
      "move" -> Move(
        id = obj.getInt("id"),
        parent = obj.getInt("parent"),
        index = obj.getInt("index"),
      )
      "remove" -> Remove(obj.getInt("id"))
      "reset" -> Reset(DengV3SnapshotNode.fromJson(obj.getJSONObject("root")))
      else -> throw IllegalArgumentException("Unknown Wire v3 op: $op")
    }
  }
}

data class DengV3WireMessage(
  val version: Int,
  val rev: Int,
  val ops: List<DengV3TreeOp>,
) {
  companion object {
    fun fromJson(obj: JSONObject): DengV3WireMessage {
      val opsArr = obj.getJSONArray("ops")
      return DengV3WireMessage(
        version = obj.getInt("version"),
        rev = obj.getInt("rev"),
        ops = List(opsArr.length()) { idx -> DengV3TreeOp.fromJson(opsArr.getJSONObject(idx)) },
      )
    }
  }
}

data class DengV3NodeRecord(
  val id: Int,
  val parent: Int?,
  val children: List<Int>,
  val spec: DengV3NodeSpec,
  val modifiers: List<DengV3Modifier>,
)

class DengPrimitiveTreeStore {
  var rev: Int by mutableIntStateOf(0)
    private set

  var nodes: Map<Int, DengV3NodeRecord> by mutableStateOf(
    mapOf(0 to DengV3NodeRecord(0, null, emptyList(), DengV3NodeSpec.Column, emptyList()))
  )
    private set

  var slices: Map<String, JSONObject> by mutableStateOf(emptyMap())
    private set

  var lastHeroTransitionIds: Set<String> = emptySet()
    private set

  private val nodeStates = HashMap<Int, MutableState<DengV3NodeRecord?>>()

  val nodeCount: Int
    get() = (nodes.size - 1).coerceAtLeast(0)

  internal fun nodeState(id: Int): State<DengV3NodeRecord?> {
    return nodeStates.getOrPut(id) { mutableStateOf(nodes[id]) }
  }

  fun children(id: Int = 0): List<Int> = nodes[id]?.children ?: emptyList()

  fun node(id: Int): DengV3NodeRecord? = nodes[id]

  fun slice(key: String): JSONObject? = slices[key]

  fun applyJson(obj: JSONObject) {
    apply(DengV3WireMessage.fromJson(obj))
    val rawSlices = obj.optJSONObject("slices") ?: return
    val nextSlices = HashMap(slices)
    var changed = false
    val keys = rawSlices.keys()
    while (keys.hasNext()) {
      val key = keys.next()
      val value = rawSlices.optJSONObject(key) ?: continue
      val prev = nextSlices[key]
      if (prev == null || prev.toString() != value.toString()) {
        nextSlices[key] = value
        changed = true
      }
    }
    if (changed) {
      slices = nextSlices.toMap()
    }
  }

  private fun matchedIdOf(record: DengV3NodeRecord): String? {
    for (mod in record.modifiers) {
      if (mod is DengV3Modifier.MatchedId && mod.id.isNotEmpty()) return mod.id
    }
    return null
  }

  fun apply(message: DengV3WireMessage) {
    require(message.version == DengWireV3Protocol.VERSION) {
      "Unsupported Wire v3 version: ${message.version}"
    }
    require(message.rev > rev) {
      "Stale or duplicate rev: ${message.rev} <= $rev"
    }
    val oldNodes = nodes
    val shadow = HashMap(oldNodes)
    for (op in message.ops) {
      applyOp(op, shadow)
    }
    val nextNodes = shadow.toMap()
    val newlyMountedMatchedIds = HashSet<String>()
    for ((id, rec) in nextNodes) {
      if (id != 0 && !oldNodes.containsKey(id)) {
        matchedIdOf(rec)?.let { newlyMountedMatchedIds.add(it) }
      }
    }
    val heroIds = HashSet<String>()
    if (newlyMountedMatchedIds.isNotEmpty()) {
      for ((id, rec) in oldNodes) {
        if (id != 0) {
          val mid = matchedIdOf(rec)
          if (mid != null && newlyMountedMatchedIds.contains(mid)) {
            heroIds.add(mid)
          }
        }
      }
    }
    lastHeroTransitionIds = heroIds
    nodes = nextNodes
    rev = message.rev
    // Localized per-node recomposition: only mutate states whose record actually changed.
    val iterator = nodeStates.entries.iterator()
    while (iterator.hasNext()) {
      val (id, state) = iterator.next()
      val next = nextNodes[id]
      if (oldNodes[id] != next) {
        state.value = next
      }
      if (next == null && id != 0) {
        iterator.remove()
      }
    }
  }

  private fun applyOp(op: DengV3TreeOp, map: MutableMap<Int, DengV3NodeRecord>) {
    when (op) {
      is DengV3TreeOp.Mount -> {
        require(op.id > 0) { "Node id 0 is reserved for root" }
        require(!map.containsKey(op.id)) { "Duplicate node id: ${op.id}" }
        val parent = map[op.parent] ?: throw IllegalArgumentException("Unknown parent: ${op.parent}")
        require(op.index in 0..parent.children.size) { "Child index out of range: ${op.index}" }
        map[op.id] = DengV3NodeRecord(op.id, op.parent, emptyList(), op.spec, op.modifiers)
        val nextChildren = parent.children.toMutableList()
        nextChildren.add(op.index, op.id)
        map[op.parent] = parent.copy(children = nextChildren)
      }
      is DengV3TreeOp.UpdateProps -> {
        require(op.id > 0) { "Root node cannot be updated" }
        val existing = map[op.id] ?: throw IllegalArgumentException("Unknown node: ${op.id}")
        map[op.id] = existing.copy(spec = op.spec, modifiers = op.modifiers)
      }
      is DengV3TreeOp.Move -> {
        require(op.id > 0) { "Root node cannot be moved" }
        val record = map[op.id] ?: throw IllegalArgumentException("Unknown node: ${op.id}")
        val oldParentId = record.parent ?: throw IllegalArgumentException("Detached node: ${op.id}")
        require(map.containsKey(op.parent)) { "Unknown parent: ${op.parent}" }
        var cursor: Int? = op.parent
        while (cursor != null && cursor != 0) {
          require(cursor != op.id) { "Cycle move: ${op.id} into ${op.parent}" }
          cursor = map[cursor]?.parent
        }
        val oldParent = map[oldParentId]!!
        val oldChildren = oldParent.children.toMutableList()
        require(oldChildren.remove(op.id)) { "Node not attached: ${op.id}" }
        map[oldParentId] = oldParent.copy(children = oldChildren)
        val newParent = map[op.parent]!!
        require(op.index in 0..newParent.children.size) { "Move index out of range: ${op.index}" }
        val newChildren = newParent.children.toMutableList()
        newChildren.add(op.index, op.id)
        map[op.parent] = newParent.copy(children = newChildren)
        map[op.id] = record.copy(parent = op.parent)
      }
      is DengV3TreeOp.Remove -> {
        require(op.id > 0) { "Root node cannot be removed" }
        val record = map[op.id] ?: throw IllegalArgumentException("Unknown node: ${op.id}")
        val parentId = record.parent
        if (parentId != null) {
          map[parentId]?.let { parent ->
            map[parentId] = parent.copy(children = parent.children.filter { it != op.id })
          }
        }
        val stack = ArrayDeque<Int>()
        stack.addLast(op.id)
        while (stack.isNotEmpty()) {
          val currentId = stack.removeLast()
          val current = map.remove(currentId) ?: continue
          for (cid in current.children) stack.addLast(cid)
        }
      }
      is DengV3TreeOp.Reset -> {
        map.clear()
        map[0] = DengV3NodeRecord(0, null, emptyList(), DengV3NodeSpec.Column, emptyList())
        var nextId = 1
        fun mountSnapshot(snap: DengV3SnapshotNode, parentId: Int, index: Int) {
          val id = nextId++
          map[id] = DengV3NodeRecord(id, parentId, emptyList(), snap.spec, snap.modifiers)
          val parent = map[parentId]!!
          val kids = parent.children.toMutableList()
          kids.add(index, id)
          map[parentId] = parent.copy(children = kids)
          snap.children.forEachIndexed { idx, child -> mountSnapshot(child, id, idx) }
        }
        mountSnapshot(op.root, 0, 0)
      }
    }
  }
}

private fun parseHexColor(hex: String): Color? {
  val clean = hex.trim().removePrefix("#")
  if (clean.length != 6) return null
  val rgb = clean.toLongOrNull(16) ?: return null
  return Color(0xFF000000L or rgb)
}

private fun mapNativeIconToVector(name: String): ImageVector = when (name) {
  "music.note" -> Icons.Rounded.MusicNote
  "play", "play.fill" -> Icons.Rounded.PlayArrow
  "pause", "pause.fill" -> Icons.Rounded.Pause
  "heart" -> Icons.Rounded.FavoriteBorder
  "heart.fill" -> Icons.Rounded.Favorite
  "queue", "list.plus" -> Icons.Rounded.QueueMusic
  "prev", "backward.fill" -> Icons.Rounded.SkipPrevious
  "next", "forward.fill" -> Icons.Rounded.SkipNext
  "search" -> Icons.Rounded.Search
  "shuffle" -> Icons.Rounded.Shuffle
  "repeat" -> Icons.Rounded.Repeat
  "repeat.1" -> Icons.Rounded.RepeatOne
  "plus" -> Icons.Rounded.Add
  "close", "xmark" -> Icons.Rounded.Close
  "check" -> Icons.Rounded.Check
  "star", "star.fill" -> Icons.Rounded.Star
  "settings" -> Icons.Rounded.Settings
  "home" -> Icons.Rounded.Home
  else -> Icons.Rounded.MusicNote
}

/**
 * Lightweight SVG `d` path parser supporting M/m, L/l, H/h, V/v, C/c, S/s, Q/q, Z/z.
 */
private fun parseSvgPath(d: String, scaleX: Float, scaleY: Float): Path {
  val path = Path()
  val n = d.length
  var i = 0

  fun skipSep() {
    while (i < n && (d[i] == ' ' || d[i] == ',' || d[i] == '\n' || d[i] == '\t')) i++
  }

  fun readNumber(): Float? {
    skipSep()
    if (i >= n) return null
    val start = i
    if (d[i] == '+' || d[i] == '-') i++
    var hasDigits = false
    while (i < n && d[i].isDigit()) { i++; hasDigits = true }
    if (i < n && d[i] == '.') {
      i++
      while (i < n && d[i].isDigit()) { i++; hasDigits = true }
    }
    if (!hasDigits) { i = start; return null }
    if (i < n && (d[i] == 'e' || d[i] == 'E')) {
      i++
      if (i < n && (d[i] == '+' || d[i] == '-')) i++
      while (i < n && d[i].isDigit()) i++
    }
    return d.substring(start, i).toFloatOrNull()
  }

  var cx = 0f
  var cy = 0f
  var startX = 0f
  var startY = 0f
  var cmd = 'M'
  var lastCubicX = 0f
  var lastCubicY = 0f
  var hasLastCubic = false

  while (i < n) {
    skipSep()
    if (i >= n) break
    if (d[i].isLetter()) {
      cmd = d[i]
      i++
    }
    when (cmd) {
      'M', 'm' -> {
        val x = readNumber() ?: return path
        val y = readNumber() ?: return path
        cx = if (cmd == 'm') cx + x else x
        cy = if (cmd == 'm') cy + y else y
        startX = cx; startY = cy
        path.moveTo(cx * scaleX, cy * scaleY)
        cmd = if (cmd == 'm') 'l' else 'L'
        hasLastCubic = false
      }
      'L', 'l' -> {
        val x = readNumber() ?: return path
        val y = readNumber() ?: return path
        cx = if (cmd == 'l') cx + x else x
        cy = if (cmd == 'l') cy + y else y
        path.lineTo(cx * scaleX, cy * scaleY)
        hasLastCubic = false
      }
      'H', 'h' -> {
        val x = readNumber() ?: return path
        cx = if (cmd == 'h') cx + x else x
        path.lineTo(cx * scaleX, cy * scaleY)
        hasLastCubic = false
      }
      'V', 'v' -> {
        val y = readNumber() ?: return path
        cy = if (cmd == 'v') cy + y else y
        path.lineTo(cx * scaleX, cy * scaleY)
        hasLastCubic = false
      }
      'C', 'c' -> {
        val x1 = readNumber() ?: return path
        val y1 = readNumber() ?: return path
        val x2 = readNumber() ?: return path
        val y2 = readNumber() ?: return path
        val x = readNumber() ?: return path
        val y = readNumber() ?: return path
        val rel = cmd == 'c'
        val c1x = if (rel) cx + x1 else x1; val c1y = if (rel) cy + y1 else y1
        val c2x = if (rel) cx + x2 else x2; val c2y = if (rel) cy + y2 else y2
        val ex = if (rel) cx + x else x; val ey = if (rel) cy + y else y
        path.cubicTo(c1x * scaleX, c1y * scaleY, c2x * scaleX, c2y * scaleY, ex * scaleX, ey * scaleY)
        cx = ex; cy = ey
        lastCubicX = c2x; lastCubicY = c2y; hasLastCubic = true
      }
      'S', 's' -> {
        val x2 = readNumber() ?: return path
        val y2 = readNumber() ?: return path
        val x = readNumber() ?: return path
        val y = readNumber() ?: return path
        val rel = cmd == 's'
        val c2x = if (rel) cx + x2 else x2; val c2y = if (rel) cy + y2 else y2
        val ex = if (rel) cx + x else x; val ey = if (rel) cy + y else y
        val c1x = if (hasLastCubic) 2f * cx - lastCubicX else cx
        val c1y = if (hasLastCubic) 2f * cy - lastCubicY else cy
        path.cubicTo(c1x * scaleX, c1y * scaleY, c2x * scaleX, c2y * scaleY, ex * scaleX, ey * scaleY)
        cx = ex; cy = ey
        lastCubicX = c2x; lastCubicY = c2y; hasLastCubic = true
      }
      'Q', 'q' -> {
        val x1 = readNumber() ?: return path
        val y1 = readNumber() ?: return path
        val x = readNumber() ?: return path
        val y = readNumber() ?: return path
        val rel = cmd == 'q'
        val c1x = if (rel) cx + x1 else x1; val c1y = if (rel) cy + y1 else y1
        val ex = if (rel) cx + x else x; val ey = if (rel) cy + y else y
        path.quadraticTo(c1x * scaleX, c1y * scaleY, ex * scaleX, ey * scaleY)
        cx = ex; cy = ey
        hasLastCubic = false
      }
      'Z', 'z' -> {
        path.close()
        cx = startX; cy = startY
        hasLastCubic = false
      }
      else -> i++
    }
  }
  return path
}

private fun flexWeightOf(record: DengV3NodeRecord?): Float? {
  if (record == null) return null
  for (m in record.modifiers) {
    if (m is DengV3Modifier.Flex && m.value > 0.0) return m.value.toFloat()
  }
  return null
}

private class DengV3DragCoordinator {
  var activePayload: String? by mutableStateOf(null)
  var activeNodeId: Int? by mutableStateOf(null)
  var pointerInRoot: Offset by mutableStateOf(Offset.Zero)
  private val dropTargets = HashMap<Int, Pair<String, Rect>>()

  fun registerTarget(id: Int, action: String, bounds: Rect) {
    dropTargets[id] = action to bounds
  }

  fun unregisterTarget(id: Int) {
    dropTargets.remove(id)
  }

  fun isTargetHovered(id: Int): Boolean {
    if (activePayload == null) return false
    val rect = dropTargets[id]?.second ?: return false
    return rect.contains(pointerInRoot)
  }

  fun finishDrag(onInput: (String, Int, String) -> Unit) {
    val payload = activePayload
    val pos = pointerInRoot
    activePayload = null
    activeNodeId = null
    if (payload != null) {
      val hit = dropTargets.entries.firstOrNull { it.value.second.contains(pos) }
      if (hit != null) {
        onInput(hit.value.first, hit.key, payload)
      }
    }
  }
}

private val LocalDengV3DragCoordinator = compositionLocalOf { DengV3DragCoordinator() }

private class DengV3HeroCoordinator {
  private val activeBounds = HashMap<String, LinkedHashMap<Int, Rect>>()
  private val leavingBounds = HashMap<String, Rect>()

  fun registerBounds(sharedId: String, nodeId: Int, bounds: Rect) {
    if (bounds.width <= 0f || bounds.height <= 0f) return
    val map = activeBounds.getOrPut(sharedId) { LinkedHashMap() }
    map[nodeId] = bounds
  }

  fun onNodeRemoved(sharedId: String, nodeId: Int) {
    val map = activeBounds[sharedId] ?: return
    val last = map.remove(nodeId)
    if (last != null && last.width > 0f && last.height > 0f) {
      leavingBounds[sharedId] = last
    }
    if (map.isEmpty()) {
      activeBounds.remove(sharedId)
    }
  }

  fun consumeSourceBounds(sharedId: String, targetNodeId: Int): Rect? {
    leavingBounds.remove(sharedId)?.let { return it }
    val peers = activeBounds[sharedId] ?: return null
    return peers.entries.firstOrNull { it.key != targetNodeId }?.value
  }
}

private val LocalDengV3HeroCoordinator = compositionLocalOf { DengV3HeroCoordinator() }

@Composable
fun DengPrimitiveTreeView(
  store: DengPrimitiveTreeStore,
  onAction: (String, Int) -> Unit,
  onInput: (String, Int, String) -> Unit,
  customSlot: (@Composable (String, String) -> Unit)? = null,
) {
  val coordinator = remember { DengV3DragCoordinator() }
  val heroCoordinator = remember { DengV3HeroCoordinator() }
  val rootRecord = store.nodeState(0).value
  CompositionLocalProvider(
    LocalDengV3DragCoordinator provides coordinator,
    LocalDengV3HeroCoordinator provides heroCoordinator,
  ) {
    Column(modifier = Modifier.fillMaxWidth()) {
      for (childId in rootRecord?.children.orEmpty()) {
        RenderV3Node(store, childId, onAction, onInput, customSlot, Modifier, inRow = false)
      }
    }
  }
}

@OptIn(ExperimentalLayoutApi::class, ExperimentalFoundationApi::class)
@Composable
private fun RenderV3Node(
  store: DengPrimitiveTreeStore,
  id: Int,
  onAction: (String, Int) -> Unit,
  onInput: (String, Int, String) -> Unit,
  customSlot: (@Composable (String, String) -> Unit)?,
  parentMod: Modifier,
  inRow: Boolean,
) {
  val record = store.nodeState(id).value ?: return
  var paddingMod: DengV3Modifier.Padding? = null
  var gapDp = 0.dp
  var alignItems: DengV3Align? = null
  var justifyContent: DengV3Justify? = null
  var widthDp: Double? = null
  var heightDp: Double? = null
  var minWidthDp: Double? = null
  var maxWidthDp: Double? = null
  var bgColor: Color? = null
  var borderMod: DengV3Modifier.Border? = null
  var cornerDp: Double? = null
  var opacityVal: Float? = null
  var fontSizeSp = 14.sp
  var fontWeight = FontWeight.Normal
  var maxLinesVal: Int? = null
  var textAlignVal: TextAlign? = null
  var lineHeightSp: TextUnit? = null
  var textColor = Color.Unspecified
  var a11ySem: DengV3Semantics? = null
  var testIdStr: String? = null
  var springOpacityTarget: Float? = null
  var springTranslateXTarget: Float? = null
  var springTranslateYTarget: Float? = null
  var springScaleTarget: Float? = null
  var springCfg = DengV3SpringConfig()
  var gradientMod: DengV3Modifier.Gradient? = null
  var materialStyle: DengV3MaterialStyle? = null
  var shadowElevation: Int? = null
  var clipCircle = false
  var clipBounds = false
  var aspectRatioVal: Float? = null
  var imageFit = DengV3ImageFit.Contain
  var safeAreaInset: DengV3Modifier.SafeAreaInset? = null
  var onTapAction: String? = null
  var pressStyle: DengV3Modifier.PressStyle? = null
  var rotateDeg: Float? = null
  var presentation: DengV3Modifier.Presentation? = null
  var matchedId: String? = null
  var contextMenuItems: List<DengV3ContextMenuItem>? = null
  var draggablePayload: String? = null
  var dropTargetAction: String? = null

  for (m in record.modifiers) {
    when (m) {
      is DengV3Modifier.Padding -> paddingMod = m
      is DengV3Modifier.Gap -> gapDp = m.value.dp
      is DengV3Modifier.AlignItems -> alignItems = m.value
      is DengV3Modifier.JustifyContent -> justifyContent = m.value
      is DengV3Modifier.Width -> widthDp = m.value
      is DengV3Modifier.Height -> heightDp = m.value
      is DengV3Modifier.MinWidth -> minWidthDp = m.value
      is DengV3Modifier.MaxWidth -> maxWidthDp = m.value
      is DengV3Modifier.Flex -> Unit
      is DengV3Modifier.CornerRadius -> cornerDp = m.value
      is DengV3Modifier.Background -> bgColor = parseHexColor(m.color)
      is DengV3Modifier.Border -> borderMod = m
      is DengV3Modifier.Foreground -> parseHexColor(m.color)?.let { textColor = it }
      is DengV3Modifier.FontSize -> fontSizeSp = m.value.sp
      is DengV3Modifier.FontWeightMod -> fontWeight = when (m.value) {
        DengV3FontWeight.Regular -> FontWeight.Normal
        DengV3FontWeight.Medium -> FontWeight.Medium
        DengV3FontWeight.Semibold -> FontWeight.SemiBold
        DengV3FontWeight.Bold -> FontWeight.Bold
      }
      is DengV3Modifier.MaxLines -> if (m.value > 0) maxLinesVal = m.value
      is DengV3Modifier.TextAlignMod -> textAlignVal = when (m.value) {
        DengV3TextAlign.Start -> TextAlign.Start
        DengV3TextAlign.Center -> TextAlign.Center
        DengV3TextAlign.End -> TextAlign.End
      }
      is DengV3Modifier.LineHeight -> if (m.value > 0.0) lineHeightSp = m.value.sp
      is DengV3Modifier.Opacity -> opacityVal = m.value.toFloat()
      is DengV3Modifier.Spring -> {
        springCfg = m.config
        when (m.prop) {
          DengV3SpringProp.Opacity -> springOpacityTarget = m.target.toFloat()
          DengV3SpringProp.TranslateX -> springTranslateXTarget = m.target.toFloat()
          DengV3SpringProp.TranslateY -> springTranslateYTarget = m.target.toFloat()
          DengV3SpringProp.Scale -> springScaleTarget = m.target.toFloat()
        }
      }
      is DengV3Modifier.A11y -> a11ySem = m.semantics
      is DengV3Modifier.TestId -> testIdStr = m.id
      is DengV3Modifier.Gradient -> gradientMod = m
      is DengV3Modifier.Material -> materialStyle = m.value
      is DengV3Modifier.Shadow -> shadowElevation = m.elevation
      is DengV3Modifier.ClipCircle -> clipCircle = true
      is DengV3Modifier.ClipBounds -> clipBounds = true
      is DengV3Modifier.AspectRatio -> if (m.value > 0.0) aspectRatioVal = m.value.toFloat()
      is DengV3Modifier.ImageFit -> imageFit = m.value
      is DengV3Modifier.SafeAreaInset -> safeAreaInset = m
      is DengV3Modifier.OnTap -> onTapAction = m.action
      is DengV3Modifier.HoverStyle -> Unit
      is DengV3Modifier.PressStyle -> pressStyle = m
      is DengV3Modifier.Rotate -> rotateDeg = m.degrees.toFloat()
      is DengV3Modifier.Presentation -> presentation = m
      is DengV3Modifier.MatchedId -> matchedId = m.id
      is DengV3Modifier.ContextMenu -> contextMenuItems = m.items
      is DengV3Modifier.Draggable -> draggablePayload = m.payload
      is DengV3Modifier.DropTarget -> dropTargetAction = m.action
    }
  }

  val dampingRatio = (springCfg.damping / (2.0 * sqrt(springCfg.stiffness * springCfg.mass))).toFloat().coerceAtLeast(0.1f)
  val animatedAlpha by animateFloatAsState(
    targetValue = springOpacityTarget ?: 1f,
    animationSpec = spring(dampingRatio = dampingRatio, stiffness = springCfg.stiffness.toFloat()),
    label = "v3Opacity",
  )
  val animatedTx by animateFloatAsState(
    targetValue = springTranslateXTarget ?: 0f,
    animationSpec = spring(dampingRatio = dampingRatio, stiffness = springCfg.stiffness.toFloat()),
    label = "v3TranslateX",
  )
  val animatedTy by animateFloatAsState(
    targetValue = springTranslateYTarget ?: 0f,
    animationSpec = spring(dampingRatio = dampingRatio, stiffness = springCfg.stiffness.toFloat()),
    label = "v3TranslateY",
  )
  val animatedScale by animateFloatAsState(
    targetValue = springScaleTarget ?: 1f,
    animationSpec = spring(dampingRatio = dampingRatio, stiffness = springCfg.stiffness.toFloat()),
    label = "v3Scale",
  )

  val spec = record.spec
  val isContainerFill = !inRow && widthDp == null && (
    spec is DengV3NodeSpec.Column ||
      spec is DengV3NodeSpec.Row ||
      spec is DengV3NodeSpec.Wrap ||
      spec is DengV3NodeSpec.Overlay ||
      spec is DengV3NodeSpec.Scroll ||
      spec is DengV3NodeSpec.VirtualList ||
      spec is DengV3NodeSpec.Modal ||
      spec is DengV3NodeSpec.Input ||
      spec is DengV3NodeSpec.Slider ||
      spec is DengV3NodeSpec.CustomSlot
    )

  // Build Compose Modifier in strict outside-in CSS box-model order:
  // size/aspectRatio -> opacity/spring -> shadow -> clip/background/gradient/border -> clickable -> inner padding -> semantics
  var mod: Modifier = parentMod
  if (widthDp != null) {
    mod = mod.width(widthDp.dp)
  } else if (isContainerFill) {
    mod = mod.fillMaxWidth()
  }
  if (minWidthDp != null || maxWidthDp != null) {
    mod = mod.widthIn(
      min = minWidthDp?.dp ?: Dp.Unspecified,
      max = maxWidthDp?.dp ?: Dp.Unspecified,
    )
  }
  if (heightDp != null) {
    mod = mod.height(heightDp.dp)
  }
  if (aspectRatioVal != null) {
    mod = mod.aspectRatio(aspectRatioVal)
  }
  if (opacityVal != null) {
    mod = mod.graphicsLayer(alpha = opacityVal)
  }
  val interactionSource = remember(id) { MutableInteractionSource() }
  val isPressed by interactionSource.collectIsPressedAsState()
  val hasPress = pressStyle != null
  val pressScale by animateFloatAsState(
    targetValue = if (isPressed && hasPress) (pressStyle?.scale?.toFloat() ?: 1f) else 1f,
    label = "v3PressScale",
  )
  val pressAlpha by animateFloatAsState(
    targetValue = if (isPressed && hasPress) (pressStyle?.opacity?.toFloat() ?: 1f) else 1f,
    label = "v3PressAlpha",
  )
  val pressRotate by animateFloatAsState(
    targetValue = if (isPressed && hasPress) (pressStyle?.rotate?.toFloat() ?: 0f) else 0f,
    label = "v3PressRotate",
  )
  if (
    springOpacityTarget != null ||
    springTranslateXTarget != null ||
    springTranslateYTarget != null ||
    springScaleTarget != null ||
    rotateDeg != null ||
    hasPress
  ) {
    val combinedAlpha =
      (if (springOpacityTarget != null) animatedAlpha else 1f) *
        (if (hasPress) pressAlpha else 1f)
    val combinedScale =
      (if (springScaleTarget != null) animatedScale else 1f) * pressScale
    mod = mod.graphicsLayer(
      scaleX = combinedScale,
      scaleY = combinedScale,
      alpha = combinedAlpha,
      translationX = if (springTranslateXTarget != null) animatedTx else 0f,
      translationY = if (springTranslateYTarget != null) animatedTy else 0f,
      rotationZ = (rotateDeg ?: 0f) + pressRotate,
    )
  }

  val isButton = spec is DengV3NodeSpec.Button
  val effectiveCorner = (cornerDp ?: if (isButton) 8.0 else 0.0).dp
  val shape = if (clipCircle) CircleShape else RoundedCornerShape(effectiveCorner)
  val materialBg = when (materialStyle) {
    DengV3MaterialStyle.Thin -> Color(0xCC1C1C1E)
    DengV3MaterialStyle.Regular -> Color(0xE01C1C1E)
    DengV3MaterialStyle.Thick -> Color(0xF21C1C1E)
    null -> null
  }
  val effectiveBg = bgColor ?: materialBg ?: if (isButton) Color(0xFFF3F4F6) else null

  val elev = shadowElevation ?: 0
  if (elev > 0) {
    val elevDp = when (elev.coerceIn(1, 3)) {
      1 -> 3.dp
      2 -> 8.dp
      else -> 16.dp
    }
    mod = mod.shadow(elevDp, shape, clip = false)
  }
  if (clipCircle || effectiveCorner > 0.dp) {
    mod = mod.clip(shape)
  } else if (clipBounds) {
    mod = mod.clipToBounds()
  }
  val gradColors = gradientMod?.colors?.mapNotNull { parseHexColor(it) }.orEmpty()
  if (gradColors.size >= 2) {
    mod = mod.background(Brush.linearGradient(gradColors), shape)
  } else if (gradColors.size == 1) {
    mod = mod.background(gradColors.first(), shape)
  } else if (effectiveBg != null) {
    mod = mod.background(effectiveBg, shape)
  }
  borderMod?.let { b ->
    parseHexColor(b.color)?.let { c ->
      mod = mod.border(b.width.dp, c, shape)
    }
  }
  val dragCoordinator = LocalDengV3DragCoordinator.current
  if (dropTargetAction != null) {
    DisposableEffect(id) {
      onDispose { dragCoordinator.unregisterTarget(id) }
    }
    mod = mod.onGloballyPositioned { coords ->
      dragCoordinator.registerTarget(id, dropTargetAction, coords.boundsInRoot())
    }
    if (dragCoordinator.isTargetHovered(id)) {
      mod = mod.border(2.dp, Color(0xFF3B82F6), shape)
    }
  }
  if (draggablePayload != null) {
    var nodeBounds by remember(id) { mutableStateOf(Rect.Zero) }
    var dragDelta by remember(id) { mutableStateOf(Offset.Zero) }
    val isDragging = dragCoordinator.activeNodeId == id
    mod = mod
      .zIndex(if (isDragging) 10f else 0f)
      .graphicsLayer(
        translationX = if (isDragging) dragDelta.x else 0f,
        translationY = if (isDragging) dragDelta.y else 0f,
        alpha = if (isDragging) 0.72f else 1f,
      )
      .onGloballyPositioned { coords -> nodeBounds = coords.boundsInRoot() }
      .pointerInput(draggablePayload) {
        detectDragGestures(
          onDragStart = { startOffset ->
            dragDelta = Offset.Zero
            dragCoordinator.activePayload = draggablePayload
            dragCoordinator.activeNodeId = id
            dragCoordinator.pointerInRoot = nodeBounds.topLeft + startOffset
          },
          onDrag = { change, dragAmount ->
            change.consume()
            dragDelta += dragAmount
            dragCoordinator.pointerInRoot += dragAmount
          },
          onDragEnd = {
            dragDelta = Offset.Zero
            dragCoordinator.finishDrag(onInput)
          },
          onDragCancel = {
            dragDelta = Offset.Zero
            dragCoordinator.activePayload = null
            dragCoordinator.activeNodeId = null
          },
        )
      }
  }
  val hasContextMenu = !contextMenuItems.isNullOrEmpty()
  var menuExpanded by remember(id) { mutableStateOf(false) }
  if (spec is DengV3NodeSpec.Button) {
    mod = if (hasContextMenu) {
      mod.combinedClickable(
        interactionSource = interactionSource,
        indication = null,
        enabled = !spec.disabled,
        role = Role.Button,
        onClick = { onAction(spec.action, id) },
        onLongClick = { menuExpanded = true },
      )
    } else {
      mod.clickable(
        interactionSource = interactionSource,
        indication = null,
        enabled = !spec.disabled,
        role = Role.Button,
      ) {
        onAction(spec.action, id)
      }
    }
  } else if (onTapAction != null || hasContextMenu) {
    mod = if (hasContextMenu) {
      mod.combinedClickable(
        interactionSource = interactionSource,
        indication = null,
        onClick = { onTapAction?.let { onAction(it, id) } },
        onLongClick = { menuExpanded = true },
      )
    } else {
      mod.clickable(
        interactionSource = interactionSource,
        indication = null,
      ) {
        onTapAction?.let { onAction(it, id) }
      }
    }
  }
  val effectivePad = paddingMod ?: if (isButton) DengV3Modifier.Padding(6.0, 10.0, 6.0, 10.0) else null
  if (effectivePad != null) {
    mod = mod.padding(
      start = effectivePad.left.dp,
      top = effectivePad.top.dp,
      end = effectivePad.right.dp,
      bottom = effectivePad.bottom.dp,
    )
  }
  a11ySem?.let { sem ->
    mod = mod.semantics {
      sem.label?.let { contentDescription = it }
      sem.value?.let { stateDescription = it }
      if (sem.role == DengV3SemanticRole.Heading) heading()
      if (sem.role == DengV3SemanticRole.Button) role = Role.Button
      when (sem.liveRegion) {
        DengV3LiveRegion.Polite -> liveRegion = LiveRegionMode.Polite
        DengV3LiveRegion.Assertive -> liveRegion = LiveRegionMode.Assertive
        DengV3LiveRegion.Off -> Unit
      }
    }
  }
  testIdStr?.let { tid ->
    mod = mod.semantics { testTag = tid }
  }
  safeAreaInset?.let { inset ->
    val sides = listOfNotNull(
      if (inset.top) WindowInsetsSides.Top else null,
      if (inset.right) WindowInsetsSides.End else null,
      if (inset.bottom) WindowInsetsSides.Bottom else null,
      if (inset.left) WindowInsetsSides.Start else null,
    )
    if (sides.isNotEmpty()) {
      var combined = sides.first()
      for (i in 1 until sides.size) combined = combined + sides[i]
      mod = mod.windowInsetsPadding(WindowInsets.safeDrawing.only(combined))
    }
  }
  val heroCoordinator = LocalDengV3HeroCoordinator.current
  val currentMatchedId = matchedId
  if (currentMatchedId != null) {
    var targetBounds by remember(id, currentMatchedId) { mutableStateOf<Rect?>(null) }
    var flightSource by remember(id, currentMatchedId) { mutableStateOf<Rect?>(null) }
    val heroProgress = remember(id, currentMatchedId) { Animatable(1f) }
    DisposableEffect(id, currentMatchedId) {
      onDispose { heroCoordinator.onNodeRemoved(currentMatchedId, id) }
    }
    LaunchedEffect(flightSource) {
      if (flightSource != null) {
        heroProgress.snapTo(0f)
        heroProgress.animateTo(
          targetValue = 1f,
          animationSpec = spring(dampingRatio = 0.78f, stiffness = 320f),
        )
        flightSource = null
      }
    }
    val activeSource = flightSource
    val activeTarget = targetBounds
    if (activeSource != null && activeTarget != null && heroProgress.value < 0.999f) {
      val t = heroProgress.value
      val sx = (activeSource.width / activeTarget.width.coerceAtLeast(1f))
      val sy = (activeSource.height / activeTarget.height.coerceAtLeast(1f))
      val dx = activeSource.left - activeTarget.left
      val dy = activeSource.top - activeTarget.top
      mod = mod
        .zIndex(20f)
        .graphicsLayer {
          transformOrigin = TransformOrigin(0f, 0f)
          translationX = dx * (1f - t)
          translationY = dy * (1f - t)
          scaleX = sx + (1f - sx) * t
          scaleY = sy + (1f - sy) * t
        }
    }
    mod = mod.onGloballyPositioned { coords ->
      val bounds = coords.boundsInRoot()
      if (bounds.width > 0f && bounds.height > 0f) {
        val isFirstLayout = targetBounds == null
        targetBounds = bounds
        heroCoordinator.registerBounds(currentMatchedId, id, bounds)
        if (isFirstLayout && store.lastHeroTransitionIds.contains(currentMatchedId)) {
          val source = heroCoordinator.consumeSourceBounds(currentMatchedId, id)
          if (source != null && (
              kotlin.math.abs(source.left - bounds.left) > 0.5f ||
              kotlin.math.abs(source.top - bounds.top) > 0.5f ||
              kotlin.math.abs(source.width - bounds.width) > 0.5f ||
              kotlin.math.abs(source.height - bounds.height) > 0.5f
            )
          ) {
            flightSource = source
          }
        }
      }
    }
  }

  when (spec) {
    DengV3NodeSpec.Column -> {
      val colAlign = when (alignItems) {
        DengV3Align.Center -> Alignment.CenterHorizontally
        DengV3Align.End -> Alignment.End
        else -> Alignment.Start
      }
      val colArr = when (justifyContent) {
        DengV3Justify.SpaceBetween -> Arrangement.SpaceBetween
        DengV3Justify.SpaceAround -> Arrangement.SpaceAround
        DengV3Justify.Center -> Arrangement.spacedBy(gapDp, Alignment.CenterVertically)
        DengV3Justify.End -> Arrangement.spacedBy(gapDp, Alignment.Bottom)
        else -> Arrangement.spacedBy(gapDp)
      }
      Column(modifier = mod, verticalArrangement = colArr, horizontalAlignment = colAlign) {
        for (cid in record.children) {
          RenderV3Node(store, cid, onAction, onInput, customSlot, Modifier, inRow = false)
        }
      }
    }
    DengV3NodeSpec.Wrap -> {
      val wrapArr = when (justifyContent) {
        DengV3Justify.SpaceBetween -> Arrangement.SpaceBetween
        DengV3Justify.SpaceAround -> Arrangement.SpaceAround
        DengV3Justify.Center -> Arrangement.spacedBy(gapDp, Alignment.CenterHorizontally)
        DengV3Justify.End -> Arrangement.spacedBy(gapDp, Alignment.End)
        else -> Arrangement.spacedBy(gapDp)
      }
      FlowRow(
        modifier = mod,
        horizontalArrangement = wrapArr,
        verticalArrangement = Arrangement.spacedBy(gapDp),
      ) {
        for (cid in record.children) {
          RenderV3Node(store, cid, onAction, onInput, customSlot, Modifier, inRow = true)
        }
      }
    }
    DengV3NodeSpec.Row -> {
      val rowAlign = when (alignItems) {
        DengV3Align.Center -> Alignment.CenterVertically
        DengV3Align.End -> Alignment.Bottom
        else -> Alignment.Top
      }
      val rowArr = when (justifyContent) {
        DengV3Justify.SpaceBetween -> Arrangement.SpaceBetween
        DengV3Justify.SpaceAround -> Arrangement.SpaceAround
        DengV3Justify.Center -> Arrangement.spacedBy(gapDp, Alignment.CenterHorizontally)
        DengV3Justify.End -> Arrangement.spacedBy(gapDp, Alignment.End)
        else -> Arrangement.spacedBy(gapDp)
      }
      Row(modifier = mod, horizontalArrangement = rowArr, verticalAlignment = rowAlign) {
        for (cid in record.children) {
          val w = flexWeightOf(store.nodeState(cid).value)
          val childMod = if (w != null) Modifier.weight(w) else Modifier
          RenderV3Node(store, cid, onAction, onInput, customSlot, childMod, inRow = true)
        }
      }
    }
    DengV3NodeSpec.Overlay -> Box(modifier = mod) {
      for (cid in record.children) {
        RenderV3Node(store, cid, onAction, onInput, customSlot, Modifier, inRow = false)
      }
    }
    is DengV3NodeSpec.Scroll -> {
      if (spec.horizontal) {
        Row(
          modifier = mod.horizontalScroll(rememberScrollState()),
          horizontalArrangement = Arrangement.spacedBy(gapDp),
        ) {
          for (cid in record.children) {
            RenderV3Node(store, cid, onAction, onInput, customSlot, Modifier, inRow = true)
          }
        }
      } else {
        Column(
          modifier = mod.verticalScroll(rememberScrollState()),
          verticalArrangement = Arrangement.spacedBy(gapDp),
        ) {
          for (cid in record.children) {
            RenderV3Node(store, cid, onAction, onInput, customSlot, Modifier, inRow = false)
          }
        }
      }
    }
    is DengV3NodeSpec.VirtualList -> {
      val hasFlex = flexWeightOf(record) != null
      if (spec.horizontal) {
        val listMod = if (widthDp == null && !hasFlex) mod.widthIn(max = 600.dp) else mod
        val rowAlign = when (alignItems) {
          DengV3Align.Center -> Alignment.CenterVertically
          DengV3Align.End -> Alignment.Bottom
          else -> Alignment.Top
        }
        LazyRow(
          modifier = listMod,
          horizontalArrangement = Arrangement.spacedBy(gapDp),
          verticalAlignment = rowAlign,
        ) {
          items(items = record.children, key = { it }) { cid ->
            RenderV3Node(store, cid, onAction, onInput, customSlot, Modifier, inRow = true)
          }
        }
      } else {
        val listMod = if (heightDp == null && !hasFlex) mod.heightIn(max = 600.dp) else mod
        val colAlign = when (alignItems) {
          DengV3Align.Center -> Alignment.CenterHorizontally
          DengV3Align.End -> Alignment.End
          else -> Alignment.Start
        }
        LazyColumn(
          modifier = listMod,
          verticalArrangement = Arrangement.spacedBy(gapDp),
          horizontalAlignment = colAlign,
        ) {
          items(items = record.children, key = { it }) { cid ->
            RenderV3Node(store, cid, onAction, onInput, customSlot, Modifier, inRow = false)
          }
        }
      }
    }
    is DengV3NodeSpec.Text -> Text(
      text = spec.text,
      modifier = mod,
      fontSize = fontSizeSp,
      fontWeight = fontWeight,
      color = textColor,
      maxLines = maxLinesVal ?: Int.MAX_VALUE,
      overflow = if (maxLinesVal != null) TextOverflow.Ellipsis else TextOverflow.Clip,
      textAlign = textAlignVal,
      lineHeight = lineHeightSp ?: TextUnit.Unspecified,
    )
    is DengV3NodeSpec.Button -> {
      val btnTextColor = if (textColor != Color.Unspecified) textColor else Color(0xFF111827)
      val btnWeight = if (fontWeight != FontWeight.Normal) fontWeight else FontWeight.Medium
      Box(modifier = mod, contentAlignment = Alignment.Center) {
        Text(
          text = spec.label,
          fontSize = if (fontSizeSp == 14.sp) 13.sp else fontSizeSp,
          fontWeight = btnWeight,
          color = btnTextColor,
          maxLines = 1,
        )
      }
    }
    is DengV3NodeSpec.Input -> {
      val inputTextColor = if (textColor != Color.Unspecified) textColor else Color(0xFF111827)
      val keyboardType = when (spec.inputKind) {
        DengV3InputKind.Email -> KeyboardType.Email
        DengV3InputKind.Number -> KeyboardType.Number
        DengV3InputKind.Password -> KeyboardType.Password
        else -> KeyboardType.Text
      }
      val imeAction = when {
        spec.inputKind == DengV3InputKind.Multiline -> ImeAction.Default
        spec.inputKind == DengV3InputKind.Search -> ImeAction.Search
        else -> ImeAction.Done
      }
      val triggerSubmit = {
        if (spec.onSubmit.isNotEmpty() && !spec.disabled) {
          onAction(spec.onSubmit, id)
        }
      }
      BasicTextField(
        value = spec.value,
        onValueChange = { onInput(spec.action, id, it) },
        enabled = !spec.disabled,
        singleLine = spec.inputKind != DengV3InputKind.Multiline,
        visualTransformation = if (spec.inputKind == DengV3InputKind.Password) {
          PasswordVisualTransformation()
        } else {
          VisualTransformation.None
        },
        keyboardOptions = KeyboardOptions(
          keyboardType = keyboardType,
          imeAction = imeAction,
        ),
        keyboardActions = KeyboardActions(
          onDone = { triggerSubmit() },
          onSearch = { triggerSubmit() },
        ),
        textStyle = TextStyle(
          fontSize = fontSizeSp,
          fontWeight = fontWeight,
          color = inputTextColor,
        ),
        cursorBrush = SolidColor(Color(0xFFFA2D48)),
        decorationBox = { innerTextField ->
          Box(contentAlignment = Alignment.CenterStart) {
            if (spec.value.isEmpty() && spec.placeholder.isNotEmpty()) {
              Text(
                text = spec.placeholder,
                fontSize = fontSizeSp,
                color = Color(0xFF9CA3AF),
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
              )
            }
            innerTextField()
          }
        },
        modifier = mod,
      )
    }
    is DengV3NodeSpec.Image -> {
      if (spec.src.startsWith("icon://")) {
        val iconName = spec.src.removePrefix("icon://")
        val tint = if (textColor != Color.Unspecified) textColor else LocalContentColor.current
        Icon(
          imageVector = mapNativeIconToVector(iconName),
          contentDescription = spec.alt.ifEmpty { iconName },
          tint = tint,
          modifier = mod,
        )
      } else {
        var bitmap by remember(spec.src) { mutableStateOf(DengV3ImageCache.get(spec.src)) }
        LaunchedEffect(spec.src) {
          if (bitmap == null && spec.src.isNotEmpty()) {
            bitmap = DengV3ImageCache.load(spec.src)
          }
        }
        val loaded = bitmap
        if (loaded != null) {
          Image(
            bitmap = loaded,
            contentDescription = spec.alt,
            contentScale = if (imageFit == DengV3ImageFit.Cover) ContentScale.Crop else ContentScale.Fit,
            modifier = mod,
          )
        } else {
          Box(modifier = mod.semantics { contentDescription = spec.alt })
        }
      }
    }
    is DengV3NodeSpec.Path -> {
      val pathColor = parseHexColor(spec.color) ?: Color(0xFFFA2D48)
      Canvas(modifier = mod) {
        val p = parseSvgPath(spec.d, 1f, 1f)
        val lineW = spec.strokeWidth.toFloat().coerceAtLeast(0.5f) * density
        drawPath(
          path = p,
          color = pathColor,
          style = Stroke(
            width = lineW,
            cap = StrokeCap.Round,
            join = StrokeJoin.Round,
          ),
        )
      }
    }
    is DengV3NodeSpec.Modal -> if (spec.open) {
      val dismiss: () -> Unit = {
        if (spec.onDismiss.isNotEmpty()) onAction(spec.onDismiss, id)
      }
      when (presentation?.style ?: DengV3ModalStyle.Center) {
        DengV3ModalStyle.Sheet -> Dialog(
          onDismissRequest = dismiss,
          properties = DialogProperties(usePlatformDefaultWidth = false),
        ) {
          Box(
            modifier = Modifier
              .fillMaxSize()
              .clickable(onClick = dismiss),
            contentAlignment = Alignment.BottomCenter,
          ) {
            Column(
              modifier = mod
                .fillMaxWidth()
                .clickable(enabled = false) {},
              verticalArrangement = Arrangement.spacedBy(gapDp),
            ) {
              for (cid in record.children) {
                RenderV3Node(store, cid, onAction, onInput, customSlot, Modifier, inRow = false)
              }
            }
          }
        }
        DengV3ModalStyle.Fullscreen -> Dialog(
          onDismissRequest = dismiss,
          properties = DialogProperties(usePlatformDefaultWidth = false),
        ) {
          Column(
            modifier = mod.fillMaxSize(),
            verticalArrangement = Arrangement.spacedBy(gapDp),
          ) {
            for (cid in record.children) {
              RenderV3Node(store, cid, onAction, onInput, customSlot, Modifier, inRow = false)
            }
          }
        }
        DengV3ModalStyle.Drawer -> Dialog(
          onDismissRequest = dismiss,
          properties = DialogProperties(usePlatformDefaultWidth = false),
        ) {
          Box(
            modifier = Modifier
              .fillMaxSize()
              .clickable(onClick = dismiss),
            contentAlignment = Alignment.CenterEnd,
          ) {
            Column(
              modifier = mod
                .fillMaxHeight()
                .clickable(enabled = false) {},
              verticalArrangement = Arrangement.spacedBy(gapDp),
            ) {
              for (cid in record.children) {
                RenderV3Node(store, cid, onAction, onInput, customSlot, Modifier, inRow = false)
              }
            }
          }
        }
        DengV3ModalStyle.Popover, DengV3ModalStyle.Center -> Dialog(
          onDismissRequest = dismiss,
        ) {
          Column(modifier = mod, verticalArrangement = Arrangement.spacedBy(gapDp)) {
            for (cid in record.children) {
              RenderV3Node(store, cid, onAction, onInput, customSlot, Modifier, inRow = false)
            }
          }
        }
      }
    }
    is DengV3NodeSpec.CustomSlot -> Box(modifier = mod) {
      customSlot?.invoke(spec.slotKind, spec.sliceKey)
    }
    is DengV3NodeSpec.Slider -> {
      val minF = spec.min.toFloat()
      val maxF = if (spec.max > spec.min) spec.max.toFloat() else minF + 1f
      val clamped = spec.value.toFloat().coerceIn(minF, maxF)
      Slider(
        value = clamped,
        onValueChange = { next -> onInput(spec.action, id, String.format("%.2f", next)) },
        valueRange = minF..maxF,
        enabled = !spec.disabled,
        colors = SliderDefaults.colors(
          thumbColor = Color(0xFFFA2D48),
          activeTrackColor = Color(0xFFFA2D48),
        ),
        modifier = mod,
      )
    }
  }
  if (hasContextMenu) {
    DropdownMenu(
      expanded = menuExpanded,
      onDismissRequest = { menuExpanded = false },
    ) {
      for (item in contextMenuItems.orEmpty()) {
        DropdownMenuItem(
          text = {
            Text(
              text = item.label,
              color = if (item.destructive) Color(0xFFEF4444) else Color.Unspecified,
            )
          },
          onClick = {
            menuExpanded = false
            onAction(item.action, id)
          },
        )
      }
    }
  }
}

private object DengV3ImageCache {
  private val cache = LruCache<String, ImageBitmap>(32)
  private val client by lazy { OkHttpClient() }

  fun get(url: String): ImageBitmap? = if (url.isEmpty()) null else cache.get(url)

  suspend fun load(url: String): ImageBitmap? = withContext(Dispatchers.IO) {
    if (!url.startsWith("http://") && !url.startsWith("https://")) return@withContext null
    cache.get(url)?.let { return@withContext it }
    runCatching {
      val req = Request.Builder().url(url).build()
      client.newCall(req).execute().use { resp ->
        if (!resp.isSuccessful) return@use null
        val bytes = resp.body?.bytes() ?: return@use null
        val decoded = BitmapFactory.decodeByteArray(bytes, 0, bytes.size) ?: return@use null
        val img = decoded.asImageBitmap()
        cache.put(url, img)
        img
      }
    }.getOrNull()
  }
}

/**
 * Bridges a MoonBit Wire v3 JSON entrypoint (`v3_snapshot` / `v3_dispatch` /
 * `v3_resolve` / `v3_set_env` / `v3_reset`) to `DengPrimitiveTreeStore`,
 * `EffectRuntime`, `SubscriptionRuntime`, and Compose.
 */
class DengV3BridgeHost(
  val store: DengPrimitiveTreeStore = DengPrimitiveTreeStore(),
  private val snapshotFn: () -> String,
  private val dispatchFn: (String) -> String,
  private val resolveFn: ((Int, String) -> String)? = null,
  private val setEnvFn: ((String) -> String)? = null,
  private val resetFn: (() -> String)? = null,
  private val effectRuntime: EffectRuntime? = null,
  private val subscriptionRuntime: SubscriptionRuntime? = null,
  private val offMainThread: Boolean = false,
  coreExecutor: ExecutorService? = null,
) {
  var lastError: String? by mutableStateOf(null)
    private set

  private val ownedCoreExecutor: ExecutorService? =
    if (offMainThread && coreExecutor == null) {
      Executors.newSingleThreadExecutor { runnable ->
        Thread(runnable, "dengui-v3-core").apply { isDaemon = true }
      }
    } else {
      null
    }
  private val executor: ExecutorService? = if (offMainThread) coreExecutor ?: ownedCoreExecutor else null
  private val mainHandler: Handler? = if (offMainThread) Handler(Looper.getMainLooper()) else null
  private val pendingFrames = ConcurrentLinkedQueue<JSONObject>()
  private val flushScheduled = AtomicBoolean(false)
  private val effectScope = CoroutineScope(SupervisorJob() + Dispatchers.Default)
  private val inFlightEffects = ConcurrentHashMap<Int, Job>()
  private var resyncPending = false

  init {
    if (effectRuntime != null && subscriptionRuntime != null) {
      effectRuntime.subscriptionRuntime = subscriptionRuntime
    }
  }

  fun start() {
    runOnCore { snapshotFn() }
  }

  fun sendAction(action: String, nodeId: Int) {
    val payload = JSONObject()
      .put("type", "dengui.action")
      .put("action", action)
      .put("node", nodeId)
      .toString()
    runOnCore { dispatchFn(payload) }
  }

  fun sendInput(action: String, nodeId: Int, value: String) {
    val payload = JSONObject()
      .put("type", "dengui.input")
      .put("action", action)
      .put("node", nodeId)
      .put("value", value)
      .toString()
    runOnCore { dispatchFn(payload) }
  }

  fun resolve(effectId: Int, resultJson: String) {
    val fn = resolveFn ?: return
    runOnCore { fn(effectId, resultJson) }
  }

  fun setEnv(
    viewportWidth: Int,
    viewportHeight: Int,
    horizontalSizeClass: String,
    colorScheme: String? = null,
    reduceMotion: Boolean? = null,
    locale: String? = null,
  ) {
    val fn = setEnvFn ?: return
    val payload = JSONObject()
      .put("viewport_width", viewportWidth)
      .put("viewport_height", viewportHeight)
      .put("horizontal_size_class", horizontalSizeClass)
    if (colorScheme != null) payload.put("color_scheme", colorScheme)
    if (reduceMotion != null) payload.put("reduce_motion", reduceMotion)
    if (locale != null) payload.put("locale", locale)
    val encoded = payload.toString()
    runOnCore { fn(encoded) }
  }

  fun reset() {
    val fn = resetFn ?: return
    pendingFrames.clear()
    runOnCore { fn() }
  }

  fun shutdown() {
    pendingFrames.clear()
    for (job in inFlightEffects.values) job.cancel()
    inFlightEffects.clear()
    subscriptionRuntime?.stopAll()
    effectScope.cancel()
    ownedCoreExecutor?.shutdownNow()
  }

  private fun runOnCore(block: () -> String) {
    val exec = executor
    val handler = mainHandler
    if (exec == null || handler == null) {
      applyFrame(block())
      return
    }
    exec.execute {
      try {
        val obj = JSONObject(block())
        if (obj.has("error") && !obj.isNull("error")) {
          val err = obj.getString("error")
          handler.post { lastError = err }
          return@execute
        }
        if (isResetFrame(obj)) {
          pendingFrames.clear()
        }
        pendingFrames.add(obj)
        if (flushScheduled.compareAndSet(false, true)) {
          handler.post {
            flushScheduled.set(false)
            while (true) {
              val next = pendingFrames.poll() ?: break
              val hasReset = isResetFrame(next)
              val rev = next.optInt("rev", -1)
              if (rev >= 0 && rev <= store.rev) continue
              if (rev >= 0 && !hasReset && rev != store.rev + 1) {
                pendingFrames.clear()
                requestResync()
                break
              }
              try {
                store.applyJson(next)
                lastError = null
                resyncPending = false
                processSideEffects(next)
              } catch (t: Throwable) {
                lastError = t.message ?: t.toString()
              }
            }
          }
        }
      } catch (t: Throwable) {
        val msg = t.message ?: t.toString()
        handler.post { lastError = msg }
      }
    }
  }

  private fun isResetFrame(obj: JSONObject): Boolean {
    val ops = obj.optJSONArray("ops") ?: return false
    for (i in 0 until ops.length()) {
      if (ops.optJSONObject(i)?.optString("op") == "reset") return true
    }
    return false
  }

  private fun requestResync() {
    if (resyncPending) return
    resyncPending = true
    val fn = resetFn ?: run {
      lastError = "Skipped Wire v3 revisions require reset() for resync"
      return
    }
    runOnCore { fn() }
  }

  private fun processSideEffects(obj: JSONObject) {
    val cancelled = obj.optJSONArray("cancelled_effects")
    if (cancelled != null) {
      for (i in 0 until cancelled.length()) {
        val id = cancelled.optInt(i, -1)
        inFlightEffects.remove(id)?.cancel()
      }
    }
    val subOps = obj.optJSONArray("sub_ops")
    if (subOps != null && subOps.length() > 0 && subscriptionRuntime != null) {
      subscriptionRuntime.apply(subOps) { id, payload ->
        val encoded = when (payload) {
          is JSONObject -> payload.toString()
          is JSONArray -> payload.toString()
          is String -> JSONObject.quote(payload)
          else -> payload.toString()
        }
        resolve(id, encoded)
      }
    }
    val effects = obj.optJSONArray("effects")
    if (effects != null && effects.length() > 0 && effectRuntime != null) {
      for (i in 0 until effects.length()) {
        val eff = effects.optJSONObject(i) ?: continue
        val id = eff.optInt("id", -1)
        val kind = eff.optString("kind", "")
        if (id < 0 || kind.isEmpty()) continue
        val payload = eff.optJSONObject("payload") ?: JSONObject()
        val expectsResult = eff.optBoolean("expects_result", false)
        val job = effectScope.launch {
          val result = effectRuntime.run(kind, payload)
          inFlightEffects.remove(id)
          if (isActive && expectsResult) {
            resolve(id, result.toString())
          }
        }
        inFlightEffects[id] = job
      }
    }
  }

  private fun applyFrame(raw: String) {
    val obj = JSONObject(raw)
    if (obj.has("error") && !obj.isNull("error")) {
      val err = obj.getString("error")
      lastError = err
      throw IllegalArgumentException(err)
    }
    store.applyJson(obj)
    lastError = null
    processSideEffects(obj)
  }
}

@Composable
fun DengV3HostView(
  host: DengV3BridgeHost,
  customSlot: (@Composable (String, String) -> Unit)? = null,
) {
  DengPrimitiveTreeView(
    store = host.store,
    onAction = { action, nodeId -> host.sendAction(action, nodeId) },
    onInput = { action, nodeId, value -> host.sendInput(action, nodeId, value) },
    customSlot = customSlot,
  )
}
