package ai.dengui.android

import android.graphics.BitmapFactory
import androidx.compose.foundation.Image
import androidx.compose.foundation.clickable
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.selection.toggleable
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.LocalContentColor
import androidx.compose.material3.LocalTextStyle
import androidx.compose.material3.surfaceColorAtElevation
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.key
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
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.produceState
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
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
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalWindowInfo
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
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
@ConsistentCopyVisibility
data class DengNode internal constructor(
  val kind: String, val slot: Int, val children: List<DengNode>,
  val gap: Int, val runGap: Int, val align: String, val axis: String, val below: Int, val weight: Int,
  val width: Int, val height: Int, val padTop: Int, val padTrailing: Int, val padBottom: Int,
  val padLeading: Int, val radius: Int, val elevation: Int,
  val background: Paint?, val border: Paint?, val typography: Typography?, val image: Asset?,
  val control: Control?, val caption: DengUiText?,
  val gradient: Gradient? = null, val material: String? = null,
  val custom: CustomSlot? = null,
  val gesture: DengGestureSpec? = null,
  val pager: Pager? = null, val refresh: Refresh? = null,
) {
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
        if (kind == "pager" || kind == "refresh") {
          require(!passive && number("height", 1, 8192) > 0 && getString("axis").isEmpty())
        }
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
        require(control == null || kind == "item" && !passive)
        require((caption != null) == (passive && (kind == "text" || kind == "image")))
        when (kind) {
          "row", "column", "overlay", "wrap", "pager", "refresh" -> require(slot == -1)
          "scroll" -> require(slot == -1 && (axis == "horizontal" || axis == "vertical") && nodes.length() == 1)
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
                is DengUiItem.Button, is DengUiItem.Toggle -> 1
                is DengUiItem.Row -> 1.also { require(item.action != null) }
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
        val material = if (has("material") && !isNull("material")) {
          getString("material").also { require(it in setOf("thin", "regular", "thick")) }
        } else null
        DengNode(
          kind, slot, List(nodes.length()) { read(nodes.getJSONObject(it), depth + 1, passive || control != null, surface) },
          number("gap", 0, 512), number("run_gap", 0, 512), alignment, axis,
          number("below", 0, 8192), number("weight", 0, 12),
          number("width", 0, 8192), number("height", 0, 8192),
          number("pad_top", 0, 512), number("pad_trailing", 0, 512),
          number("pad_bottom", 0, 512), number("pad_leading", 0, 512),
          number("radius", 0, 512), number("elevation", 0, 3),
          paint("background"), paint("border"), type, image, control, caption,
          gradient("gradient"), material, custom, gesture, pager, refresh,
        )
      }
      return read(json, 1).also { require(next == items.size) }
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

@Composable
@OptIn(androidx.compose.material3.ExperimentalMaterial3Api::class)
private fun NodeScope.Node(n: DengNode, modifier: Modifier = Modifier) {
  val night = isSystemInDarkTheme()
  var box = modifier
  if (n.gesture != null) box = box.dengGestures(n.gesture, activate)
  if (n.width > 0) box = box.width(n.width.dp)
  if (n.height > 0) box = box.height(n.height.dp)
  val shape = RoundedCornerShape(n.radius.dp)
  if (n.elevation > 0) box = box.shadow((n.elevation * 3).dp, shape)
  if (n.radius > 0) box = box.clip(shape)
  when (n.material) {
    "thin" -> box = box.background(MaterialTheme.colorScheme.surfaceColorAtElevation(2.dp).copy(alpha = 0.72f))
    "regular" -> box = box.background(MaterialTheme.colorScheme.surfaceColorAtElevation(4.dp).copy(alpha = 0.84f))
    "thick" -> box = box.background(MaterialTheme.colorScheme.surfaceColorAtElevation(8.dp).copy(alpha = 0.92f))
  }
  n.gradient?.let { box = box.background(it.toBrush(night)) }
    ?: n.background?.let { box = box.background(it.color(night)) }
  if (n.border != null) {
    box = box.border(1.dp, n.border.color(night), shape)
  } else if (n.material != null) {
    box = box.border(1.dp, MaterialTheme.colorScheme.outlineVariant.copy(alpha = 0.45f), shape)
  } else if (night && n.elevation > 0) {
    box = box.border(1.dp, Color.White.copy(alpha = 0.06f + n.elevation * 0.03f), shape)
  }
  box = box.padding(start = n.padLeading.dp, top = n.padTop.dp, end = n.padTrailing.dp, bottom = n.padBottom.dp)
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
      if (n.axis == "vertical") {
        Box(box.viewportBound(true).verticalScroll(rememberScrollState())) { Node(child) }
      } else {
        Box(box.viewportBound(false).horizontalScroll(rememberScrollState())) { Node(child) }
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
      var cell: Modifier = if (align == "stretch" && child.width == 0) Modifier.fillMaxWidth() else Modifier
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
  } else if (item is DengUiItem.Row && item.action != null) {
    Target(n, 0, box, appearance.style, item.id, item.title.resolve(resolve),
      item.action, Role.Button, false, item.disabled, item.tone == DengUiTone.Destructive)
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
