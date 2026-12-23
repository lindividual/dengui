package ai.dengui.android

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.EnterTransition
import androidx.compose.animation.core.CubicBezierEasing
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.scaleIn
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.items
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.foundation.layout.Row
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.input.key.key
import androidx.compose.foundation.layout.size
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.ExitToApp
import androidx.compose.material.icons.rounded.Apartment
import androidx.compose.material.icons.rounded.AutoAwesome
import androidx.compose.material.icons.rounded.Build
import androidx.compose.material.icons.rounded.ChatBubble
import androidx.compose.material.icons.rounded.CheckCircle
import androidx.compose.material.icons.rounded.Check
import androidx.compose.material.icons.rounded.Info
import androidx.compose.material.icons.rounded.Person
import androidx.compose.material.icons.rounded.Public
import androidx.compose.material.icons.rounded.Refresh
import androidx.compose.material.icons.rounded.Schedule
import androidx.compose.material.icons.rounded.Search
import androidx.compose.material.icons.rounded.Shield
import androidx.compose.material.icons.rounded.WarningAmber
import androidx.compose.material.icons.rounded.Home
import androidx.compose.material.icons.rounded.BookmarkBorder
import androidx.compose.material.icons.rounded.Settings
import androidx.compose.material.icons.rounded.FavoriteBorder
import androidx.compose.material.icons.rounded.Add
import androidx.compose.material.icons.rounded.DeleteOutline
import androidx.compose.material.icons.rounded.CalendarMonth
import androidx.compose.material.icons.rounded.MailOutline
import androidx.compose.material3.Button
import androidx.compose.material3.DatePicker
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Slider
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.runtime.Stable
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.text.TextStyle
import org.json.JSONArray
import org.json.JSONObject

sealed interface DengUiText {
  data class Literal(val text: String) : DengUiText
  data class Key(val key: String, val args: Map<String, String>) : DengUiText
  data class Rich(
    val spans: List<DengUiTextSpan>,
    val lineLimit: Int? = null,
    val selectable: Boolean = false,
  ) : DengUiText

  fun resolve(resolver: (String, Map<String, String>) -> String): String = when (this) {
    is Literal -> text
    is Key -> resolver(key, args)
    is Rich -> spans.joinToString("") { it.text }
  }

  companion object {
    fun fromJson(obj: JSONObject): DengUiText = when (obj.optString("kind")) {
      "literal" -> Literal(obj.optString("text", ""))
      "key" -> {
        val key = obj.optString("key", "")
        val argsObj = obj.optJSONObject("args")
        val args = LinkedHashMap<String, String>()
        if (argsObj != null) {
          val keys = argsObj.keys()
          while (keys.hasNext()) {
            val k = keys.next()
            args[k] = argsObj.optString(k, "")
          }
        }
        Key(key, args)
      }
      "rich" -> {
        val arr = obj.optJSONArray("spans")
        val spans = if (arr != null) List(arr.length()) { idx -> DengUiTextSpan.fromJson(arr.getJSONObject(idx)) } else emptyList()
        val lineLimit = if (obj.has("line_limit") && !obj.isNull("line_limit")) {
          (obj.opt("line_limit") as? Number)?.toInt()?.takeIf { it >= 1 }
        } else null
        val selectable = obj.optBoolean("selectable", false)
        Rich(spans, lineLimit, selectable)
      }
      else -> Literal("")
    }
  }
}

@Immutable
sealed interface DengUiIcon {
  val wire: String

  data object Sparkles : DengUiIcon { override val wire = "sparkles" }
  data object Person : DengUiIcon { override val wire = "person" }
  data object Globe : DengUiIcon { override val wire = "globe" }
  data object Buildings : DengUiIcon { override val wire = "buildings" }
  data object Chat : DengUiIcon { override val wire = "chat" }
  data object Wrench : DengUiIcon { override val wire = "wrench" }
  data object SignOut : DengUiIcon { override val wire = "sign_out" }
  data object Search : DengUiIcon { override val wire = "search" }
  data object Check : DengUiIcon { override val wire = "check" }
  data object Refresh : DengUiIcon { override val wire = "refresh" }
  data object Info : DengUiIcon { override val wire = "info" }
  data object Warning : DengUiIcon { override val wire = "warning" }
  data object Shield : DengUiIcon { override val wire = "shield" }
  data object Clock : DengUiIcon { override val wire = "clock" }
  data object Home : DengUiIcon { override val wire = "home" }
  data object Bookmark : DengUiIcon { override val wire = "bookmark" }
  data object Settings : DengUiIcon { override val wire = "settings" }
  data object Heart : DengUiIcon { override val wire = "heart" }
  data object Plus : DengUiIcon { override val wire = "plus" }
  data object Trash : DengUiIcon { override val wire = "trash" }
  data object Calendar : DengUiIcon { override val wire = "calendar" }
  data object Mail : DengUiIcon { override val wire = "mail" }
  data class Svg(val pathData: String) : DengUiIcon { override val wire get() = "svg:$pathData" }
  data class Asset(val path: String) : DengUiIcon { override val wire get() = "asset:$path" }

  fun toImageVector(): ImageVector? = when (this) {
    Sparkles -> Icons.Rounded.AutoAwesome
    Person -> Icons.Rounded.Person
    Globe -> Icons.Rounded.Public
    Buildings -> Icons.Rounded.Apartment
    Chat -> Icons.Rounded.ChatBubble
    Wrench -> Icons.Rounded.Build
    SignOut -> Icons.AutoMirrored.Rounded.ExitToApp
    Search -> Icons.Rounded.Search
    Check -> Icons.Rounded.CheckCircle
    Refresh -> Icons.Rounded.Refresh
    Info -> Icons.Rounded.Info
    Warning -> Icons.Rounded.WarningAmber
    Shield -> Icons.Rounded.Shield
    Clock -> Icons.Rounded.Schedule
    Home -> Icons.Rounded.Home
    Bookmark -> Icons.Rounded.BookmarkBorder
    Settings -> Icons.Rounded.Settings
    Heart -> Icons.Rounded.FavoriteBorder
    Plus -> Icons.Rounded.Add
    Trash -> Icons.Rounded.DeleteOutline
    Calendar -> Icons.Rounded.CalendarMonth
    Mail -> Icons.Rounded.MailOutline
    is Svg, is Asset -> null
  }

  companion object {
    fun isValidSvgPath(d: String): Boolean = DengSemanticProtocol.isValidSvgPath(d)

    fun isValidAssetPath(path: String): Boolean = DengSemanticProtocol.isValidAssetPath(path)

    fun fromWire(wire: String): DengUiIcon? = when {
      wire.startsWith("svg:") -> wire.substring(4).takeIf(::isValidSvgPath)?.let(::Svg)
      wire.startsWith("asset:") -> wire.substring(6).takeIf(::isValidAssetPath)?.let(::Asset)
      wire == "sparkles" -> Sparkles
      wire == "person" -> Person
      wire == "globe" -> Globe
      wire == "buildings" -> Buildings
      wire == "chat" -> Chat
      wire == "wrench" -> Wrench
      wire == "sign_out" -> SignOut
      wire == "search" -> Search
      wire == "check" -> Check
      wire == "refresh" -> Refresh
      wire == "info" -> Info
      wire == "warning" -> Warning
      wire == "shield" -> Shield
      wire == "clock" -> Clock
      wire == "home" -> Home
      wire == "bookmark" -> Bookmark
      wire == "settings" -> Settings
      wire == "heart" -> Heart
      wire == "plus" -> Plus
      wire == "trash" -> Trash
      wire == "calendar" -> Calendar
      wire == "mail" -> Mail
      else -> null
    }
  }
}

sealed interface DengUiAccessory {
  data object Empty : DengUiAccessory
  data object Chevron : DengUiAccessory
  data object Checkmark : DengUiAccessory
  data class Badge(val text: DengUiText) : DengUiAccessory

  companion object {
    fun fromJson(obj: JSONObject?): DengUiAccessory = when (obj?.optString("kind")) {
      "chevron" -> Chevron
      "checkmark" -> Checkmark
      "badge" -> {
        val raw = obj.optJSONObject("text")
        if (raw != null) Badge(DengUiText.fromJson(raw)) else Empty
      }
      else -> Empty
    }
  }
}

// DengUiConfirm is generated in DengSemanticProtocol.generated.kt.

// JSON containers use referential equality. Compare decoded event values
// without serializing them or coercing numbers, strings and JSON null.
private fun sameEvent(a: Any?, b: Any?): Boolean {
  if (a === b) return true
  if (a === null || b === null) return false
  return when (a) {
    is JSONObject -> {
      if (b !is JSONObject || a.length() != b.length()) return false
      for (key in a.keys()) {
        if (!b.has(key) || !sameEvent(a.opt(key), b.opt(key))) return false
      }
      true
    }
    is JSONArray -> b is JSONArray && a.length() == b.length() &&
      (0 until a.length()).all { sameEvent(a.opt(it), b.opt(it)) }
    else -> a == b
  }
}

private fun eventHash(value: Any?): Int = when (value) {
  is JSONObject -> {
    // Object order is insignificant. Arrays below retain element order.
    var hash = 0
    for (key in value.keys()) hash += key.hashCode() xor eventHash(value.opt(key))
    hash
  }
  is JSONArray -> (0 until value.length()).fold(1) { h, i -> 31 * h + eventHash(value.opt(i)) }
  else -> value.hashCode()
}

/** Treat the event payload as read-only, like the rest of the screen snapshot. */
@Immutable
data class DengUiAction(
  val eventJson: JSONObject?,
  val openSheet: String?,
  val dismissSheet: Boolean,
  val confirm: DengUiConfirm?,
) {
  override fun equals(other: Any?): Boolean = this === other ||
    (other is DengUiAction && openSheet == other.openSheet &&
      dismissSheet == other.dismissSheet && confirm == other.confirm &&
      sameEvent(eventJson, other.eventJson))

  override fun hashCode(): Int =
    ((31 * openSheet.hashCode() + dismissSheet.hashCode()) * 31 + confirm.hashCode()) * 31 +
      eventHash(eventJson)

  companion object {
    fun fromJson(obj: JSONObject): DengUiAction = DengUiAction(
      eventJson = obj.optJSONObject("event_json"),
      openSheet = obj.optString("open_sheet").takeIf { !obj.isNull("open_sheet") && it.isNotEmpty() },
      dismissSheet = obj.optBoolean("dismiss_sheet", false),
      confirm = obj.optJSONObject("confirm")?.let { DengUiConfirm.fromJson(it) },
    )
  }
}

