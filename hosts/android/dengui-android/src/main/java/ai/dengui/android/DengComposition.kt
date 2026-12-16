package ai.dengui.android

import android.graphics.BitmapFactory
import androidx.compose.foundation.Image
import androidx.compose.foundation.clickable
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.selection.toggleable
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.LocalContentColor
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.key
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.isSystemInDarkTheme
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
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import java.io.IOException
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
) {
  data class Control(val style: String, val vertical: Boolean)
  data class Paint(val light: Int, val dark: Int, val opacity: Int) {
    fun color(night: Boolean) =
      Color((if (night) dark else light) or 0xff000000.toInt()).copy(alpha = opacity / 100f)
  }
  data class Typography(val size: Int, val weight: Int, val line: Float, val tracking: Float,
                        val color: Paint?, val heading: Int)
  data class Asset(val src: String, val dark: String, val fit: String, val ratio: Float)

  companion object {
    internal val remoteClient by lazy { okhttp3.OkHttpClient() }
    private fun JSONObject.number(key: String, min: Int, max: Int): Int {
      val n = get(key) as Number
      return n.toInt().also { require(it in min..max && it.toDouble() == n.toDouble()) }
    }
    private fun JSONObject.paint(key: String) = optJSONObject(key)?.run {
      Paint(number("light", 0, 0xffffff), number("dark", 0, 0xffffff), number("opacity", 0, 100))
    }
    private fun JSONObject.asset(key: String) = getString(key).also {
      if (it.startsWith("https://")) {
        require(it.length in 9..512 && it.all { c -> c.code in 33..126 })
      } else {
        require(it.matches(Regex("[a-zA-Z0-9._/-]{1,512}")) && !it.startsWith('/') && ".." !in it && "//" !in it)
      }
    }

    internal fun fromJson(json: JSONObject, items: List<DengUiItem>): DengNode {
      var next = 0
      var remaining = 512
      fun read(obj: JSONObject, depth: Int, passive: Boolean = false): DengNode = with(obj) {
        require(depth <= 32 && remaining-- > 0)
        val kind = getString("kind")
        val slot = number("slot", -1, 511)
        val nodes = getJSONArray("children")
        require(nodes.length() <= remaining)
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
          "row", "column", "overlay", "wrap" -> require(slot == -1)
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
          "item" -> {
            require(!passive && slot == next && slot < items.size)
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
            paint("color"), number("heading", 0, 6))
        }
        val image = optJSONObject("image")?.run {
          Asset(asset("src"), asset("dark"), getString("fit").also { require(it == "contain" || it == "cover") },
            getDouble("ratio").also { require(it in 0.05..20.0) }.toFloat())
        }
        require((kind == "text") == (type != null) && (kind == "image") == (image != null))
        val alignment = getString("align")
        require(alignment in setOf("start", "center", "end", "stretch"))
        DengNode(
          kind, slot, List(nodes.length()) { read(nodes.getJSONObject(it), depth + 1, passive || control != null) },
          number("gap", 0, 512), number("run_gap", 0, 512), alignment, axis,
          number("below", 0, 8192), number("weight", 0, 12),
          number("width", 0, 8192), number("height", 0, 8192),
          number("pad_top", 0, 512), number("pad_trailing", 0, 512),
          number("pad_bottom", 0, 512), number("pad_leading", 0, 512),
          number("radius", 0, 512), number("elevation", 0, 3),
          paint("background"), paint("border"), type, image, control, caption,
        )
      }
      return read(json, 1).also { require(next == items.size) }
    }
  }
}

@Composable
private fun LocalImage(asset: DengNode.Asset, night: Boolean, alt: String, modifier: Modifier) {
  val assets = LocalContext.current.assets
  val path = if (night) asset.dark else asset.src
  val bitmap by produceState<ImageBitmap?>(null, assets, path) {
    value = withContext(Dispatchers.IO) {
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
  }
  val frame = modifier.fillMaxWidth().aspectRatio(asset.ratio)
  val current = bitmap
  if (current == null) Text(alt, frame)
  else Image(current, alt, frame, contentScale = if (asset.fit == "cover") ContentScale.Crop else ContentScale.Fit)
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
private fun NodeScope.Node(n: DengNode, modifier: Modifier = Modifier) {
  val night = isSystemInDarkTheme()
  var box = modifier
  if (n.width > 0) box = box.width(n.width.dp)
  if (n.height > 0) box = box.height(n.height.dp)
  val shape = RoundedCornerShape(n.radius.dp)
  if (n.elevation > 0) box = box.shadow((n.elevation * 3).dp, shape)
  if (n.radius > 0) box = box.clip(shape)
  n.background?.let { box = box.background(it.color(night)) }
  n.border?.let { box = box.border(1.dp, it.color(night), shape) }
  box = box.padding(start = n.padLeading.dp, top = n.padTop.dp, end = n.padTrailing.dp, bottom = n.padBottom.dp)
  when (n.kind) {
    "text" -> {
      val t = requireNotNull(n.typography)
      if (t.heading > 0) box = box.semantics { heading() }
      val rowItem = items.getOrNull(n.slot) as? DengUiItem.Row
      if (n.caption == null && rowItem != null) {
        NodeSlotText(rowItem.id, rowItem.title, resolve, t, night, box)
      } else {
        Text(label(n), box, color = t.color?.color(night) ?: Color.Unspecified,
          fontSize = t.size.sp, fontWeight = FontWeight(t.weight),
          lineHeight = (t.size * t.line).sp, letterSpacing = t.tracking.sp)
      }
    }
    "image" -> LocalImage(requireNotNull(n.image), night, label(n), box)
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
    "scroll" -> {
      val child = n.children.first()
      if (n.axis == "vertical") {
        Box(box.verticalScroll(rememberScrollState())) { Node(child) }
      } else {
        Box(box.horizontalScroll(rememberScrollState())) { Node(child) }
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