@Immutable
data class DengButtonLook(val preset: String?, val radius: Int?, val minHeight: Int?) {
  companion object {
    fun read(appearance: JSONObject?): DengButtonLook? {
      val look = appearance?.optJSONObject("android") ?: appearance?.optJSONObject("base") ?: return null
      fun dimension(key: String) = if (look.isNull(key)) null else look.optInt(key).coerceIn(0, 512)
      return DengButtonLook(look.optString("preset").takeIf { it in setOf("filled", "outlined", "plain") },
        dimension("radius"), dimension("min_height"))
    }
  }
}

@Immutable
data class DengUiButton(
  val id: String,
  val label: DengUiText,
  val icon: DengUiIcon?,
  val role: DengUiButtonRole,
  val disabled: Boolean,
  val action: DengUiAction,
  val look: DengButtonLook? = null,
  val content: DengNode? = null,
) {
  companion object {
    fun fromJson(obj: JSONObject): DengUiButton = DengUiButton(
      id = obj.optString("id", ""),
      label = DengUiText.fromJson(obj.getJSONObject("label")),
      icon = if (obj.isNull("icon")) null else DengUiIcon.fromWire(obj.optString("icon", "")),
      role = DengUiButtonRole.fromWire(obj.optString("role", "secondary")),
      look = DengButtonLook.read(obj.optJSONObject("appearance")),
      disabled = obj.optBoolean("disabled", false),
      action = DengUiAction.fromJson(obj.getJSONObject("action")),
      content = obj.optJSONObject("content")?.let { runCatching { DengNode.fromPassiveJson(it) }.getOrNull() },
    )
  }
}

@Immutable
data class DengUiTableRow(
  val id: String,
  val cells: List<DengUiText>,
  val action: DengUiAction? = null,
  val cellContents: Map<Int, DengNode> = emptyMap(),
) {
  companion object {
    fun fromJson(obj: JSONObject): DengUiTableRow {
      val rawCells = obj.optJSONObject("cell_contents")
      val cellContents = if (rawCells == null) {
        emptyMap()
      } else {
        val out = LinkedHashMap<Int, DengNode>()
        val keys = rawCells.keys()
        while (keys.hasNext() && out.size < 256) {
          val k = keys.next()
          val idx = k.toIntOrNull()
          if (idx != null && idx >= 0) {
            val raw = rawCells.optJSONObject(k) ?: continue
            runCatching { DengNode.fromPassiveJson(raw) }.getOrNull()?.let { out[idx] = it }
          }
        }
        out
      }
      return DengUiTableRow(
        id = obj.getString("id"),
        cells = obj.getJSONArray("cells").toList { DengUiText.fromJson(it) },
        action = if (obj.isNull("action")) null else obj.optJSONObject("action")?.let { DengUiAction.fromJson(it) },
        cellContents = cellContents,
      )
    }
  }
}

// DengUiBanner, DengUiTableColumn, DengUiTableSort, DengUiChoice,
// DengUiRefresh, DengUiToast, DengUiSearch, and DengUiFocus are generated in
// DengSemanticProtocol.generated.kt.
@Immutable
data class DengCustomSlot(
  val id: String,
  val slice: String,
  val ratio: Float,
  val fallback: String,
)

internal fun DengUiSearch.edit(next: String): DengUiAction? {
  if (disabled || next.contains('\n') || next.contains('\r')) return null
  return inputEventAction(id, "text", next)
}

@Immutable
data class DengUiShortcut(
  val id: String,
  val key: String,
  val modifiers: List<DengUiKeyModifier>,
  val label: DengUiText?,
  val action: DengUiAction,
  val allowInInput: Boolean,
) {
  init {
    require(id.isNotEmpty() && !id.startsWith("\$") && !id.contains(".\$") &&
      validKey(key) && modifiers.toSet().size == modifiers.size)
  }

  companion object {
    fun validKey(k: String): Boolean {
      if (k.length == 1) {
        val ch = k[0]
        return (ch in 'a'..'z') || (ch in '0'..'9')
      }
      return k == "enter" || k == "escape" || k == "slash" || k == "backspace" || k == "tab"
    }

    fun fromJson(obj: JSONObject): DengUiShortcut {
      val id = obj.opt("id") as? String ?: throw IllegalArgumentException("Missing UiShortcut.id")
      val key = obj.opt("key") as? String ?: throw IllegalArgumentException("Missing UiShortcut.key")
      val modifiers = when {
        !obj.has("modifiers") || obj.isNull("modifiers") -> emptyList()
        else -> {
          val arr = obj.optJSONArray("modifiers") ?: throw IllegalArgumentException("Invalid UiShortcut.modifiers")
          List(arr.length()) { i ->
            val rawMod = arr.opt(i) as? String ?: throw IllegalArgumentException("Invalid shortcut modifier")
            DengUiKeyModifier.fromWire(rawMod)
          }
        }
      }
      val label = if (obj.isNull("label")) null
        else obj.optJSONObject("label")?.let(DengUiText::fromJson)
          ?: throw IllegalArgumentException("Invalid UiShortcut.label")
      val action = obj.optJSONObject("action")?.let(DengUiAction::fromJson)
        ?: throw IllegalArgumentException("Invalid UiShortcut.action")
      val allowInInput = when (val raw = obj.opt("allow_in_input")) {
        null -> false
        is Boolean -> raw
        else -> throw IllegalArgumentException("Invalid UiShortcut.allow_in_input")
      }
      return DengUiShortcut(id, key, modifiers, label, action, allowInInput)
    }
  }
}

// DengUiOption is generated in DengSemanticProtocol.generated.kt.

internal fun inputEventAction(id: String, kind: String, value: Any): DengUiAction {
  val payload = JSONObject().put("id", id).put("kind", kind).put("value", value)
  return DengUiAction(JSONObject().put("\$dengui_input", payload), null, false, null)
}

internal fun validDateValue(raw: String, mode: DengUiDateMode): Boolean =
  DengSemanticProtocol.isValidDateValue(raw, mode)

@Immutable
sealed interface DengUiItem {
  data class Row(
    val id: String,
    val title: DengUiText,
    val subtitle: DengUiText?,
    val value: DengUiText?,
    val icon: DengUiIcon?,
    val tone: DengUiTone,
    val accessory: DengUiAccessory = DengUiAccessory.Empty,
    val disabled: Boolean = false,
    val action: DengUiAction? = null,
    val actions: List<DengUiButton> = emptyList(),
    val content: DengNode? = null,
  ) : DengUiItem

  data class Toggle(
    val id: String,
    val title: DengUiText,
    val subtitle: DengUiText?,
    val checked: Boolean,
    val action: DengUiAction,
  ) : DengUiItem

  data class TextField(
    val id: String,
    val title: DengUiText,
    val value: String,
    val placeholder: DengUiText?,
    val disabled: Boolean,
    val minLines: Int = 1,
    val maxLines: Int = 1,
    val secure: Boolean = false,
    val keyboard: DengUiKeyboard = DengUiKeyboard.Default,
    val submitLabel: DengUiSubmitLabel = DengUiSubmitLabel.Default,
    val onSubmit: DengUiAction? = null,
    val error: DengUiText? = null,
  ) : DengUiItem {
    init {
      require(minLines in 1..maxLines && maxLines <= 64)
    }

    internal fun edit(text: String): DengUiAction? {
      if (disabled) return null
      val multiline = maxLines > 1
      val value = if (multiline) text.replace("\r\n", "\n").replace('\r', '\n')
        else text.replace("\r", "").replace("\n", "")
      return inputEventAction(id, if (multiline) "text_area" else "text", value)
    }
  }

  data class Picker(
    val id: String,
    val title: DengUiText,
    val style: DengUiPickerStyle,
    val selected: String,
    val options: List<DengUiOption>,
  ) : DengUiItem

  data class Slider(
    val id: String,
    val title: DengUiText,
    val value: Double,
    val min: Double,
    val max: Double,
    val step: Double,
    val label: DengUiText?,
    val disabled: Boolean,
  ) : DengUiItem {
    init {
      require(id.isNotEmpty() && value.isFinite() && min.isFinite() && max.isFinite() &&
        step.isFinite() && min < max && value in min..max && step >= 0.0)
    }

    internal fun edit(next: Double): DengUiAction? {
      if (disabled || !next.isFinite()) return null
      return inputEventAction(id, "slider", next.coerceIn(min, max))
    }
  }

  data class DatePicker(
    val id: String,
    val title: DengUiText,
    val value: String,
    val mode: DengUiDateMode,
    val min: String?,
    val max: String?,
    val disabled: Boolean,
  ) : DengUiItem {
    init {
      require(id.isNotEmpty() && validDateValue(value, mode) &&
        (min == null || validDateValue(min, mode)) &&
        (max == null || validDateValue(max, mode)) &&
        (min == null || max == null || min <= max))
    }

    internal fun edit(next: String): DengUiAction? {
      if (disabled || !validDateValue(next, mode)) return null
      return inputEventAction(id, "date", next)
    }
  }

  data class Menu(
    val id: String,
    val title: DengUiText,
    val icon: DengUiIcon?,
    val disabled: Boolean,
    val actions: List<DengUiButton>,
    val content: DengNode? = null,
  ) : DengUiItem {
    init {
      require(id.isNotEmpty())
    }
  }

  data class SearchPicker(
    val id: String,
    val title: DengUiText,
    val selected: String?,
    val options: List<DengUiChoice>,
    val placeholder: DengUiText?,
    val clearable: Boolean,
    val disabled: Boolean,
  ) : DengUiItem {
    init {
      require(id.isNotEmpty() && options.isNotEmpty() && options.size <= 2000)
      val seen = mutableSetOf<String>()
      for (opt in options) {
        require(opt.value.isNotEmpty() && '\n' !in opt.value && '\r' !in opt.value && seen.add(opt.value))
      }
      require(selected == null || selected in seen)
    }

    internal fun select(value: String): DengUiAction? {
      if (disabled) return null
      if (value.isEmpty()) {
        if (!clearable) return null
        return inputEventAction(id, "choice", "")
      }
      if (options.none { it.value == value }) return null
      return inputEventAction(id, "choice", value)
    }
  }

  data class Table(
    val id: String,
    val title: DengUiText,
    val columns: List<DengUiTableColumn>,
    val rows: List<DengUiTableRow>,
    val sort: DengUiTableSort? = null,
    val striped: Boolean = false,
  ) : DengUiItem {
    init {
      require(id.isNotEmpty() && columns.size in 1..24 && rows.size <= 500)
      val colIds = mutableSetOf<String>()
      val sortableIds = mutableSetOf<String>()
      for (col in columns) {
        require(col.id.isNotEmpty() && colIds.add(col.id))
        if (col.width != null) require(col.width in 40..600)
        if (col.sortable) sortableIds.add(col.id)
      }
      val rowIds = mutableSetOf<String>()
      for (row in rows) {
        require(row.id.isNotEmpty() && rowIds.add(row.id) && row.cells.size == columns.size)
      }
      if (sort != null) require(sort.column in sortableIds)
    }

    internal fun sortAction(column: String, direction: DengUiSortDirection): DengUiAction? {
      if (columns.none { it.id == column && it.sortable }) return null
      return inputEventAction(
        id,
        "sort",
        JSONObject().put("column", column).put("direction", direction.wire),
      )
    }
  }

  data class Banner(val banner: DengUiBanner) : DengUiItem
  data class Graphic(val graphic: DengUiGraphic) : DengUiItem
  data class Progress(
    val id: String, val title: DengUiText, val label: DengUiText,
    val completed: Int?, val total: Int,
  ) : DengUiItem {
    init {
      require(id.isNotEmpty() && total > 0 && (completed == null || completed in 0..total))
    }
    val fraction: Float? get() = completed?.let { it.toFloat() / total }
  }
  data class Button(val button: DengUiButton) : DengUiItem

  data object Divider : DengUiItem

  val itemKey: String? get() = when (this) {
    is Row -> id
    is TextField -> id
    is Toggle -> id
    is Picker -> id
    is Slider -> id
    is DatePicker -> id
    is Menu -> id
    is SearchPicker -> id
    is Table -> id
    is Banner -> banner.id
    is Graphic -> graphic.id
    is Progress -> id
    is Button -> button.id
    Divider -> null
  }

  companion object {
    fun fromJson(obj: JSONObject): DengUiItem = when (val kind = obj.optString("kind")) {
      "row" -> Row(
        id = obj.optString("id", ""),
        title = DengUiText.fromJson(obj.getJSONObject("title")),
        subtitle = obj.optJSONObject("subtitle")?.let { DengUiText.fromJson(it) },
        value = obj.optJSONObject("value")?.let { DengUiText.fromJson(it) },
        icon = if (obj.isNull("icon")) null else DengUiIcon.fromWire(obj.optString("icon", "")),
        tone = DengUiTone.fromWire(obj.optString("tone", "default")),
        accessory = obj.optJSONObject("accessory")?.let { DengUiAccessory.fromJson(it) } ?: DengUiAccessory.Empty,
        disabled = obj.optBoolean("disabled", false),
        action = obj.optJSONObject("action")?.let { DengUiAction.fromJson(it) },
        actions = obj.optJSONArray("actions").toList { DengUiButton.fromJson(it) },
        content = obj.optJSONObject("content")?.let { runCatching { DengNode.fromPassiveJson(it) }.getOrNull() },
      )
      "text_field", "text_area" -> {
        val multiline = kind == "text_area"
        val value = obj.get("value") as String
        val maxLines = if (multiline) requireNotNull(obj.exactInt("max_lines")) else 1
        require(!multiline || (maxLines >= 2 && '\r' !in value))
        TextField(
          id = obj.get("id") as String,
          title = DengUiText.fromJson(obj.getJSONObject("title")),
          value = value,
          placeholder = if (obj.isNull("placeholder")) null else DengUiText.fromJson(obj.getJSONObject("placeholder")),
          disabled = obj.get("disabled") as Boolean,
          minLines = if (multiline) requireNotNull(obj.exactInt("min_lines")) else 1,
          maxLines = maxLines,
          secure = if (multiline) false else obj.optBoolean("secure", false),
          keyboard = if (multiline || obj.isNull("keyboard") || !obj.has("keyboard")) DengUiKeyboard.Default
            else DengUiKeyboard.fromWire(obj.getString("keyboard")),
          submitLabel = if (multiline || obj.isNull("submit_label") || !obj.has("submit_label")) DengUiSubmitLabel.Default
            else DengUiSubmitLabel.fromWire(obj.getString("submit_label")),
          onSubmit = if (multiline || obj.isNull("on_submit")) null else obj.optJSONObject("on_submit")?.let { DengUiAction.fromJson(it) },
          error = if (obj.isNull("error")) null else obj.optJSONObject("error")?.let { DengUiText.fromJson(it) },
        )
      }
      "toggle" -> Toggle(
        id = obj.optString("id", ""),
        title = DengUiText.fromJson(obj.getJSONObject("title")),
        subtitle = obj.optJSONObject("subtitle")?.let { DengUiText.fromJson(it) },
        checked = obj.optBoolean("checked", false),
        action = DengUiAction.fromJson(obj.getJSONObject("action")),
      )
      "picker" -> Picker(
        id = obj.optString("id", ""),
        title = DengUiText.fromJson(obj.getJSONObject("title")),
        style = DengUiPickerStyle.fromWire(obj.optString("style", "segmented")),
        selected = obj.optString("selected", ""),
        options = obj.optJSONArray("options").toList { DengUiOption.fromJson(it) },
      )
      "slider" -> Slider(
        id = obj.getString("id"),
        title = DengUiText.fromJson(obj.getJSONObject("title")),
        value = obj.getDouble("value"),
        min = obj.getDouble("min"),
        max = obj.getDouble("max"),
        step = obj.getDouble("step"),
        label = if (obj.isNull("label")) null else obj.optJSONObject("label")?.let { DengUiText.fromJson(it) },
        disabled = obj.optBoolean("disabled", false),
      )
      "date_picker" -> DatePicker(
        id = obj.getString("id"),
        title = DengUiText.fromJson(obj.getJSONObject("title")),
        value = obj.getString("value"),
        mode = DengUiDateMode.fromWire(obj.getString("mode")),
        min = if (obj.isNull("min")) null else obj.optString("min").takeIf { it.isNotEmpty() },
        max = if (obj.isNull("max")) null else obj.optString("max").takeIf { it.isNotEmpty() },
        disabled = obj.optBoolean("disabled", false),
      )
      "menu" -> Menu(
        id = obj.getString("id"),
        title = DengUiText.fromJson(obj.getJSONObject("title")),
        icon = if (obj.isNull("icon")) null else DengUiIcon.fromWire(obj.optString("icon", "")),
        disabled = obj.optBoolean("disabled", false),
        actions = obj.optJSONArray("actions").toList { DengUiButton.fromJson(it) },
        content = obj.optJSONObject("content")?.let { runCatching { DengNode.fromPassiveJson(it) }.getOrNull() },
      )
      "search_picker" -> SearchPicker(
        id = obj.getString("id"),
        title = DengUiText.fromJson(obj.getJSONObject("title")),
        selected = if (obj.isNull("selected")) null else obj.optString("selected").takeIf { it.isNotEmpty() },
        options = obj.getJSONArray("options").toList { DengUiChoice.fromJson(it) },
        placeholder = if (obj.isNull("placeholder")) null else obj.optJSONObject("placeholder")?.let { DengUiText.fromJson(it) },
        clearable = obj.optBoolean("clearable", false),
        disabled = obj.optBoolean("disabled", false),
      )
      "table" -> Table(
        id = obj.getString("id"),
        title = DengUiText.fromJson(obj.getJSONObject("title")),
        columns = obj.getJSONArray("columns").toList { DengUiTableColumn.fromJson(it) },
        rows = obj.getJSONArray("rows").toList { DengUiTableRow.fromJson(it) },
        sort = if (obj.isNull("sort")) null else DengUiTableSort.fromJson(obj.getJSONObject("sort")),
        striped = obj.optBoolean("striped", false),
      )
      "banner" -> Banner(DengUiBanner.fromJson(obj.getJSONObject("banner")))
      "graphic" -> Graphic(DengUiGraphic.fromJson(obj.getJSONObject("graphic")))
      "progress" -> {
        fun count(key: String): Int {
          val n = obj.get(key)
          require(n is Number && n.toInt().toDouble() == n.toDouble())
          return n.toInt()
        }
        val id = obj.get("id")
        require(id is String && obj.has("completed"))
        Progress(
          id = id, title = DengUiText.fromJson(obj.getJSONObject("title")),
          label = DengUiText.fromJson(obj.getJSONObject("label")),
          completed = if (obj.isNull("completed")) null else count("completed"),
          total = count("total"),
        )
      }
      "button" -> Button(DengUiButton.fromJson(obj.getJSONObject("button")))
      "divider" -> Divider
      else -> throw IllegalArgumentException("Unknown UiItem.kind: $kind")
    }
  }
}

@Immutable
data class DengUiSection(
  val id: String,
  val header: DengUiText?,
  val footer: DengUiText?,
  val items: List<DengUiItem>,
  val composition: DengNode? = null,
  val stickyHeader: Boolean = false,
  val reorderable: Boolean = false,
  val grid: DengUiGridLayout? = null,
) {
  internal fun reorderAction(nextIds: List<String>): DengUiAction? {
    if (!reorderable || composition != null) return null
    val current = items.mapNotNull { it.rawItemId() }
    if (current.isEmpty() || current.size != items.size || current.toSet().size != current.size ||
        nextIds.size != current.size || nextIds.toSet() != current.toSet()) {
      return null
    }
    return inputEventAction(id, "reorder", JSONArray(nextIds))
  }

  companion object {
    fun fromJson(obj: JSONObject): DengUiSection {
      val items = obj.optJSONArray("items").toList { DengUiItem.fromJson(it) }
      return DengUiSection(
        id = obj.optString("id", ""),
        header = obj.optJSONObject("header")?.let { DengUiText.fromJson(it) },
        footer = obj.optJSONObject("footer")?.let { DengUiText.fromJson(it) },
        items = items,
        stickyHeader = obj.optBoolean("sticky_header", false),
        reorderable = obj.optBoolean("reorderable", false),
        grid = obj.optJSONObject("grid")?.let { DengUiGridLayout.fromJson(it) },
        composition = obj.optJSONObject("composition")?.let { DengNode.fromJson(it, items) },
      )
    }
  }
}

internal fun DengUiGridLayout.resolvedColumns(availableWidthDp: Float): Int {
  val fixed = columns
  if (fixed != null) return fixed.coerceIn(1, 12)
  val minW = (minWidth ?: 160).coerceAtLeast(40)
  val gap = spacing.coerceIn(0, 64)
  return ((availableWidthDp + gap) / (minW + gap)).toInt().coerceIn(1, 12)
}

internal fun DengUiItem.rawItemId(): String? = when (this) {
  is DengUiItem.Row -> id
  is DengUiItem.Toggle -> id
  is DengUiItem.TextField -> id
  is DengUiItem.Picker -> id
  is DengUiItem.Slider -> id
  is DengUiItem.DatePicker -> id
  is DengUiItem.Menu -> id
  is DengUiItem.SearchPicker -> id
  is DengUiItem.Table -> id
  is DengUiItem.Banner -> banner.id
  is DengUiItem.Progress -> id
  is DengUiItem.Graphic -> graphic.id
  is DengUiItem.Button -> button.id
  DengUiItem.Divider -> null
}

@Immutable
data class DengUiSheet(
  val id: String,
  val title: DengUiText,
  val sections: List<DengUiSection>,
) {
  companion object {
    fun fromJson(obj: JSONObject): DengUiSheet = DengUiSheet(
      id = obj.optString("id", ""),
      title = DengUiText.fromJson(obj.getJSONObject("title")),
      sections = obj.optJSONArray("sections").toList { DengUiSection.fromJson(it) },
    )
  }
}

@Immutable
data class DengUiPalette(
  val page: Color, val surface: Color, val ink: Color, val muted: Color, val accent: Color,
) {
  companion object {
    fun fromJson(obj: JSONObject): DengUiPalette {
      fun rgb(key: String) = Color(obj.getInt(key) or 0xff000000.toInt())
      return DengUiPalette(rgb("page"), rgb("surface"), rgb("ink"), rgb("muted"), rgb("accent"))
    }
  }
}

@Immutable
data class DengUiStyle(
  val light: DengUiPalette, val dark: DengUiPalette,
  val inset: Int, val gap: Int, val radius: Int, val minColumn: Int,
  val maxWidth: Int, val motionMs: Int, val serif: Boolean,
) {
  fun columns(width: Float, scale: Float, group: DengUiGroup? = null): Int {
    val available = minOf(width, maxWidth.toFloat()) - 2f * inset
    val min = (group?.minColumn ?: minColumn) * maxOf(1f, scale)
    val limit = minOf(group?.columns ?: 2, group?.count ?: 2)
    return (limit downTo 2).firstOrNull { available >= it * min + (it - 1) * gap } ?: 1
  }

  companion object {
    fun fromJson(obj: JSONObject) = DengUiStyle(
      DengUiPalette.fromJson(obj.getJSONObject("light")), DengUiPalette.fromJson(obj.getJSONObject("dark")),
      obj.getInt("inset"), obj.getInt("gap"), obj.getInt("radius"), obj.getInt("min_column"),
      obj.getInt("max_width"), obj.getInt("motion_ms"), obj.getBoolean("serif"),
    )
  }
}

@Immutable
data class DengUiMotion(val ms: Int, val curve: String, val fade: Boolean, val rise: Int, val scale: Int) {
  internal fun shouldReveal(intervalMs: Long?, durationScale: Float = 1f) =
    ms > 0 && durationScale > 0f && (fade || rise != 0 || scale != 100) &&
      (intervalMs == null || intervalMs >= ms * durationScale)
  internal fun opacity(p: Float) = if (fade) p else 1f
  internal fun offsetY(p: Float) = rise * (1f - p)
  internal fun scaleAt(p: Float) = 1f + (scale / 100f - 1f) * (1f - p)
  val easing get() = when (curve) {
    "Linear" -> LinearEasing
    "EaseInOut" -> CubicBezierEasing(.42f, 0f, .58f, 1f)
    else -> CubicBezierEasing(0f, 0f, .58f, 1f)
  }
  fun enter(density: Float): EnterTransition {
    var result = if (fade) fadeIn(tween(ms, easing = easing)) else EnterTransition.None
    if (rise != 0) result += slideInVertically(tween(ms, easing = easing)) { (rise * density).toInt() }
    if (scale != 100) result += scaleIn(tween(ms, easing = easing), initialScale = scale / 100f)
    return result
  }
}

@Immutable
data class DengUiGroup(val count: Int, val columns: Int, val minColumn: Int, val motion: DengUiMotion) {
  val valid get() = count > 0 && columns in 1..12 && minColumn in 120..2048 &&
    motion.ms in 0..1000 && motion.scale in 50..150 && motion.rise in -128..128 &&
    motion.curve in setOf("Linear", "EaseOut", "EaseInOut")

  companion object {
    fun fromJson(obj: JSONObject): DengUiGroup {
      val m = obj.getJSONObject("motion")
      return DengUiGroup(obj.getInt("count"), obj.getInt("columns"), obj.getInt("min_column"),
        DengUiMotion(m.getInt("ms"), m.getString("curve"), m.getBoolean("fade"), m.getInt("rise"), m.getInt("scale")))
    }
  }
}

internal data class DengUiSectionGroup(
  val sections: List<DengUiSection>, val columns: Int, val motion: DengUiMotion?,
)

// The enclosing section scopes IDs. Keep positional keys for dividers and
// legacy unnamed items, separate from string IDs such as "0".
internal fun DengUiItem.slotKey(index: Int): Any = rawItemId()?.takeIf { it.isNotEmpty() } ?: index

@Composable
internal inline fun DengUiItem.WithItemKey(index: Int, content: @Composable () -> Unit) {
  key(this::class, slotKey(index)) { content() }
}

internal val LocalMotion = staticCompositionLocalOf<DengUiMotion?> { null }
internal val LocalDurationScale = staticCompositionLocalOf { 1f }
internal val LocalStyle = staticCompositionLocalOf<DengUiStyle?> { null }
internal val LocalLabels = staticCompositionLocalOf<DengUiLabels?> { null }
internal val LocalPalette = staticCompositionLocalOf<DengUiPalette?> { null }

// Track only the last committed order. Recomposition can be abandoned, so
// publishing the clock inside remember rather than SideEffect would drop an
// insertion when the same order is retried.
internal class DengRowOrder(
  val keys: List<Any>,
  val changedAt: Long? = null,
  val reveal: Boolean = false,
) {
  fun next(keys: List<Any>, motion: DengUiMotion, now: Long, durationScale: Float): DengRowOrder {
    if (this.keys == keys) return this
    return DengRowOrder(keys, now, motion.shouldReveal(changedAt?.let { now - it }, durationScale))
  }
}

private class CommittedOrder(var value: DengRowOrder)

@Composable
internal fun rememberRowOrder(
  section: DengUiSection, motion: DengUiMotion?, durationScale: Float,
  clock: () -> Long = { android.os.SystemClock.uptimeMillis() },
): DengRowOrder? {
  if (motion == null || !motion.shouldReveal(null, durationScale)) return null
  val ids = remember(section.items) {
    section.items.mapIndexed { i, item -> item::class to item.slotKey(i) }
  }
  val last = remember(section.id, motion, durationScale) { CommittedOrder(DengRowOrder(ids)) }
  val next = remember(last, ids) { last.value.next(ids, motion, clock(), durationScale) }
  if (next !== last.value) SideEffect { last.value = next }
  return next
}

@Composable
internal fun DengRowOrder?.entering(): Boolean {
  // Inside WithItemKey, only newly inserted items acquire this timestamp.
  val insertedAt = remember { this?.changedAt }
  return this?.reveal == true && insertedAt == changedAt
}

private fun DengUiMotion.layer(progress: Animatable<Float, androidx.compose.animation.core.AnimationVector1D>) =
  Modifier.graphicsLayer {
    val p = progress.value
    alpha = opacity(p)
    translationY = offsetY(p) * density
    scaleX = scaleAt(p)
    scaleY = scaleX
  }

@Composable
internal fun revealTransform(motion: DengUiMotion, entering: Boolean): Modifier {
  if (!entering) return Modifier
  val progress = remember(motion) { Animatable(0f) }
  var finished by remember(motion) { mutableStateOf(false) }
  LaunchedEffect(progress) {
    progress.animateTo(1f, tween(motion.ms, easing = motion.easing))
    finished = true
  }
  return if (finished) Modifier else motion.layer(progress)
}

private class CommittedValue<T>(var value: T) {
  var changedAt: Long? = null
}

// Only launch an animation when the committed value actually needs one.
// An interrupted reveal leaves composition and cancels its effect immediately.
@Composable
internal fun <T> rememberValueReveal(
  text: T, motion: DengUiMotion, scale: Float,
  clock: () -> Long = { android.os.SystemClock.uptimeMillis() },
): Boolean {
  val last = remember(motion, scale) { CommittedValue(text) }
  val now = remember(last, text) { if (last.value == text) null else clock() }
  val reveal = remember(last, text) {
    now != null && motion.shouldReveal(last.changedAt?.let { now - it }, scale)
  }
  if (now != null && last.value != text) SideEffect {
    last.value = text
    last.changedAt = now
  }
  return reveal
}

// Animate one layer, never a stack of old and new accessible text nodes.
@Composable
private fun DengValueText(text: String, style: TextStyle, color: Color = Color.Unspecified) {
  val motion = LocalMotion.current
  if (motion == null || !motion.shouldReveal(null)) {
    Text(text, style = style, color = color)
    return
  }
  val reveal = rememberValueReveal(text, motion, LocalDurationScale.current)
  val transform = if (reveal) key(text) { revealTransform(motion, true) } else Modifier
  Text(text, modifier = transform, style = style, color = color)
}

@Immutable
data class DengUiPresentation(
  val id: String,
  val dismissal: DengUiAction,
  val split: Boolean = false,
  val placement: String? = null,
) {
  companion object {
    fun fromJson(obj: JSONObject): DengUiPresentation? {
      val id = (obj.opt("id") as? String)?.takeIf { it.isNotEmpty() } ?: return null
      val event = obj.optJSONObject("on_dismiss") ?: return null
      if (event.length() != 1 || !event.has("event")) return null
      val split = if (!obj.has("split")) false else obj.opt("split") as? Boolean ?: return null
      val placement = if (!obj.has("placement") || obj.isNull("placement")) null else {
        val p = obj.opt("placement") as? String ?: return null
        if (p == "modal" || p == "bottom" || p == "fullscreen") p else return null
      }
      return DengUiPresentation(id, DengUiAction(event, null, false, null), split, placement)
    }
  }
}

@Immutable
data class DengUiNavEntry(
  val id: String,
  val title: DengUiText,
  val sections: List<DengUiSection>,
) {
  companion object {
    fun fromJson(obj: JSONObject): DengUiNavEntry = DengUiNavEntry(
      id = obj.getString("id").also { require(it.isNotEmpty()) },
      title = DengUiText.fromJson(obj.getJSONObject("title")),
      sections = obj.optJSONArray("sections").toList { DengUiSection.fromJson(it) },
    )
  }
}

@Immutable
data class DengUiNavStack(
  val entries: List<DengUiNavEntry>,
  val onPop: DengUiAction,
) {
  companion object {
    fun fromJson(obj: JSONObject): DengUiNavStack {
      val entries = obj.optJSONArray("entries").toList { DengUiNavEntry.fromJson(it) }
      require(entries.size <= 32) { "Too many nav_stack entries" }
      return DengUiNavStack(
        entries = entries,
        onPop = DengUiAction.fromJson(obj.getJSONObject("on_pop")),
      )
    }
  }
}

@Immutable
data class DengUiPopover(
  val id: String,
  val anchorId: String,
  val edge: String,
  val sections: List<DengUiSection>,
  val onDismiss: DengUiAction,
) {
  companion object {
    fun fromJson(obj: JSONObject): DengUiPopover {
      val id = obj.getString("id").also { require(it.isNotEmpty()) }
      val anchorId = obj.getString("anchor_id").also { require(it.isNotEmpty()) }
      val edge = obj.optString("edge", "bottom").also {
        require(it in setOf("top", "bottom", "leading", "trailing")) { "Invalid popover edge: $it" }
      }
      return DengUiPopover(
        id = id,
        anchorId = anchorId,
        edge = edge,
        sections = obj.optJSONArray("sections").toList { DengUiSection.fromJson(it) },
        onDismiss = DengUiAction.fromJson(obj.getJSONObject("on_dismiss")),
      )
    }
  }
}

@Immutable
data class DengUiLabels(val done: String, val cancel: String, val retry: String)

@Immutable
data class DengUiScreen(
  val id: String,
  val title: DengUiText,
  val titleMode: DengUiTitleMode,
  val sections: List<DengUiSection>,
  val sheets: List<DengUiSheet>,
  val style: DengUiStyle? = null,
  val layout: List<DengUiGroup>? = null,
  val sheetRows: Map<String, String> = emptyMap(),
  val rowSource: String? = null,
  val presentation: DengUiPresentation? = null,
  val selectedRow: String? = null,
  val navigation: DengUiNavigation? = null,
  val route: DengRoutePath? = null,
  val allowsExit: Boolean = false,
  val motionTheme: DengMotionTheme? = null,
  val labels: DengUiLabels? = null,
  val refresh: DengUiRefresh? = null,
  val toast: DengUiToast? = null,
  val search: DengUiSearch? = null,
  val focus: DengUiFocus? = null,
  val scrollTo: DengUiScrollTarget? = null,
  val shortcuts: List<DengUiShortcut> = emptyList(),
  val floatingBars: DengUiFloatingBars? = null,
  val navStack: DengUiNavStack? = null,
  val popover: DengUiPopover? = null,
) {
  internal val requestedSheet: String?
    get() = presentation?.id?.takeIf { id -> sheets.any { it.id == id } }

  internal val inlineDetail: String?
    get() = if (style != null && presentation?.split == true) requestedSheet else null

  internal fun dismissalEvent(id: String): JSONObject? =
    if (requestedSheet == id) presentation?.dismissal?.eventJson else null

  internal fun groups(width: Float, scale: Float, reduceMotion: Boolean = false): List<DengUiSectionGroup> {
    val s = style ?: return emptyList()
    val first = (if (destinations() == null) 0 else 1) + (if (barPlacement()?.toolbar == null) 0 else 1)
    if (sections.size <= first) return emptyList()
    val animated = !reduceMotion && s.motionMs > 0
    fun fallback() = listOf(DengUiSectionGroup(
      sections.subList(first, sections.size), minOf(sections.size - first, s.columns(width, scale)),
      if (animated) DengUiMotion(s.motionMs, "EaseOut", true, 0, 100) else null,
    ))
    val specs = layout ?: return fallback()
    var start = first
    val groups = ArrayList<DengUiSectionGroup>()
    for (i in first until specs.size) {
      val group = specs[i]
      if (!group.valid || group.count > sections.size - start) return fallback()
      val end = start + group.count
      groups.add(DengUiSectionGroup(sections.subList(start, end), s.columns(width, scale, group),
        group.motion.takeIf { animated && it.ms > 0 }))
      start = end
    }
    return if (start == sections.size) groups else fallback()
  }

  companion object {
    val Empty = DengUiScreen(
      id = "",
      title = DengUiText.Literal(""),
      titleMode = DengUiTitleMode.Large,
      sections = emptyList(),
      sheets = emptyList(),
    )

    fun fromJson(obj: JSONObject): DengUiScreen = DengUiScreen(
      id = obj.optString("id", ""),
      title = DengUiText.fromJson(obj.getJSONObject("title")),
      titleMode = DengUiTitleMode.fromWire(obj.optString("title_mode", "large")),
      sections = obj.optJSONArray("sections").toList { DengUiSection.fromJson(it) },
      sheets = obj.optJSONArray("sheets").toList { DengUiSheet.fromJson(it) },
      style = obj.optJSONObject("style")?.let { DengUiStyle.fromJson(it) },
      layout = obj.optJSONArray("layout")?.toList { DengUiGroup.fromJson(it) },
      sheetRows = obj.optJSONObject("sheet_rows")?.let { sources ->
        sources.keys().asSequence().associateWith { sources.getString(it) }
      }.orEmpty(),
      rowSource = (obj.opt("row_source") as? String)?.takeIf { it.isNotEmpty() },
      selectedRow = (obj.opt("selected_row") as? String)?.takeIf { it.isNotBlank() },
      presentation = obj.optJSONObject("presentation")?.let(DengUiPresentation::fromJson),
      labels = obj.optJSONObject("labels")?.let {
        DengUiLabels(it.getString("done"), it.getString("cancel"), it.getString("retry"))
      },
      floatingBars = obj.optJSONObject("floating_bars")?.let {
        DengUiFloatingBars(it.opt("navigation") as? String, it.opt("toolbar") as? String)
      },
      navigation = obj.optJSONObject("navigation")?.let {
        DengUiNavigation(
          it.opt("section") as? String ?: return@let null,
          it.opt("selected") as? String ?: return@let null,
          it.exactInt("rail_width") ?: return@let null,
          it.opt("style") as? String,
          it.optJSONArray("destinations")?.let { ids -> List(ids.length()) { i -> ids.getString(i) } },
        )
      },
      route = obj.optJSONObject("route")?.let(DengRoutePath::read),
      allowsExit = obj.optBoolean("allows_exit", false),
      motionTheme = obj.optJSONObject("motion_theme")?.let(::DengMotionTheme),
      refresh = obj.optJSONObject("refresh")?.let { DengUiRefresh.fromJson(it) },
      toast = obj.optJSONObject("toast")?.let { DengUiToast.fromJson(it) },
      search = when {
        !obj.has("search") || obj.isNull("search") -> null
        else -> {
          val raw = obj.optJSONObject("search") ?: throw IllegalArgumentException("Invalid UiScreen.search")
          DengUiSearch.fromJson(raw)
        }
      },
      focus = when {
        !obj.has("focus") || obj.isNull("focus") -> null
        else -> {
          val raw = obj.optJSONObject("focus") ?: throw IllegalArgumentException("Invalid UiScreen.focus")
          DengUiFocus.fromJson(raw)
        }
      },
      scrollTo = when {
        !obj.has("scroll_to") || obj.isNull("scroll_to") -> null
        else -> {
          val raw = obj.optJSONObject("scroll_to") ?: throw IllegalArgumentException("Invalid UiScreen.scroll_to")
          DengUiScrollTarget.fromJson(raw)
        }
      },
      shortcuts = when {
        !obj.has("shortcuts") || obj.isNull("shortcuts") -> emptyList()
        else -> {
          val arr = obj.optJSONArray("shortcuts") ?: throw IllegalArgumentException("Invalid UiScreen.shortcuts")
          if (arr.length() > 32) throw IllegalArgumentException("Too many page shortcuts")
          val out = ArrayList<DengUiShortcut>(arr.length())
          val seen = HashSet<String>(arr.length())
          for (i in 0 until arr.length()) {
            val raw = arr.optJSONObject(i) ?: throw IllegalArgumentException("Invalid shortcut item")
            val sc = DengUiShortcut.fromJson(raw)
            if (!seen.add(sc.id)) throw IllegalArgumentException("Duplicate shortcut id: ${sc.id}")
            out.add(sc)
          }
          out
        }
      },
      navStack = if (!obj.has("nav_stack") || obj.isNull("nav_stack")) null
        else obj.optJSONObject("nav_stack")?.let(DengUiNavStack::fromJson)
          ?: throw IllegalArgumentException("Invalid UiScreen.nav_stack"),
      popover = if (!obj.has("popover") || obj.isNull("popover")) null
        else obj.optJSONObject("popover")?.let(DengUiPopover::fromJson)
          ?: throw IllegalArgumentException("Invalid UiScreen.popover"),
    )
  }

  internal fun applyValuesPatch(values: JSONObject): DengUiScreen {
    val nextTitle = if (values.has("\$title")) {
      decodeCompactUiText(values.get("\$title")) ?: title
    } else title
    val nextSelectedRow = if (values.has("\$selected_row")) {
      val raw = values.get("\$selected_row")
      if (raw === JSONObject.NULL) null else (raw as? String)?.takeIf { it.isNotBlank() } ?: selectedRow
    } else selectedRow
    val nextToast = if (values.has("\$toast")) {
      val raw = values.get("\$toast")
      if (raw === JSONObject.NULL) null else (raw as? JSONObject)?.let { DengUiToast.fromJson(it) } ?: toast
    } else toast
    val nextFocus = if (values.has("\$focus")) {
      val raw = values.get("\$focus")
      if (raw === JSONObject.NULL) null else (raw as? JSONObject)?.let { runCatching { DengUiFocus.fromJson(it) }.getOrNull() } ?: focus
    } else focus
    val nextScrollTo = if (values.has("\$scroll_to")) {
      val raw = values.get("\$scroll_to")
      if (raw === JSONObject.NULL) null else (raw as? JSONObject)?.let { runCatching { DengUiScrollTarget.fromJson(it) }.getOrNull() } ?: scrollTo
    } else scrollTo

    fun patchItems(items: List<DengUiItem>): List<DengUiItem> = items.map { item ->
      when (item) {
        is DengUiItem.Row -> {
          val id = item.id
          val t = if (values.has(id)) decodeCompactUiText(values.get(id)) ?: item.title else item.title
          val sub = if (values.has("$id.\$subtitle")) decodeCompactOptUiText(values.get("$id.\$subtitle"), item.subtitle) else item.subtitle
          val valTxt = if (values.has("$id.\$value")) decodeCompactOptUiText(values.get("$id.\$value"), item.value) else item.value
          if (t == item.title && sub == item.subtitle && valTxt == item.value) item
          else item.copy(title = t, subtitle = sub, value = valTxt)
        }
        is DengUiItem.Slider -> {
          val id = item.id
          val v = if (values.has(id) && values.get(id) is Number) (values.get(id) as Number).toDouble() else item.value
          val lbl = if (values.has("$id.\$label")) decodeCompactOptUiText(values.get("$id.\$label"), item.label) else item.label
          if (v == item.value && lbl == item.label) item else item.copy(value = v, label = lbl)
        }
        is DengUiItem.TextField -> {
          val v = if (values.has(item.id) && values.get(item.id) is String) values.getString(item.id) else item.value
          val err = if (values.has("${item.id}.\$error")) decodeCompactOptUiText(values.get("${item.id}.\$error"), item.error) else item.error
          if (v == item.value && err == item.error) item else item.copy(value = v, error = err)
        }
        is DengUiItem.SearchPicker -> {
          val sel = if (values.has(item.id)) {
            val raw = values.get(item.id)
            if (raw === JSONObject.NULL) null
            else if (raw is String) raw
            else item.selected
          } else item.selected
          if (sel == item.selected) item else item.copy(selected = sel)
        }
        is DengUiItem.DatePicker -> {
          val v = if (values.has(item.id) && values.get(item.id) is String) values.getString(item.id) else item.value
          if (v == item.value) item else item.copy(value = v)
        }
        is DengUiItem.Toggle -> {
          val c = if (values.has(item.id) && values.get(item.id) is Boolean) values.getBoolean(item.id) else item.checked
          if (c == item.checked) item else item.copy(checked = c)
        }
        is DengUiItem.Progress -> {
          val p = values.optJSONObject(item.id) ?: return@map item
          val completed = if (p.has("completed")) {
            if (p.isNull("completed")) null else (p.opt("completed") as? Number)?.toInt() ?: item.completed
          } else item.completed
          val label = if (p.has("label")) decodeCompactUiText(p.get("label")) ?: item.label else item.label
          if (completed == item.completed && label == item.label) item else item.copy(completed = completed, label = label)
        }
        else -> item
      }
    }

    fun applyListOps(items: List<DengUiItem>, ops: JSONArray): List<DengUiItem> {
      val out = items.toMutableList()
      for (i in 0 until ops.length()) {
        val opObj = ops.optJSONObject(i) ?: continue
        when (opObj.optString("op", "")) {
          "remove" -> {
            val targetId = opObj.optString("id", "")
            if (targetId.isEmpty()) continue
            val idx = out.indexOfFirst { it.itemKey == targetId }
            if (idx >= 0) out.removeAt(idx)
          }
          "move" -> {
            val targetId = opObj.optString("id", "")
            val rawIdx = opObj.opt("index") as? Number ?: continue
            val d = rawIdx.toDouble()
            if (targetId.isEmpty() || !d.isFinite() || kotlin.math.floor(d) != d) continue
            val newIdx = d.toInt()
            val oldIdx = out.indexOfFirst { it.itemKey == targetId }
            if (oldIdx < 0 || newIdx < 0 || newIdx >= out.size) continue
            val moved = out.removeAt(oldIdx)
            out.add(newIdx, moved)
          }
          "insert" -> {
            val rawIdx = opObj.opt("index") as? Number ?: continue
            val d = rawIdx.toDouble()
            val rawItem = opObj.optJSONObject("item") ?: continue
            if (!d.isFinite() || kotlin.math.floor(d) != d) continue
            val decoded = runCatching { DengUiItem.fromJson(rawItem) }.getOrNull() ?: continue
            val newId = decoded.itemKey ?: continue
            val idx = d.toInt()
            if (idx < 0 || idx > out.size || out.any { it.itemKey == newId }) continue
            out.add(idx, decoded)
          }
        }
      }
      return out
    }
    val listOpsMap: Map<Pair<String?, String>, JSONArray>? = values.optJSONArray("\$lists")?.let { arr ->
      if (arr.length() == 0) null
      else buildMap {
        for (i in 0 until arr.length()) {
          val e = arr.optJSONObject(i) ?: continue
          val secId = e.optString("section", "")
          val ops = e.optJSONArray("ops") ?: continue
          if (secId.isEmpty()) continue
          val sheetId = if (e.isNull("sheet")) null else e.optString("sheet", "").takeIf { it.isNotEmpty() }
          put(sheetId to secId, ops)
        }
      }.ifEmpty { null }
    }

    val nextSections = sections.map { sec ->
      val baseItems = listOpsMap?.get(null to sec.id)?.let { applyListOps(sec.items, it) } ?: sec.items
      sec.copy(items = patchItems(baseItems))
    }
    val nextSheets = sheets.map { sheet ->
      val sheetId = sheet.id.takeIf { it.isNotEmpty() }
      sheet.copy(sections = sheet.sections.map { sec ->
        val baseItems = listOpsMap?.get(sheetId to sec.id)?.let { applyListOps(sec.items, it) } ?: sec.items
        sec.copy(items = patchItems(baseItems))
      })
    }
    return copy(
      title = nextTitle,
      sections = nextSections,
      sheets = nextSheets,
      selectedRow = nextSelectedRow,
      toast = nextToast,
      focus = nextFocus,
      scrollTo = nextScrollTo,
    )
  }

  internal fun applyBinaryPatch(patch: DengBinaryValuesPatch): DengUiScreen {
    var nextTitle = title
    var nextSelectedRow = selectedRow
    var nextToast = toast
    var nextFocus = focus
    var nextScrollTo = scrollTo
    val listPatches = ArrayList<DengBinaryListSectionPatch>()
    val titles = HashMap<String, DengUiText>()
    val subtitles = HashMap<String, DengUiText?>()
    val valueTexts = HashMap<String, DengUiText?>()
    val numbers = HashMap<String, Double>()
    val labelsMap = HashMap<String, DengUiText?>()
    val stringsMap = HashMap<String, String>()
    val errorsMap = HashMap<String, DengUiText?>()
    val choicesMap = HashMap<String, String?>()
    val boolsMap = HashMap<String, Boolean>()
    val progressMap = HashMap<String, Pair<Int?, DengUiText>>()

    for (op in patch.ops) {
      when (op) {
        is DengBinaryPatchOp.ScreenTitle -> nextTitle = op.title
        is DengBinaryPatchOp.SelectedRow -> nextSelectedRow = op.id
        is DengBinaryPatchOp.Toast -> nextToast = op.toast
        is DengBinaryPatchOp.Focus -> nextFocus = op.focus
        is DengBinaryPatchOp.ScrollTo -> nextScrollTo = op.target
        is DengBinaryPatchOp.SlotTitle -> titles[op.id] = op.title
        is DengBinaryPatchOp.SlotSubtitle -> subtitles[op.id] = op.subtitle
        is DengBinaryPatchOp.SlotValueText -> valueTexts[op.id] = op.value
        is DengBinaryPatchOp.SlotNumber -> numbers[op.id] = op.value
        is DengBinaryPatchOp.SlotLabelText -> labelsMap[op.id] = op.label
        is DengBinaryPatchOp.SlotString -> stringsMap[op.id] = op.value
        is DengBinaryPatchOp.SlotErrorText -> errorsMap[op.id] = op.error
        is DengBinaryPatchOp.SlotChoice -> choicesMap[op.id] = op.value
        is DengBinaryPatchOp.SlotBool -> boolsMap[op.id] = op.value
        is DengBinaryPatchOp.SlotProgress -> progressMap[op.id] = op.completed to op.label
        is DengBinaryPatchOp.ListOps -> listPatches.add(op.patch)
      }
    }

    fun applyListOps(items: List<DengUiItem>, ops: List<DengBinaryListOp>): List<DengUiItem> {
      val out = items.toMutableList()
      for (lop in ops) {
        when (lop) {
          is DengBinaryListOp.Remove -> {
            val idx = out.indexOfFirst { it.itemKey == lop.id }
            if (idx >= 0) out.removeAt(idx)
          }
          is DengBinaryListOp.Move -> {
            val oldIdx = out.indexOfFirst { it.itemKey == lop.id }
            if (oldIdx >= 0 && lop.index in out.indices) {
              val moved = out.removeAt(oldIdx)
              out.add(lop.index, moved)
            }
          }
          is DengBinaryListOp.Insert -> {
            val newId = lop.item.itemKey
            if (newId != null && lop.index in 0..out.size && out.none { it.itemKey == newId }) {
              out.add(lop.index, lop.item)
            }
          }
        }
      }
      return out
    }

    val hasLeafEdits = titles.isNotEmpty() || subtitles.isNotEmpty() || valueTexts.isNotEmpty() ||
      numbers.isNotEmpty() || labelsMap.isNotEmpty() || stringsMap.isNotEmpty() ||
      errorsMap.isNotEmpty() || choicesMap.isNotEmpty() || boolsMap.isNotEmpty() ||
      progressMap.isNotEmpty()

    fun patchItems(items: List<DengUiItem>): List<DengUiItem> {
      if (!hasLeafEdits) return items
      return items.map { item ->
        when (item) {
          is DengUiItem.Row -> {
            val t = titles[item.id] ?: item.title
            val s = if (subtitles.containsKey(item.id)) subtitles[item.id] else item.subtitle
            val v = if (valueTexts.containsKey(item.id)) valueTexts[item.id] else item.value
            if (t == item.title && s == item.subtitle && v == item.value) item
            else item.copy(title = t, subtitle = s, value = v)
          }
          is DengUiItem.Slider -> {
            val n = numbers[item.id] ?: item.value
            val l = if (labelsMap.containsKey(item.id)) labelsMap[item.id] else item.label
            if (n == item.value && l == item.label) item else item.copy(value = n, label = l)
          }
          is DengUiItem.TextField -> {
            val v = stringsMap[item.id] ?: item.value
            val e = if (errorsMap.containsKey(item.id)) errorsMap[item.id] else item.error
            if (v == item.value && e == item.error) item else item.copy(value = v, error = e)
          }
          is DengUiItem.SearchPicker -> {
            val sel = if (choicesMap.containsKey(item.id)) choicesMap[item.id] else item.selected
            if (sel == item.selected) item else item.copy(selected = sel)
          }
          is DengUiItem.DatePicker -> {
            val v = stringsMap[item.id] ?: item.value
            if (v == item.value) item else item.copy(value = v)
          }
          is DengUiItem.Toggle -> {
            val b = boolsMap[item.id] ?: item.checked
            if (b == item.checked) item else item.copy(checked = b)
          }
          is DengUiItem.Progress -> {
            val pair = progressMap[item.id] ?: return@map item
            item.copy(completed = pair.first, label = pair.second)
          }
          else -> item
        }
      }
    }

    val nextSections = sections.map { sec ->
      val lp = listPatches.firstOrNull { it.sheetId == null && it.sectionId == sec.id }
      val baseItems = if (lp != null) applyListOps(sec.items, lp.ops) else sec.items
      sec.copy(items = patchItems(baseItems))
    }
    val nextSheets = sheets.map { sheet ->
      val sid = sheet.id.takeIf { it.isNotEmpty() }
      sheet.copy(sections = sheet.sections.map { sec ->
        val lp = listPatches.firstOrNull { it.sheetId == sid && it.sectionId == sec.id }
        val baseItems = if (lp != null) applyListOps(sec.items, lp.ops) else sec.items
        sec.copy(items = patchItems(baseItems))
      })
    }
    return copy(
      title = nextTitle,
      sections = nextSections,
      sheets = nextSheets,
      selectedRow = nextSelectedRow,
      toast = nextToast,
      focus = nextFocus,
      scrollTo = nextScrollTo,
    )
  }
}

internal fun decodeCompactUiText(raw: Any?): DengUiText? = when (raw) {
  is String -> DengUiText.Literal(raw)
  is JSONObject -> runCatching { DengUiText.fromJson(raw) }.getOrNull()
  else -> null
}

internal fun decodeCompactOptUiText(raw: Any?, fallback: DengUiText?): DengUiText? {
  if (raw == null || raw === JSONObject.NULL) return null
  return decodeCompactUiText(raw) ?: fallback
}

@Stable
class DengSlotCell {
  var title by mutableStateOf<DengUiText?>(null)
  var subtitle by mutableStateOf<DengUiText?>(null)
  var valueText by mutableStateOf<DengUiText?>(null)
  var numberValue by mutableStateOf<Double?>(null)
  var labelText by mutableStateOf<DengUiText?>(null)
  var stringValue by mutableStateOf<String?>(null)
  var boolValue by mutableStateOf<Boolean?>(null)
  var progressCompleted by mutableStateOf<Int?>(null)
  var progressLabel by mutableStateOf<DengUiText?>(null)
  var errorText by mutableStateOf<DengUiText?>(null)
  var hasErrorText by mutableStateOf(false)
  var choiceValue by mutableStateOf<String?>(null)
  var hasChoiceValue by mutableStateOf(false)

  internal fun reset() {
    title = null
    subtitle = null
    valueText = null
    numberValue = null
    labelText = null
    stringValue = null
    boolValue = null
    progressCompleted = null
    progressLabel = null
    hasErrorText = false
    errorText = null
    hasChoiceValue = false
    choiceValue = null
  }
}

@Stable
class DengSlotStore {
  val titleCell = DengSlotCell()
  var hasTransient by mutableStateOf(false)
  var selectedRow by mutableStateOf<String?>(null)
  var toast by mutableStateOf<DengUiToast?>(null)
  var focus by mutableStateOf<DengUiFocus?>(null)
  var scrollTo by mutableStateOf<DengUiScrollTarget?>(null)
  private val cells = mutableMapOf<String, DengSlotCell>()

  fun cell(id: String): DengSlotCell = cells.getOrPut(id) { DengSlotCell() }

  fun reset() {
    titleCell.reset()
    hasTransient = false
    selectedRow = null
    toast = null
    focus = null
    scrollTo = null
    cells.values.forEach { it.reset() }
  }

  fun syncFrom(screen: DengUiScreen) {
    titleCell.title = screen.title
    hasTransient = true
    selectedRow = screen.selectedRow
    toast = screen.toast
    focus = screen.focus
    scrollTo = screen.scrollTo
    fun syncSections(sections: List<DengUiSection>) {
      for (section in sections) {
        for (item in section.items) {
          when (item) {
            is DengUiItem.Row -> {
              val c = cell(item.id)
              c.title = item.title
              c.subtitle = item.subtitle
              c.valueText = item.value
            }
            is DengUiItem.Slider -> {
              val c = cell(item.id)
              c.numberValue = item.value
              c.labelText = item.label
            }
            is DengUiItem.TextField -> {
              val c = cell(item.id)
              c.stringValue = item.value
              c.errorText = item.error
              c.hasErrorText = true
            }
            is DengUiItem.SearchPicker -> {
              val c = cell(item.id)
              c.choiceValue = item.selected
              c.hasChoiceValue = true
            }
            is DengUiItem.DatePicker -> cell(item.id).stringValue = item.value
            is DengUiItem.Toggle -> cell(item.id).boolValue = item.checked
            is DengUiItem.Progress -> {
              val c = cell(item.id)
              c.progressCompleted = item.completed
              c.progressLabel = item.label
            }
            else -> Unit
          }
        }
      }
    }
    syncSections(screen.sections)
    for (sheet in screen.sheets) {
      syncSections(sheet.sections)
    }
  }

  fun applyPatch(values: JSONObject) {
    val keys = values.keys()
    while (keys.hasNext()) {
      val key = keys.next()
      val raw = values.get(key)
      when {
        key == "\$title" -> decodeCompactUiText(raw)?.let { titleCell.title = it }
        key == "\$selected_row" -> {
          hasTransient = true
          selectedRow = if (raw === JSONObject.NULL) null else (raw as? String)?.takeIf { it.isNotBlank() }
        }
        key == "\$toast" -> {
          hasTransient = true
          toast = if (raw === JSONObject.NULL) null else (raw as? JSONObject)?.let { DengUiToast.fromJson(it) }
        }
        key == "\$focus" -> {
          hasTransient = true
          focus = if (raw === JSONObject.NULL) null else (raw as? JSONObject)?.let { runCatching { DengUiFocus.fromJson(it) }.getOrNull() }
        }
        key == "\$scroll_to" -> {
          hasTransient = true
          scrollTo = if (raw === JSONObject.NULL) null else (raw as? JSONObject)?.let { runCatching { DengUiScrollTarget.fromJson(it) }.getOrNull() }
        }
        key.endsWith(".\$subtitle") -> {
          val id = key.removeSuffix(".\$subtitle")
          val c = cell(id)
          c.subtitle = decodeCompactOptUiText(raw, c.subtitle)
        }
        key.endsWith(".\$value") -> {
          val id = key.removeSuffix(".\$value")
          val c = cell(id)
          c.valueText = decodeCompactOptUiText(raw, c.valueText)
        }
        key.endsWith(".\$label") -> {
          val id = key.removeSuffix(".\$label")
          val c = cell(id)
          c.labelText = decodeCompactOptUiText(raw, c.labelText)
        }
        key.endsWith(".\$error") -> {
          val id = key.removeSuffix(".\$error")
          val c = cell(id)
          c.errorText = decodeCompactOptUiText(raw, c.errorText)
          c.hasErrorText = true
        }
        else -> {
          val c = cell(key)
          when (raw) {
            JSONObject.NULL -> {
              c.choiceValue = null
              c.hasChoiceValue = true
            }
            is Boolean -> c.boolValue = raw
            is Number -> c.numberValue = raw.toDouble()
            is String -> {
              c.stringValue = raw
              c.choiceValue = raw
              c.hasChoiceValue = true
              c.title = DengUiText.Literal(raw)
            }
            is JSONObject -> {
              if (raw.has("completed") || raw.has("label")) {
                if (raw.has("completed")) {
                  c.progressCompleted = if (raw.isNull("completed")) null else (raw.opt("completed") as? Number)?.toInt()
                }
                if (raw.has("label")) {
                  decodeCompactUiText(raw.get("label"))?.let { c.progressLabel = it }
                }
              } else if (raw.has("kind")) {
                decodeCompactUiText(raw)?.let { c.title = it }
              }
            }
          }
        }
      }
    }
  }

  fun applyBinaryPatch(patch: DengBinaryValuesPatch) {
    for (op in patch.ops) {
      when (op) {
        is DengBinaryPatchOp.ScreenTitle -> titleCell.title = op.title
        is DengBinaryPatchOp.SelectedRow -> {
          hasTransient = true
          selectedRow = op.id
        }
        is DengBinaryPatchOp.Toast -> {
          hasTransient = true
          toast = op.toast
        }
        is DengBinaryPatchOp.Focus -> {
          hasTransient = true
          focus = op.focus
        }
        is DengBinaryPatchOp.ScrollTo -> {
          hasTransient = true
          scrollTo = op.target
        }
        is DengBinaryPatchOp.SlotTitle -> cell(op.id).title = op.title
        is DengBinaryPatchOp.SlotSubtitle -> cell(op.id).subtitle = op.subtitle
        is DengBinaryPatchOp.SlotValueText -> cell(op.id).valueText = op.value
        is DengBinaryPatchOp.SlotNumber -> cell(op.id).numberValue = op.value
        is DengBinaryPatchOp.SlotLabelText -> cell(op.id).labelText = op.label
        is DengBinaryPatchOp.SlotString -> cell(op.id).stringValue = op.value
        is DengBinaryPatchOp.SlotErrorText -> {
          val c = cell(op.id)
          c.errorText = op.error
          c.hasErrorText = true
        }
        is DengBinaryPatchOp.SlotChoice -> {
          val c = cell(op.id)
          c.choiceValue = op.value
          c.hasChoiceValue = true
        }
        is DengBinaryPatchOp.SlotBool -> cell(op.id).boolValue = op.value
        is DengBinaryPatchOp.SlotProgress -> {
          val c = cell(op.id)
          c.progressCompleted = op.completed
          c.progressLabel = op.label
        }
        is DengBinaryPatchOp.ListOps -> Unit
      }
    }
  }
}

internal val LocalDengSlots = staticCompositionLocalOf<DengSlotStore?> { null }
internal val LocalDengCustomSlot = staticCompositionLocalOf<((DengCustomSlot) -> (@Composable () -> Unit)?)?> { null }

internal class DengFocusRegistry {
  private val requesters = mutableMapOf<String, FocusRequester>()
  private var pending: DengUiFocus? = null
  private var lastConsumed: DengUiFocus? = null
  private val focusedIds = mutableSetOf<String>()

  val isTextInputFocused: Boolean get() = focusedIds.isNotEmpty()

  fun register(id: String, requester: FocusRequester) {
    requesters[id] = requester
  }

  fun unregister(id: String, requester: FocusRequester) {
    if (requesters[id] === requester) {
      requesters.remove(id)
    }
    focusedIds.remove(id)
  }

  fun setFocused(id: String, focused: Boolean) {
    if (focused) focusedIds.add(id) else focusedIds.remove(id)
  }

  fun dispatch(focus: DengUiFocus?) {
    if (focus == null || focus == lastConsumed) return
    val requester = requesters[focus.id]
    if (requester != null) {
      lastConsumed = focus
      pending = null
      runCatching { requester.requestFocus() }
    } else {
      pending = focus
    }
  }

  fun flushPending(id: String, requester: FocusRequester) {
    val target = pending ?: return
    if (target.id == id && target != lastConsumed && requesters[id] === requester) {
      lastConsumed = target
      pending = null
      runCatching { requester.requestFocus() }
    }
  }
}

internal val LocalDengFocusRegistry = compositionLocalOf<DengFocusRegistry?> { null }

internal fun shortcutKeyMatches(wireKey: String, key: Key): Boolean = when (wireKey) {
  "a" -> key == Key.A
  "b" -> key == Key.B
  "c" -> key == Key.C
  "d" -> key == Key.D
  "e" -> key == Key.E
  "f" -> key == Key.F
  "g" -> key == Key.G
  "h" -> key == Key.H
  "i" -> key == Key.I
  "j" -> key == Key.J
  "k" -> key == Key.K
  "l" -> key == Key.L
  "m" -> key == Key.M
  "n" -> key == Key.N
  "o" -> key == Key.O
  "p" -> key == Key.P
  "q" -> key == Key.Q
  "r" -> key == Key.R
  "s" -> key == Key.S
  "t" -> key == Key.T
  "u" -> key == Key.U
  "v" -> key == Key.V
  "w" -> key == Key.W
  "x" -> key == Key.X
  "y" -> key == Key.Y
  "z" -> key == Key.Z
  "0" -> key == Key.Zero
  "1" -> key == Key.One
  "2" -> key == Key.Two
  "3" -> key == Key.Three
  "4" -> key == Key.Four
  "5" -> key == Key.Five
  "6" -> key == Key.Six
  "7" -> key == Key.Seven
  "8" -> key == Key.Eight
  "9" -> key == Key.Nine
  "enter" -> key == Key.Enter || key == Key.NumPadEnter
  "escape" -> key == Key.Escape
  "slash" -> key == Key.Slash
  "backspace" -> key == Key.Backspace
  "tab" -> key == Key.Tab
  else -> false
}

internal fun matchesDengShortcut(
  shortcut: DengUiShortcut,
  key: Key,
  isCtrl: Boolean,
  isMeta: Boolean,
  isShift: Boolean,
  isAlt: Boolean,
  textInputFocused: Boolean,
): Boolean {
  val wantPrimary = DengUiKeyModifier.Primary in shortcut.modifiers
  val wantShift = DengUiKeyModifier.Shift in shortcut.modifiers
  val wantAlt = DengUiKeyModifier.Alt in shortcut.modifiers
  if (textInputFocused && !shortcut.allowInInput && !wantPrimary) return false
  val hasPrimary = isCtrl || isMeta
  return hasPrimary == wantPrimary &&
    isShift == wantShift &&
    isAlt == wantAlt &&
    shortcutKeyMatches(shortcut.key, key)
}

internal class DengSliderThrottle(
  private val intervalNanos: Long = 32_000_000L,
  private val clock: () -> Long = System::nanoTime,
  private val scope: CoroutineScope? = null,
  private val onSend: (Double) -> Unit,
) {
  private var hasSent = false
  private var sentValue = 0.0
  private var latestValue = 0.0
  private var lastSentAt = 0L
  private var pendingJob: Job? = null

  fun onInput(value: Double) {
    latestValue = value
    val elapsed = clock() - lastSentAt
    if (!hasSent || elapsed >= intervalNanos) {
      pendingJob?.cancel()
      pendingJob = null
      if (!hasSent || value != sentValue) deliver(value)
    } else if (pendingJob == null && scope != null) {
      val waitMs = ((intervalNanos - elapsed) / 1_000_000L).coerceAtLeast(1L)
      pendingJob = scope.launch {
        delay(waitMs)
        pendingJob = null
        if (!hasSent || latestValue != sentValue) deliver(latestValue)
      }
    }
  }

  fun flush(value: Double? = null) {
    pendingJob?.cancel()
    pendingJob = null
    val next = value ?: latestValue
    latestValue = next
    if (!hasSent || next != sentValue) deliver(next)
  }

  fun syncExternal(value: Double) {
    pendingJob?.cancel()
    pendingJob = null
    latestValue = value
    sentValue = value
    hasSent = false
  }

  private fun deliver(value: Double) {
    sentValue = value
    latestValue = value
    hasSent = true
    lastSentAt = clock()
    onSend(value)
  }
}

// JSONObject.getInt/optInt accept strings, truncate fractions and wrap
// large longs. Use the same integer domain as the MoonBit wire decoder.
private fun JSONObject.exactInt(key: String): Int? {
  val number = opt(key) as? Number ?: return null
  val integer = number.toInt()
  return integer.takeIf { it.toDouble() == number.toDouble() }
}

private inline fun <T> JSONArray?.toList(map: (JSONObject) -> T): List<T> {
  if (this == null) return emptyList()
  val out = ArrayList<T>(length())
  for (i in 0 until length()) {
    val item = optJSONObject(i)
    if (item != null) out.add(map(item))
  }
  return out
}

@Composable
internal fun DengUiTone.color(): Color = when (this) {
  DengUiTone.Default -> MaterialTheme.colorScheme.onSurface
  DengUiTone.Secondary -> MaterialTheme.colorScheme.onSurfaceVariant
  DengUiTone.Accent -> MaterialTheme.colorScheme.primary
  DengUiTone.Destructive -> MaterialTheme.colorScheme.error
  DengUiTone.Positive -> LocalPalette.current?.accent ?: Color(0xFF1E8E5A)
  DengUiTone.Warning -> Color(0xFFD97706)
}

// Each paged action must refer to the current source, generation, slot and ID.
internal class DengRowCache(
  private val key: String,
  val count: Int,
  private val generation: Int,
  private val isCurrent: () -> Boolean = { true },
  val owner: Any = Any(),
  private val load: (offset: Int, limit: Int, generation: Int) -> JSONObject,
) {
  private val pages = linkedMapOf<Int, List<DengUiItem>>()
  private var closed = false

  fun close() {
    closed = true
    pages.clear()
  }

  fun active() = !closed && isCurrent()

  private fun accepts(item: DengUiItem, index: Int): Boolean {
    if (item !is DengUiItem.Row || item.id.isEmpty()) return false
    val action = item.action ?: return true
    if (action.openSheet != null || action.dismissSheet) return false
    if (item.tone == DengUiTone.Destructive && action.confirm?.destructive != true) return false
    action.confirm?.let { cfg ->
      if (cfg.title.resolve { key, _ -> key }.isBlank() ||
          cfg.confirmLabel.resolve { key, _ -> key }.isBlank()) return false
    }
    val event = action.eventJson ?: return false
    val ref = event.optJSONObject("\$dengui_row") ?: return false
    return event.length() == 1 && ref.length() == 4 && ref.opt("key") == key &&
      ref.opt("generation") == generation && ref.opt("index") == index && ref.opt("id") == item.id
  }

  fun row(index: Int, fresh: Boolean = false): DengUiItem? {
    if (!active() || index !in 0 until count || generation < 1) return null
    val offset = if (fresh) index else index / 16 * 16
    if (!fresh) pages[offset]?.let { return it[index - offset] }
    val size = if (fresh) 1 else minOf(16, count - offset)
    val rows = try {
      val reply = load(offset, size, generation)
      if (reply.opt("ok") != true || reply.opt("generation") != generation ||
        reply.opt("offset") != offset || reply.opt("total") != count) return null
      val items = reply.getJSONArray("items")
      if (items.length() != size) return null
      List(size) { i ->
        val raw = items.getJSONObject(i)
        if (raw.optString("kind") == "row" && !raw.isNull("action")) {
          val action = raw.getJSONObject("action")
          if (!action.isNull("open_sheet")) return@List raw
          if (!action.isNull("confirm") && action.getJSONObject("confirm").opt("destructive") !is Boolean) return null
        }
        val item = DengUiItem.fromJson(raw)
        if (!accepts(item, offset + i)) return null
        item
      }.let { parsed ->
        @Suppress("UNCHECKED_CAST")
        if (parsed.any { it !is DengUiItem }) return null else parsed as List<DengUiItem>
      }
    } catch (_: org.json.JSONException) {
      return null
    } catch (_: IllegalArgumentException) {
      return null
    }
    if (!active()) return null
    if (fresh) return rows.single()
    if (pages.size == 4) pages.remove(pages.keys.first())
    pages[offset] = rows
    return rows[index - offset]
  }
}

// Each dialog captures its own request. Replacing a page invalidates only
// confirmations from that page, leaving unrelated sheet controls alone.
internal class DengPendingAction(
  val action: DengUiAction,
  val rows: DengRowCache? = null,
  private val index: Int = -1,
) {
  fun matches(): Boolean {
    val source = rows ?: return true
    val item = source.row(index, fresh = true) as? DengUiItem.Row ?: return false
    val rowAction = item.action ?: return false
    // The cache checks key, generation, index and ID on every read.
    return !item.disabled && rowAction.confirm == action.confirm &&
      item.id == action.eventJson?.optJSONObject("\$dengui_row")?.opt("id")
  }
}
