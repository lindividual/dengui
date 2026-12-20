package ai.dengui.android

import androidx.activity.compose.BackHandler
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.EnterTransition
import androidx.compose.animation.core.CubicBezierEasing
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.scaleIn
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.gestures.detectDragGestures
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.material.icons.rounded.DragHandle
import androidx.compose.material.icons.rounded.KeyboardArrowDown
import androidx.compose.material.icons.rounded.KeyboardArrowUp
import androidx.compose.material.icons.rounded.UnfoldMore
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.zIndex
import androidx.compose.foundation.lazy.items
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.graphics.compositeOver
import androidx.compose.ui.unit.sp
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.input.key.KeyEventType
import androidx.compose.ui.input.key.isAltPressed
import androidx.compose.ui.input.key.isCtrlPressed
import androidx.compose.ui.input.key.isMetaPressed
import androidx.compose.ui.input.key.isShiftPressed
import androidx.compose.ui.input.key.key
import androidx.compose.ui.input.key.onPreviewKeyEvent
import androidx.compose.ui.input.key.type
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.input.VisualTransformation
import androidx.compose.foundation.layout.defaultMinSize
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListScope
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.ExitToApp
import androidx.compose.material.icons.automirrored.rounded.KeyboardArrowRight
import androidx.compose.material.icons.rounded.Apartment
import androidx.compose.material.icons.rounded.AutoAwesome
import androidx.compose.material.icons.rounded.Build
import androidx.compose.material.icons.rounded.ChatBubble
import androidx.compose.material.icons.rounded.CheckCircle
import androidx.compose.material.icons.rounded.Check
import androidx.compose.material.icons.rounded.Info
import androidx.compose.material.icons.rounded.MoreVert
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
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material.icons.rounded.MailOutline
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.CenterAlignedTopAppBar
import androidx.compose.material3.DatePicker
import androidx.compose.material3.DatePickerDialog
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.RadioButton
import androidx.compose.material3.SegmentedButton
import androidx.compose.material3.SegmentedButtonDefaults
import androidx.compose.material3.SelectableDates
import androidx.compose.material3.SingleChoiceSegmentedButtonRow
import androidx.compose.material3.Slider
import androidx.compose.material3.Surface
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TimePicker
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.material3.pulltorefresh.PullToRefreshBox
import androidx.compose.material3.rememberDatePickerState
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.material3.rememberTimePickerState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import android.graphics.BitmapFactory
import androidx.compose.foundation.Image
import androidx.compose.material3.LocalContentColor
import androidx.compose.runtime.produceState
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.graphics.vector.PathParser
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.runtime.Stable
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.unit.Dp
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.io.IOException
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.ProgressBarRangeInfo
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.progressBarRangeInfo
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.semantics.testTagsAsResourceId
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import java.time.Instant
import java.time.LocalDate
import java.time.LocalTime
import java.time.ZoneOffset
import java.time.format.DateTimeFormatter
import java.util.Locale
import org.json.JSONArray
import org.json.JSONObject

sealed interface DengUiText {
  data class Literal(val text: String) : DengUiText
  data class Key(val key: String, val args: Map<String, String>) : DengUiText

  fun resolve(resolver: (String, Map<String, String>) -> String): String = when (this) {
    is Literal -> text
    is Key -> resolver(key, args)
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
      else -> Literal("")
    }
  }
}

enum class DengUiTone(val wire: String) {
  Default("default"),
  Secondary("secondary"),
  Accent("accent"),
  Destructive("destructive"),
  Positive("positive"),
  Warning("warning");

  companion object {
    fun fromWire(wire: String): DengUiTone =
      entries.firstOrNull { it.wire == wire } ?: Default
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
    fun isValidSvgPath(d: String): Boolean {
      if (d.isEmpty() || d.length > 2048) return false
      var hasMove = false
      for (c in d) {
        if (c == 'M' || c == 'm') hasMove = true
        val ok = (c in 'a'..'z') || (c in 'A'..'Z') || (c in '0'..'9') ||
          c == ' ' || c == '.' || c == ',' || c == '-' || c == '+' || c == '\t' || c == '\n' || c == '\r'
        if (!ok) return false
      }
      return hasMove
    }

    fun isValidAssetPath(path: String): Boolean {
      if (path.isEmpty() || path.length > 512 || path.startsWith('/') || path.contains("..") || path.contains("//")) {
        return false
      }
      return path.all { (it in 'a'..'z') || (it in 'A'..'Z') || (it in '0'..'9') || it == '.' || it == '/' || it == '-' || it == '_' }
    }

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

@Composable
internal fun DengIcon(
  icon: DengUiIcon,
  size: Dp,
  tint: Color = LocalContentColor.current,
  modifier: Modifier = Modifier,
) {
  when (icon) {
    is DengUiIcon.Svg -> {
      val vector = remember(icon.pathData) {
        runCatching {
          val nodes = PathParser().parsePathString(icon.pathData).toNodes()
          ImageVector.Builder(
            defaultWidth = 24.dp,
            defaultHeight = 24.dp,
            viewportWidth = 24f,
            viewportHeight = 24f,
          ).addPath(
            pathData = nodes,
            stroke = SolidColor(Color.Black),
            strokeLineWidth = 1.9f,
            strokeLineCap = StrokeCap.Round,
            strokeLineJoin = StrokeJoin.Round,
          ).build()
        }.getOrNull()
      }
      if (vector != null) {
        Icon(vector, contentDescription = null, tint = tint, modifier = modifier.size(size))
      }
    }
    is DengUiIcon.Asset -> {
      val assets = LocalContext.current.assets
      val bitmap by produceState<ImageBitmap?>(null, assets, icon.path) {
        value = withContext(Dispatchers.IO) {
          try {
            assets.open(icon.path).use { BitmapFactory.decodeStream(it)?.asImageBitmap() }
          } catch (_: IOException) {
            null
          }
        }
      }
      val current = bitmap
      if (current != null) {
        Image(current, contentDescription = null, modifier = modifier.size(size), contentScale = ContentScale.Fit)
      } else {
        Spacer(modifier.size(size))
      }
    }
    else -> {
      icon.toImageVector()?.let { vec ->
        Icon(vec, contentDescription = null, tint = tint, modifier = modifier.size(size))
      }
    }
  }
}

enum class DengUiTitleMode(val wire: String) {
  Large("large"),
  Inline("inline");

  companion object {
    fun fromWire(wire: String): DengUiTitleMode =
      entries.firstOrNull { it.wire == wire } ?: Large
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

enum class DengUiButtonRole(val wire: String) {
  Primary("primary"),
  Secondary("secondary"),
  Destructive("destructive"),
  Plain("plain");

  companion object {
    fun fromWire(wire: String): DengUiButtonRole =
      entries.firstOrNull { it.wire == wire } ?: Secondary
  }
}

enum class DengUiPickerStyle(val wire: String) {
  Segmented("segmented"),
  Menu("menu");

  companion object {
    fun fromWire(wire: String): DengUiPickerStyle =
      entries.firstOrNull { it.wire == wire } ?: Segmented
  }
}

@Immutable
data class DengUiConfirm(
  val title: DengUiText,
  val body: DengUiText?,
  val confirmLabel: DengUiText,
  val cancelLabel: DengUiText?,
  val destructive: Boolean,
) {
  companion object {
    fun fromJson(obj: JSONObject): DengUiConfirm = DengUiConfirm(
      title = DengUiText.fromJson(obj.getJSONObject("title")),
      body = obj.optJSONObject("body")?.let { DengUiText.fromJson(it) },
      confirmLabel = DengUiText.fromJson(obj.getJSONObject("confirm_label")),
      cancelLabel = obj.optJSONObject("cancel_label")?.let { DengUiText.fromJson(it) },
      destructive = obj.optBoolean("destructive", true),
    )
  }
}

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
    )
  }
}

@Immutable
data class DengUiBanner(
  val id: String,
  val text: DengUiText,
  val tone: DengUiTone,
  val icon: DengUiIcon?,
  val retryAction: DengUiAction?,
  val retryLabel: DengUiText?,
) {
  companion object {
    fun fromJson(obj: JSONObject): DengUiBanner = DengUiBanner(
      id = obj.optString("id", ""),
      text = DengUiText.fromJson(obj.getJSONObject("text")),
      tone = DengUiTone.fromWire(obj.optString("tone", "default")),
      icon = if (obj.isNull("icon")) null else DengUiIcon.fromWire(obj.optString("icon", "")),
      retryAction = obj.optJSONObject("retry_action")?.let { DengUiAction.fromJson(it) },
      retryLabel = obj.optJSONObject("retry_label")?.let { DengUiText.fromJson(it) },
    )
  }
}

enum class DengUiDateMode(val wire: String) {
  Date("date"),
  Time("time"),
  DateTime("date_time"),
  ;

  companion object {
    fun fromWire(value: String): DengUiDateMode =
      entries.firstOrNull { it.wire == value } ?: throw IllegalArgumentException("Unknown UiDateMode: $value")
  }
}

enum class DengUiKeyboard(val wire: String) {
  Default("default"),
  Email("email"),
  Number("number"),
  Decimal("decimal"),
  Phone("phone"),
  Url("url"),
  ;

  companion object {
    fun fromWire(value: String): DengUiKeyboard =
      entries.firstOrNull { it.wire == value } ?: throw IllegalArgumentException("Unknown UiKeyboard: $value")
  }
}

enum class DengUiSubmitLabel(val wire: String) {
  Default("default"),
  Done("done"),
  Next("next"),
  Go("go"),
  Search("search"),
  Send("send"),
  ;

  companion object {
    fun fromWire(value: String): DengUiSubmitLabel =
      entries.firstOrNull { it.wire == value } ?: throw IllegalArgumentException("Unknown UiSubmitLabel: $value")
  }
}

enum class DengUiColumnAlign(val wire: String) {
  Start("start"),
  Center("center"),
  End("end"),
  ;

  companion object {
    fun fromWire(value: String): DengUiColumnAlign =
      entries.firstOrNull { it.wire == value } ?: throw IllegalArgumentException("Unknown UiColumnAlign: $value")
  }
}

enum class DengUiSortDirection(val wire: String) {
  Asc("asc"),
  Desc("desc"),
  ;

  companion object {
    fun fromWire(value: String): DengUiSortDirection =
      entries.firstOrNull { it.wire == value } ?: throw IllegalArgumentException("Unknown UiSortDirection: $value")
  }
}

@Immutable
data class DengUiTableColumn(
  val id: String,
  val title: DengUiText,
  val align: DengUiColumnAlign = DengUiColumnAlign.Start,
  val sortable: Boolean = false,
  val width: Int? = null,
) {
  companion object {
    fun fromJson(obj: JSONObject): DengUiTableColumn = DengUiTableColumn(
      id = obj.getString("id"),
      title = DengUiText.fromJson(obj.getJSONObject("title")),
      align = if (obj.isNull("align") || !obj.has("align")) DengUiColumnAlign.Start
        else DengUiColumnAlign.fromWire(obj.getString("align")),
      sortable = obj.optBoolean("sortable", false),
      width = if (obj.isNull("width")) null else {
        val width = obj.get("width")
        require(width is Number && width.toDouble() == width.toInt().toDouble())
        width.toInt()
      },
    )
  }
}

@Immutable
data class DengUiTableRow(
  val id: String,
  val cells: List<DengUiText>,
  val action: DengUiAction? = null,
) {
  companion object {
    fun fromJson(obj: JSONObject): DengUiTableRow = DengUiTableRow(
      id = obj.getString("id"),
      cells = obj.getJSONArray("cells").toList { DengUiText.fromJson(it) },
      action = if (obj.isNull("action")) null else obj.optJSONObject("action")?.let { DengUiAction.fromJson(it) },
    )
  }
}

@Immutable
data class DengUiTableSort(
  val column: String,
  val direction: DengUiSortDirection,
) {
  companion object {
    fun fromJson(obj: JSONObject): DengUiTableSort = DengUiTableSort(
      column = obj.getString("column"),
      direction = DengUiSortDirection.fromWire(obj.getString("direction")),
    )
  }
}

@Immutable
data class DengUiChoice(
  val value: String,
  val label: DengUiText,
  val detail: DengUiText? = null,
  val icon: DengUiIcon? = null,
) {
  companion object {
    fun fromJson(obj: JSONObject): DengUiChoice = DengUiChoice(
      value = obj.getString("value"),
      label = DengUiText.fromJson(obj.getJSONObject("label")),
      detail = if (obj.isNull("detail")) null else obj.optJSONObject("detail")?.let { DengUiText.fromJson(it) },
      icon = if (obj.isNull("icon")) null else obj.optString("icon", "").takeIf { it.isNotEmpty() }?.let { DengUiIcon.fromWire(it) },
    )
  }
}

@Immutable
data class DengUiRefresh(
  val action: DengUiAction,
  val refreshing: Boolean,
) {
  companion object {
    fun fromJson(obj: JSONObject): DengUiRefresh = DengUiRefresh(
      action = DengUiAction.fromJson(obj.getJSONObject("action")),
      refreshing = obj.getBoolean("refreshing"),
    )
  }
}

@Immutable
data class DengCustomSlot(
  val id: String,
  val slice: String,
  val ratio: Float,
  val fallback: String,
)

@Immutable
data class DengUiToast(
  val id: String,
  val message: DengUiText,
  val tone: DengUiTone,
  val durationMs: Int,
  val action: DengUiButton?,
  val onDismiss: DengUiAction?,
) {
  companion object {
    fun fromJson(obj: JSONObject): DengUiToast? {
      val id = (obj.opt("id") as? String)?.takeIf { it.isNotEmpty() } ?: return null
      val message = obj.optJSONObject("message")?.let { DengUiText.fromJson(it) } ?: return null
      val duration = obj.exactInt("duration_ms") ?: 3000
      if (duration !in 0..15000) return null
      return DengUiToast(
        id = id,
        message = message,
        tone = DengUiTone.fromWire(obj.optString("tone", "default")),
        durationMs = duration,
        action = obj.optJSONObject("action")?.let { DengUiButton.fromJson(it) },
        onDismiss = obj.optJSONObject("on_dismiss")?.let { DengUiAction.fromJson(it) },
      )
    }
  }
}

@Immutable
data class DengUiSearch(
  val id: String,
  val value: String,
  val placeholder: DengUiText?,
  val disabled: Boolean,
  val onSubmit: DengUiAction?,
) {
  init {
    require(id.isNotEmpty() && !id.startsWith("\$") && !id.contains(".\$") &&
      !value.contains('\n') && !value.contains('\r'))
  }

  internal fun edit(next: String): DengUiAction? {
    if (disabled || next.contains('\n') || next.contains('\r')) return null
    return inputEventAction(id, "text", next)
  }

  companion object {
    fun fromJson(obj: JSONObject): DengUiSearch {
      val id = obj.opt("id") as? String ?: throw IllegalArgumentException("Missing UiSearch.id")
      val value = obj.opt("value") as? String ?: throw IllegalArgumentException("Missing UiSearch.value")
      val placeholder = if (obj.isNull("placeholder")) null
        else obj.optJSONObject("placeholder")?.let(DengUiText::fromJson)
          ?: throw IllegalArgumentException("Invalid UiSearch.placeholder")
      val disabled = when (val raw = obj.opt("disabled")) {
        null -> false
        is Boolean -> raw
        else -> throw IllegalArgumentException("Invalid UiSearch.disabled")
      }
      val onSubmit = if (obj.isNull("on_submit")) null
        else obj.optJSONObject("on_submit")?.let(DengUiAction::fromJson)
          ?: throw IllegalArgumentException("Invalid UiSearch.on_submit")
      return DengUiSearch(id, value, placeholder, disabled, onSubmit)
    }
  }
}

@Immutable
data class DengUiFocus(val id: String, val seq: Int) {
  init {
    require(id.isNotEmpty() && !id.startsWith("\$") && !id.contains(".\$") && seq >= 1)
  }

  companion object {
    fun fromJson(obj: JSONObject): DengUiFocus {
      val id = obj.opt("id") as? String ?: throw IllegalArgumentException("Missing UiFocus.id")
      val seq = obj.exactInt("seq") ?: throw IllegalArgumentException("Invalid UiFocus.seq")
      return DengUiFocus(id, seq)
    }
  }
}

enum class DengUiKeyModifier(val wire: String) {
  Primary("primary"),
  Shift("shift"),
  Alt("alt"),
  ;

  companion object {
    fun fromWire(value: String): DengUiKeyModifier =
      entries.firstOrNull { it.wire == value } ?: throw IllegalArgumentException("Invalid shortcut modifier: $value")
  }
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

@Immutable
data class DengUiOption(
  val value: String,
  val label: DengUiText,
  val action: DengUiAction,
) {
  companion object {
    fun fromJson(obj: JSONObject): DengUiOption = DengUiOption(
      value = obj.optString("value", ""),
      label = DengUiText.fromJson(obj.getJSONObject("label")),
      action = DengUiAction.fromJson(obj.getJSONObject("action")),
    )
  }
}

internal fun inputEventAction(id: String, kind: String, value: Any): DengUiAction {
  val payload = JSONObject().put("id", id).put("kind", kind).put("value", value)
  return DengUiAction(JSONObject().put("\$dengui_input", payload), null, false, null)
}

internal fun validDateValue(raw: String, mode: DengUiDateMode): Boolean {
  fun validDatePart(part: String): Boolean {
    val parts = part.split('-')
    if (parts.size != 3 || parts[0].length != 4 || parts[1].length != 2 || parts[2].length != 2) return false
    val y = parts[0].toIntOrNull() ?: return false
    val m = parts[1].toIntOrNull() ?: return false
    val d = parts[2].toIntOrNull() ?: return false
    if (y !in 1..9999 || m !in 1..12) return false
    val maxDay = when (m) {
      2 -> if (y % 4 == 0 && (y % 100 != 0 || y % 400 == 0)) 29 else 28
      4, 6, 9, 11 -> 30
      else -> 31
    }
    return d in 1..maxDay
  }
  fun validTimePart(part: String): Boolean {
    val parts = part.split(':')
    if (parts.size != 2 || parts[0].length != 2 || parts[1].length != 2) return false
    val h = parts[0].toIntOrNull() ?: return false
    val min = parts[1].toIntOrNull() ?: return false
    return h in 0..23 && min in 0..59
  }
  return when (mode) {
    DengUiDateMode.Date -> validDatePart(raw)
    DengUiDateMode.Time -> validTimePart(raw)
    DengUiDateMode.DateTime -> {
      val idx = raw.indexOf('T')
      idx > 0 && validDatePart(raw.substring(0, idx)) && validTimePart(raw.substring(idx + 1))
    }
  }
}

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
        composition = obj.optJSONObject("composition")?.let { DengNode.fromJson(it, items) },
      )
    }
  }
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

private val LocalMotion = staticCompositionLocalOf<DengUiMotion?> { null }
private val LocalDurationScale = staticCompositionLocalOf { 1f }
private val LocalStyle = staticCompositionLocalOf<DengUiStyle?> { null }
private val LocalLabels = staticCompositionLocalOf<DengUiLabels?> { null }
private val LocalPalette = staticCompositionLocalOf<DengUiPalette?> { null }

// Only debug builds update this count. The reader lives in the debug
// source set so the regular app has no capture API.
@Volatile internal var dengActionRequests = 0
  private set
@Volatile internal var dengPresentation: Pair<String?, Boolean>? = null
  private set

// Expose the same IDs to UI automation in debug hosts, including separate
// sheet windows. Avoid a second accessibility request per virtual row.
@OptIn(androidx.compose.ui.ExperimentalComposeUiApi::class)
private val controlIDs = if (BuildConfig.DEBUG) {
  Modifier.semantics { testTagsAsResourceId = true }
} else Modifier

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
private fun revealTransform(motion: DengUiMotion, entering: Boolean): Modifier {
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
) {
  companion object {
    fun fromJson(obj: JSONObject): DengUiPresentation? {
      val id = (obj.opt("id") as? String)?.takeIf { it.isNotEmpty() } ?: return null
      val event = obj.optJSONObject("on_dismiss") ?: return null
      if (event.length() != 1 || !event.has("event")) return null
      val split = if (!obj.has("split")) false else obj.opt("split") as? Boolean ?: return null
      return DengUiPresentation(id, DengUiAction(event, null, false, null), split)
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
  val shortcuts: List<DengUiShortcut> = emptyList(),
  val floatingBars: DengUiFloatingBars? = null,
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
    )
  }

  internal fun applyValuesPatch(values: JSONObject): DengUiScreen {
    val nextTitle = if (values.has("\$title")) {
      decodeCompactUiText(values.get("\$title")) ?: title
    } else title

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

    val nextSections = sections.map { sec -> sec.copy(items = patchItems(sec.items)) }
    val nextSheets = sheets.map { sheet ->
      sheet.copy(sections = sheet.sections.map { sec -> sec.copy(items = patchItems(sec.items)) })
    }
    return copy(title = nextTitle, sections = nextSections, sheets = nextSheets)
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
  private val cells = mutableMapOf<String, DengSlotCell>()

  fun cell(id: String): DengSlotCell = cells.getOrPut(id) { DengSlotCell() }

  fun reset() {
    titleCell.reset()
    cells.values.forEach { it.reset() }
  }

  fun syncFrom(screen: DengUiScreen) {
    titleCell.title = screen.title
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

private val LocalDengFocusRegistry = compositionLocalOf<DengFocusRegistry?> { null }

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
private fun DengUiTone.color(): Color = when (this) {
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

@Composable
fun DengSemanticScreen(
  screen: DengUiScreen,
  resolveText: (String, Map<String, String>) -> String,
  dispatch: (JSONObject) -> Unit,
  modifier: Modifier = Modifier,
  bottomContentPadding: androidx.compose.ui.unit.Dp = 72.dp,
  avatarContent: (@Composable (String, DengUiIcon?) -> Unit)? = null,
) = DengSemanticScreen(screen, resolveText, dispatch, modifier, bottomContentPadding, null, avatarContent, null)

@Composable
fun DengSemanticScreen(
  screen: DengUiScreen,
  resolveText: (String, Map<String, String>) -> String,
  dispatch: (JSONObject) -> Unit,
  modifier: Modifier = Modifier,
  bottomContentPadding: androidx.compose.ui.unit.Dp = 72.dp,
  rowProvider: DengRowProvider?,
  avatarContent: (@Composable (String, DengUiIcon?) -> Unit)? = null,
  customSlot: ((DengCustomSlot) -> (@Composable () -> Unit)?)? = null,
) {
  val style = screen.style
  val activeTheme = screen.motionTheme ?: LocalDengMotionTheme.current
  if (style == null) {
    CompositionLocalProvider(
      LocalLabels provides screen.labels,
      LocalDengMotionTheme provides activeTheme,
      LocalDengCustomSlot provides customSlot,
    ) {
      DengScreenContent(screen, resolveText, dispatch, modifier, bottomContentPadding, avatarContent, rowProvider)
    }
    return
  }
  val dark = isSystemInDarkTheme()
  val p = if (dark) style.dark else style.light
  val colors = remember(p, dark) {
    (if (dark) darkColorScheme() else lightColorScheme()).copy(
      background = p.page, onBackground = p.ink, surface = p.surface, surfaceContainerLow = p.surface,
      onSurface = p.ink, onSurfaceVariant = p.muted, primary = p.accent, onPrimary = p.surface,
      secondaryContainer = p.accent, onSecondaryContainer = p.surface, outlineVariant = p.muted.copy(alpha = .28f),
      surfaceContainerHighest = p.accent.copy(alpha = .10f).compositeOver(p.surface),
    )
  }
  MaterialTheme(colorScheme = colors) {
    CompositionLocalProvider(
      LocalStyle provides style,
      LocalPalette provides p,
      LocalLabels provides screen.labels,
      LocalDengMotionTheme provides activeTheme,
      LocalDengCustomSlot provides customSlot,
    ) {
      DengScreenContent(screen, resolveText, dispatch, modifier, bottomContentPadding, avatarContent, rowProvider)
    }
  }
}

// A new snapshot can replace pending confirmation state or the dispatcher.
// Keep the row callback stable while routing taps to the current owner.
@Composable
internal fun rememberActionHandler(request: (DengUiAction) -> Unit): (DengUiAction) -> Unit {
  val current = rememberUpdatedState(request)
  return remember { { action -> current.value(action) } }
}

// Each surface owns its subscription. A sheet can temporarily cover the
// page without discarding its cached rows or its native scroll position.
@Composable
private fun rememberRows(
  source: String?,
  rowProvider: DengRowProvider?,
  headerCount: Int,
): DengRowCache? {
  if (source == null || rowProvider == null) return null
  return key(rowProvider, source) {
    val owner = remember { Any() }
    val flow = remember { rowProvider.sliceFlow(source) }
    val descriptor by flow.collectAsState()
    val meta = descriptor as? JSONObject
    val count = meta?.opt("count") as? Int ?: 0
    val generation = meta?.opt("generation") as? Int ?: 0
    // LazyColumn uses signed Int indices for its entire item provider.
    val fits = count > 0 && count <= Int.MAX_VALUE - headerCount
    val cache = remember(count, generation, fits) {
      if (!fits || generation <= 0) null else DengRowCache(source, count, generation, owner = owner, isCurrent = {
        val current = flow.value as? JSONObject
        current?.opt("count") == count && current.opt("generation") == generation
      }) { start, limit, version ->
        rowProvider.readRows(source, start, limit, version)
      }
    }
    DisposableEffect(cache) { onDispose { cache?.close() } }
    cache
  }
}

private fun LazyListScope.dengRows(
  cache: DengRowCache?,
  style: DengUiStyle?,
  resolveText: (String, Map<String, String>) -> String,
  avatarContent: (@Composable (String, DengUiIcon?) -> Unit)?,
  selectedRow: String? = null,
  onTrigger: (DengUiAction, DengRowCache, Int) -> Unit,
) {
  if (cache == null) return
  // Integer keys keep row positions stable as the header grid reflows.
  // Section keys are strings. Looking up row IDs here would defeat paging.
  items(cache.count, key = { it }, contentType = { "deng-row" }) { index ->
    val row = cache.row(index) as? DengUiItem.Row
    val label = row?.label()
    val rowAction = row?.action
    val click = if (rowAction != null && label != null) {
      rememberRowClick(cache.owner, index, label, rowAction.confirm) {
        onTrigger(rowAction, cache, index)
      }
    } else null
    DengPagedRow(label, selectedRow != null && selectedRow == label?.id,
      style?.radius ?: 0, style == null && index + 1 < cache.count, resolveText, click)
  }
}

// All inputs except the row label are stable across ordinary data updates.
// A new generation by itself need not recompose the card or the text subtree.
@Composable
private fun DengPagedRow(
  row: DengRowLabel?,
  current: Boolean,
  radius: Int,
  divider: Boolean,
  resolveText: (String, Map<String, String>) -> String,
  onClick: (() -> Unit)?,
) {
  val colors = MaterialTheme.colorScheme
  Surface(
    color = if (current) colors.primary.copy(alpha = .1f).compositeOver(colors.surface) else colors.surface,
    border = if (current) BorderStroke(2.dp, colors.primary) else null,
    shape = RoundedCornerShape(radius.dp),
    modifier = Modifier.fillMaxWidth(),
  ) {
    Column {
      if (row == null) Text("—", Modifier.padding(16.dp))
      else DengRowContent(row, current, resolveText, emptyList(), null, onClick)
      if (divider) HorizontalDivider(Modifier.padding(horizontal = 16.dp))
    }
  }
}

@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun DengRowContent(
  item: DengRowLabel,
  current: Boolean,
  resolveText: (String, Map<String, String>) -> String,
  actions: List<DengUiButton>,
  onTrigger: ((DengUiAction) -> Unit)?,
  onClick: (() -> Unit)?,
) {
  var menuOpen by remember(item.id, actions) { mutableStateOf(false) }
  val hasMenu = actions.isNotEmpty() && !item.disabled && onTrigger != null
  val row = Modifier.fillMaxWidth()
    .defaultMinSize(minHeight = if (onClick == null) 48.dp else 52.dp)
    .then(if (current) Modifier.semantics { selected = true } else Modifier)
  val tappable = when {
    hasMenu -> row.testTag(item.id).combinedClickable(
      enabled = !item.disabled,
      onClick = { onClick?.invoke() },
      onLongClick = { menuOpen = true },
    )
    onClick != null -> row.testTag(item.id).clickable(enabled = !item.disabled, role = Role.Button, onClick = onClick)
    else -> row
  }
  Row(
    verticalAlignment = Alignment.CenterVertically,
    horizontalArrangement = Arrangement.spacedBy(12.dp),
    modifier = tappable.padding(horizontal = 16.dp, vertical = 12.dp),
  ) {
    item.icon?.let { ic ->
      Box(
        contentAlignment = Alignment.Center,
        modifier = Modifier
          .size(36.dp)
          .clip(CircleShape)
          .background(MaterialTheme.colorScheme.surfaceContainerHighest),
      ) {
        DengIcon(icon = ic, size = 18.dp, tint = MaterialTheme.colorScheme.primary)
      }
    }
    Column(modifier = Modifier.weight(1f)) {
      DengSlotRowTexts(item.id, item.title, item.subtitle, item.tone.color(), resolveText)
    }
    DengSlotRowValueText(item.id, item.value, resolveText)
    when (val acc = item.accessory) {
      DengUiAccessory.Empty -> Unit
      DengUiAccessory.Chevron -> Icon(
        imageVector = Icons.AutoMirrored.Rounded.KeyboardArrowRight,
        contentDescription = null,
        tint = MaterialTheme.colorScheme.onSurfaceVariant,
      )
      DengUiAccessory.Checkmark -> Icon(
        imageVector = Icons.Rounded.CheckCircle,
        contentDescription = null,
        tint = MaterialTheme.colorScheme.primary,
      )
      is DengUiAccessory.Badge -> Text(
        text = acc.text.resolve(resolveText),
        style = MaterialTheme.typography.labelMedium,
        color = MaterialTheme.colorScheme.onSurfaceVariant,
      )
    }
    if (hasMenu) {
      Box {
        IconButton(onClick = { menuOpen = true }) {
          Icon(
            imageVector = Icons.Rounded.MoreVert,
            contentDescription = null,
            tint = MaterialTheme.colorScheme.onSurfaceVariant,
          )
        }
        DropdownMenu(expanded = menuOpen, onDismissRequest = { menuOpen = false }) {
          actions.forEach { btn ->
            DropdownMenuItem(
              text = {
                Text(
                  text = btn.label.resolve(resolveText),
                  color = if (btn.role == DengUiButtonRole.Destructive) MaterialTheme.colorScheme.error
                    else MaterialTheme.colorScheme.onSurface,
                )
              },
              enabled = !btn.disabled,
              leadingIcon = btn.icon?.let { ic -> { DengIcon(ic, size = 18.dp) } },
              onClick = { menuOpen = false; onTrigger?.invoke(btn.action) },
            )
          }
        }
      }
    }
  }
}

// Measure from the original position so reversing a drag never accumulates rounding errors.
internal fun reorderPreview(
  ids: List<String>, id: String, distance: Float, heights: Map<String, Int>,
): Pair<List<String>, Float> {
  val start = ids.indexOf(id)
  if (start < 0) return ids to 0f
  val step = if (distance > 0) 1 else -1
  var target = start
  var offset = distance
  while (target + step in ids.indices) {
    val height = heights[ids[target + step]] ?: break
    if (height <= 0 || step * offset < height / 2f) break
    target += step
    offset -= step * height
  }
  if (target == start) return ids to offset
  val next = ids.toMutableList()
  next.removeAt(start)
  next.add(target, id)
  return next to offset
}

@Composable
private fun DengReorderableSection(
  section: DengUiSection,
  resolveText: (String, Map<String, String>) -> String,
  avatarContent: (@Composable (String, DengUiIcon?) -> Unit)?,
  onTrigger: (DengUiAction) -> Unit,
) {
  val baseIds = remember(section.items) { section.items.mapNotNull { it.rawItemId() } }
  val itemById = remember(section.items) { section.items.mapNotNull { item -> item.rawItemId()?.let { it to item } }.toMap() }
  var order by remember(section.id, baseIds) { mutableStateOf(baseIds) }
  var draggingId by remember(section.id, baseIds) { mutableStateOf<String?>(null) }
  var dragOffsetY by remember(section.id, baseIds) { mutableStateOf(0f) }
  val heights = remember(section.id) { mutableMapOf<String, Int>() }
  val currentOnTrigger by rememberUpdatedState(onTrigger)

  Surface(
    shape = RoundedCornerShape((LocalStyle.current?.radius ?: 18).dp),
    color = MaterialTheme.colorScheme.surfaceContainerLow,
    modifier = Modifier.fillMaxWidth(),
  ) {
    Column(modifier = Modifier.fillMaxWidth()) {
      order.forEachIndexed { idx, id ->
        val item = itemById[id] ?: return@forEachIndexed
        key(id) {
          val isDragging = draggingId == id
          Row(
            verticalAlignment = Alignment.CenterVertically,
            modifier = Modifier
              .fillMaxWidth()
              .onSizeChanged { heights[id] = it.height }
              .zIndex(if (isDragging) 1f else 0f)
              .graphicsLayer {
                translationY = if (isDragging) dragOffsetY else 0f
                shadowElevation = if (isDragging) 8f else 0f
              },
          ) {
            Box(modifier = Modifier.weight(1f)) {
              DengSemanticItemView(item, resolveText, avatarContent, onTrigger = onTrigger)
            }
            Icon(
              imageVector = Icons.Rounded.DragHandle,
              contentDescription = null,
              tint = MaterialTheme.colorScheme.onSurfaceVariant,
              modifier = Modifier
                .padding(end = 12.dp)
                .size(44.dp)
                .testTag("reorder-$id")
                .pointerInput(section.id, baseIds, id) {
                  var distance = 0f
                  detectDragGestures(
                    onDragStart = {
                      distance = 0f
                      draggingId = id
                      dragOffsetY = 0f
                    },
                    onDragCancel = {
                      draggingId = null
                      dragOffsetY = 0f
                      order = baseIds
                    },
                    onDragEnd = {
                      val finalOrder = order
                      draggingId = null
                      dragOffsetY = 0f
                      order = baseIds
                      if (finalOrder != baseIds) {
                        section.reorderAction(finalOrder)?.let(currentOnTrigger)
                      }
                    },
                    onDrag = { change, dragAmount ->
                      change.consume()
                      distance += dragAmount.y
                      val (preview, offset) = reorderPreview(baseIds, id, distance, heights)
                      if (preview != order) order = preview
                      dragOffsetY = offset
                    },
                  )
                },
            )
          }
          if (idx + 1 < order.size) {
            HorizontalDivider(
              color = MaterialTheme.colorScheme.outlineVariant.copy(alpha = 0.5f),
              modifier = Modifier.padding(horizontal = 16.dp),
            )
          }
        }
      }
    }
  }
}

@Composable
private fun DengDataTable(
  item: DengUiItem.Table,
  resolveText: (String, Map<String, String>) -> String,
  onTrigger: (DengUiAction) -> Unit,
) {
  fun textAlign(align: DengUiColumnAlign): TextAlign = when (align) {
    DengUiColumnAlign.Start -> TextAlign.Start
    DengUiColumnAlign.Center -> TextAlign.Center
    DengUiColumnAlign.End -> TextAlign.End
  }
  fun rowAlign(align: DengUiColumnAlign): Arrangement.Horizontal = when (align) {
    DengUiColumnAlign.Start -> Arrangement.Start
    DengUiColumnAlign.Center -> Arrangement.Center
    DengUiColumnAlign.End -> Arrangement.End
  }

  val label = item.title.resolve(resolveText)
  Column(
    modifier = Modifier
      .fillMaxWidth()
      .horizontalScroll(rememberScrollState())
      .semantics { contentDescription = label }
      .testTag(item.id),
  ) {
    Row(
      modifier = Modifier
        .background(MaterialTheme.colorScheme.surfaceContainerHighest.copy(alpha = 0.5f)),
    ) {
      item.columns.forEach { col ->
        val isActive = item.sort?.column == col.id
        val curDir = if (isActive) item.sort?.direction else null
        val nextDir = if (curDir == DengUiSortDirection.Asc) DengUiSortDirection.Desc else DengUiSortDirection.Asc
        val colWidth = (col.width ?: 110).dp
        Row(
          horizontalArrangement = rowAlign(col.align),
          verticalAlignment = Alignment.CenterVertically,
          modifier = Modifier
            .width(colWidth)
            .let { mod ->
              if (col.sortable) mod.clickable { item.sortAction(col.id, nextDir)?.let(onTrigger) } else mod
            }
            .defaultMinSize(minHeight = 48.dp)
            .padding(horizontal = 12.dp, vertical = 10.dp),
        ) {
          Text(
            text = col.title.resolve(resolveText),
            modifier = Modifier.weight(1f, fill = false),
            style = MaterialTheme.typography.labelMedium,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
            textAlign = textAlign(col.align),
          )
          if (col.sortable) {
            Icon(
              imageVector = when (curDir) {
                DengUiSortDirection.Asc -> Icons.Rounded.KeyboardArrowUp
                DengUiSortDirection.Desc -> Icons.Rounded.KeyboardArrowDown
                null -> Icons.Rounded.UnfoldMore
              },
              contentDescription = null,
              modifier = Modifier.size(14.dp),
              tint = MaterialTheme.colorScheme.onSurfaceVariant,
            )
          }
        }
      }
    }
    HorizontalDivider(color = MaterialTheme.colorScheme.outlineVariant)
    item.rows.forEachIndexed { idx, row ->
      val bg = if (item.striped && idx % 2 == 1) {
        MaterialTheme.colorScheme.surfaceContainerHigh.copy(alpha = 0.35f)
      } else Color.Transparent
      Row(
        modifier = Modifier
          .background(bg)
          .let { mod ->
            val act = row.action
            if (act != null) mod.testTag(row.id).clickable { onTrigger(act) } else mod
          },
      ) {
        item.columns.forEachIndexed { ci, col ->
          Text(
            text = row.cells[ci].resolve(resolveText),
            style = MaterialTheme.typography.bodyMedium,
            color = MaterialTheme.colorScheme.onSurface,
            textAlign = textAlign(col.align),
            modifier = Modifier
              .width((col.width ?: 110).dp)
              .padding(horizontal = 12.dp, vertical = 10.dp),
          )
        }
      }
      if (idx + 1 < item.rows.size) {
        HorizontalDivider(color = MaterialTheme.colorScheme.outlineVariant.copy(alpha = 0.5f))
      }
    }
  }
}

@Composable
private fun DengStyledPane(
  screen: DengUiScreen,
  style: DengUiStyle,
  modifier: Modifier,
  bottomContentPadding: androidx.compose.ui.unit.Dp,
  resolveText: (String, Map<String, String>) -> String,
  avatarContent: (@Composable (String, DengUiIcon?) -> Unit)?,
  executeOrConfirm: (DengUiAction) -> Unit,
  rows: DengRowCache?,
  onDismiss: (() -> Unit)? = null,
  wrapHeight: Boolean = false,
  listState: LazyListState = rememberLazyListState(),
  onRow: (DengUiAction, DengRowCache, Int) -> Unit,
) {
  BoxWithConstraints(
    modifier = modifier,
    contentAlignment = Alignment.TopCenter,
  ) {
    val scale = LocalDensity.current.fontScale
    val durationScale = dengMotionScale()
    val groups = remember(screen, maxWidth, scale, durationScale) {
      screen.groups(maxWidth.value, scale, reduceMotion = durationScale == 0f)
    }
    LazyColumn(
      state = listState,
      modifier = Modifier.widthIn(max = style.maxWidth.dp)
        .then(if (wrapHeight) Modifier.fillMaxWidth() else Modifier.fillMaxSize()),
      contentPadding = PaddingValues(start = style.inset.dp, end = style.inset.dp, top = style.inset.dp, bottom = bottomContentPadding),
      verticalArrangement = Arrangement.spacedBy(style.gap.dp),
    ) {
      item {
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
          DengSlotScreenTitleText(screen.title, resolveText, modifier = Modifier.weight(1f),
            fontSize = if (screen.titleMode == DengUiTitleMode.Large) 34.sp else 22.sp,
            lineHeight = 41.sp, color = MaterialTheme.colorScheme.onBackground,
            fontFamily = if (style.serif) FontFamily.Serif else FontFamily.Default,
            fontWeight = FontWeight.Medium)
          if (onDismiss != null) {
            TextButton(onClick = onDismiss) { Text(LocalLabels.current?.done ?: resolveText("app.done", emptyMap())) }
          }
        }
      }
      if (onDismiss == null && screen.search != null) {
        item(key = "\$deng-search") {
          DengSearchBar(screen.search, resolveText, executeOrConfirm)
        }
      }
      groups.forEach { group ->
        if (group.columns == 1 && group.sections.any { it.stickyHeader && it.header != null }) {
          group.sections.forEach { section ->
            if (section.stickyHeader && section.header != null) {
              stickyHeader(key = "${section.id}.\$header") { index ->
                DengStickySectionHeader(section.header, resolveText, listState, index)
              }
              item(key = section.id) {
                CompositionLocalProvider(LocalMotion provides group.motion, LocalDurationScale provides durationScale) {
                  DengSemanticSectionView(section, resolveText, avatarContent, executeOrConfirm, showHeader = false)
                }
              }
            } else {
              item(key = section.id) {
                CompositionLocalProvider(LocalMotion provides group.motion, LocalDurationScale provides durationScale) {
                  DengSemanticSectionView(section, resolveText, avatarContent, executeOrConfirm)
                }
              }
            }
          }
        } else {
          items(group.sections.chunked(group.columns), key = { it.first().id }) { line ->
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(style.gap.dp)) {
              CompositionLocalProvider(LocalMotion provides group.motion, LocalDurationScale provides durationScale) {
                line.forEach { section ->
                  key(section.id) {
                    Box(Modifier.weight(1f)) {
                      DengSemanticSectionView(section, resolveText, avatarContent, executeOrConfirm)
                    }
                  }
                }
                repeat(group.columns - line.size) { Spacer(Modifier.weight(1f)) }
              }
            }
          }
        }
      }
      dengRows(rows, style, resolveText, avatarContent, screen.selectedRow, onRow)
    }
  }
}

@OptIn(ExperimentalMaterial3Api::class, ExperimentalFoundationApi::class)
@Composable
private fun DengScreenContent(
  screen: DengUiScreen,
  resolveText: (String, Map<String, String>) -> String,
  dispatch: (JSONObject) -> Unit,
  modifier: Modifier,
  bottomContentPadding: androidx.compose.ui.unit.Dp,
  avatarContent: (@Composable (String, DengUiIcon?) -> Unit)?,
  rowProvider: DengRowProvider?,
) {
  var activeSheetId by remember(screen.id, screen.sheets.map { it.id }, screen.presentation) {
    mutableStateOf(screen.requestedSheet)
  }
  val currentPresentation by rememberUpdatedState(screen.presentation)
  var pending by remember(screen, activeSheetId, rowProvider) { mutableStateOf<DengPendingAction?>(null) }
  val sheet = activeSheetId?.let { sid -> screen.sheets.firstOrNull { it.id == sid } }
  val pageRows = rememberRows(screen.rowSource, rowProvider, screen.sections.size + 1)
  val sheetRows = if (sheet == null) null else key(sheet.id) {
    rememberRows(screen.sheetRows[sheet.id], rowProvider, sheet.sections.size + 1)
  }
  val split = sheet != null && sheet.id == screen.inlineDetail
  if (BuildConfig.DEBUG) SideEffect {
    dengPresentation = sheet?.id to split
  }
  val staged = pending
  if (staged?.rows != null && staged.rows !== sheetRows &&
      (staged.rows !== pageRows || (sheet != null && !split))) {
    LaunchedEffect(staged) { if (pending === staged) pending = null }
  }

  fun dismiss(id: String) {
    if (activeSheetId != id || currentPresentation != screen.presentation) return
    activeSheetId = null
    screen.dismissalEvent(id)?.let(dispatch)
  }

  fun execute(action: DengUiAction) {
    val event = action.eventJson
    if (action.dismissSheet && event == null) activeSheetId?.let { dismiss(it) }
    else if (action.dismissSheet) activeSheetId = null
    event?.let(dispatch)
    if (action.openSheet != null) activeSheetId = action.openSheet
  }

  fun request(action: DengUiAction, rows: DengRowCache? = null, index: Int = -1) {
    if (pending != null || rows?.active() == false || currentPresentation != screen.presentation) return
    if (BuildConfig.DEBUG) dengActionRequests++
    if (action.confirm != null) {
      pending = DengPendingAction(action, rows, index)
    } else {
      execute(action)
    }
  }

  val executeOrConfirm = rememberActionHandler { request(it) }
  var dismissedToastId by remember { mutableStateOf<String?>(null) }
  val activeToast = screen.toast
  LaunchedEffect(activeToast?.id) {
    val toast = activeToast ?: return@LaunchedEffect
    if (dismissedToastId != toast.id) dismissedToastId = null
    if (toast.durationMs > 0) {
      delay(toast.durationMs.toLong())
      if (dismissedToastId != toast.id) {
        dismissedToastId = toast.id
        toast.onDismiss?.let(executeOrConfirm)
      }
    }
  }

  val style = screen.style
  val detail = if (sheet != null && style != null) remember(sheet, style) {
    DengUiScreen(sheet.id, sheet.title, DengUiTitleMode.Inline, sheet.sections, emptyList(), style)
  } else null
  val focusRegistry = remember(screen.id) { DengFocusRegistry() }
  LaunchedEffect(screen.focus) {
    focusRegistry.dispatch(screen.focus)
  }
  CompositionLocalProvider(LocalDengFocusRegistry provides focusRegistry) {
  Box(
    modifier
      .then(controlIDs)
      .fillMaxSize()
      .onPreviewKeyEvent { ev ->
        if (ev.type != KeyEventType.KeyDown || pending != null || (sheet != null && !split) || screen.shortcuts.isEmpty()) {
          false
        } else {
          val matched = screen.shortcuts.firstOrNull { sc ->
            matchesDengShortcut(
              shortcut = sc,
              key = ev.key,
              isCtrl = ev.isCtrlPressed,
              isMeta = ev.isMetaPressed,
              isShift = ev.isShiftPressed,
              isAlt = ev.isAltPressed,
              textInputFocused = focusRegistry.isTextInputFocused,
            )
          }
          if (matched != null) {
            executeOrConfirm(matched.action)
            true
          } else {
            false
          }
        }
      },
  ) {
  if (style != null) {
    // The route viewport keys its content by path. Keep retained visits
    // outside that key so pushing a page doesn't discard the old offset.
    val visitState = screen.route?.takeIf { it.valid }?.let { path ->
      rememberDengVisit(path) { LazyListState() }
    }
    DengStyledWindow(
      modifier = Modifier.fillMaxSize().background(MaterialTheme.colorScheme.background).safeDrawingPadding(),
      style = style, destinations = remember(screen) { screen.destinations() },
      bars = remember(screen) { screen.barPlacement() },
      resolveText = resolveText, activate = executeOrConfirm,
      accessory = { item ->
        DengSemanticItemView(item, resolveText, avatarContent, onTrigger = executeOrConfirm)
      },
      hasRoute = screen.route != null && screen.route.valid,
    ) {
      if (screen.route != null && visitState != null) {
        DengRouteViewport(
          screen.route,
          MaterialTheme.colorScheme.background,
          Modifier.weight(1f),
          allowsExit = screen.allowsExit,
        ) {
          DengRefreshContainer(screen.refresh, executeOrConfirm, Modifier.fillMaxSize()) {
            DengStyledPane(screen, style, Modifier.fillMaxSize(), bottomContentPadding, resolveText,
              avatarContent, executeOrConfirm, pageRows, listState = visitState) { action, cache, index ->
              if (activeSheetId == null || split) request(action, cache, index)
            }
          }
        }
      } else {
        DengRefreshContainer(screen.refresh, executeOrConfirm, Modifier.weight(1f)) {
          DengStyledPane(screen, style, Modifier.fillMaxSize(), bottomContentPadding, resolveText,
            avatarContent, executeOrConfirm, pageRows) { action, cache, index ->
            if (activeSheetId == null || split) request(action, cache, index)
          }
        }
      }
      if (split && detail != null) key(sheet.id) {
        BackHandler(enabled = pending == null) { dismiss(sheet.id) }
        DengStyledPane(detail, style, Modifier.weight(1f), bottomContentPadding, resolveText,
          avatarContent, executeOrConfirm, sheetRows, onDismiss = { dismiss(sheet.id) }) { action, cache, index ->
          if (activeSheetId == sheet.id) request(action, cache, index)
        }
      }
    }
  } else Column(modifier = Modifier.fillMaxSize()) {
    if (screen.titleMode == DengUiTitleMode.Inline) {
      TopAppBar(
        title = { DengSlotScreenTitleText(screen.title, resolveText) },
        colors = TopAppBarDefaults.topAppBarColors(
          containerColor = MaterialTheme.colorScheme.background,
          titleContentColor = MaterialTheme.colorScheme.onBackground,
        ),
      )
    } else {
      CenterAlignedTopAppBar(
        title = { DengSlotScreenTitleText(screen.title, resolveText) },
        colors = TopAppBarDefaults.topAppBarColors(
          containerColor = MaterialTheme.colorScheme.background,
          titleContentColor = MaterialTheme.colorScheme.onBackground,
        ),
      )
    }

    val listState = if (screen.route != null) {
      rememberDengVisit(screen.route) { LazyListState() }
    } else {
      rememberLazyListState()
    }
    DengRefreshContainer(screen.refresh, executeOrConfirm, Modifier.fillMaxSize()) {
      LazyColumn(
        state = listState,
        contentPadding = PaddingValues(
          start = 16.dp,
          end = 16.dp,
          top = 8.dp,
          bottom = bottomContentPadding,
        ),
        verticalArrangement = Arrangement.spacedBy(12.dp),
        modifier = Modifier.fillMaxSize(),
      ) {
        if (screen.search != null) {
          item(key = "\$deng-search") {
            DengSearchBar(screen.search, resolveText, executeOrConfirm)
          }
        }
        screen.sections.forEach { section ->
          if (section.stickyHeader && section.header != null) {
            stickyHeader(key = "${section.id}.\$header") { index ->
              DengStickySectionHeader(section.header, resolveText, listState, index)
            }
            item(key = section.id) {
              DengSemanticSectionView(
                section = section,
                resolveText = resolveText,
                avatarContent = avatarContent,
                onTrigger = executeOrConfirm,
                showHeader = false,
              )
            }
          } else {
            item(key = section.id) {
              DengSemanticSectionView(
                section = section,
                resolveText = resolveText,
                avatarContent = avatarContent,
                onTrigger = executeOrConfirm,
              )
            }
          }
        }
        dengRows(pageRows, style, resolveText, avatarContent) { action, cache, index ->
          if (activeSheetId == null) request(action, cache, index)
        }
      }
    }
  }
  if (activeToast != null && dismissedToastId != activeToast.id) {
    Surface(
      shape = RoundedCornerShape(14.dp),
      shadowElevation = 6.dp,
      color = MaterialTheme.colorScheme.surfaceContainerLow,
      border = BorderStroke(1.dp, MaterialTheme.colorScheme.outlineVariant),
      modifier = Modifier
        .align(Alignment.BottomCenter)
        .padding(start = 16.dp, end = 16.dp, bottom = bottomContentPadding + 8.dp)
        .widthIn(max = 460.dp),
    ) {
      Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(10.dp),
        modifier = Modifier.padding(horizontal = 14.dp, vertical = 10.dp),
      ) {
        Icon(
          imageVector = when (activeToast.tone) {
            DengUiTone.Positive -> Icons.Rounded.CheckCircle
            DengUiTone.Warning -> Icons.Rounded.WarningAmber
            DengUiTone.Destructive -> Icons.Rounded.WarningAmber
            else -> Icons.Rounded.Info
          },
          contentDescription = null,
          tint = activeToast.tone.color(),
          modifier = Modifier.size(18.dp),
        )
        Text(
          text = activeToast.message.resolve(resolveText),
          style = MaterialTheme.typography.bodyMedium,
          color = MaterialTheme.colorScheme.onSurface,
          modifier = Modifier.weight(1f),
        )
        activeToast.action?.let { btn ->
          TextButton(
            enabled = !btn.disabled,
            onClick = {
              dismissedToastId = activeToast.id
              executeOrConfirm(btn.action)
            },
          ) {
            Text(btn.label.resolve(resolveText))
          }
        }
        IconButton(
          onClick = {
            dismissedToastId = activeToast.id
            activeToast.onDismiss?.let(executeOrConfirm)
          },
          modifier = Modifier.size(32.dp),
        ) {
          Icon(
            Icons.Rounded.Close,
            contentDescription = LocalLabels.current?.done ?: resolveText("app.done", emptyMap()),
            modifier = Modifier.size(16.dp),
          )
        }
      }
    }
  }
  }
  }

  if (sheet != null && !split) {
    val sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)
    ModalBottomSheet(
      modifier = controlIDs,
      onDismissRequest = { dismiss(sheet.id) },
      sheetState = sheetState,
      containerColor = if (style != null) MaterialTheme.colorScheme.background else MaterialTheme.colorScheme.surfaceContainerLow,
    ) {
      if (detail != null && style != null) key(sheet.id) {
        DengStyledPane(detail, style, Modifier.fillMaxWidth(), 28.dp, resolveText,
          avatarContent, executeOrConfirm, sheetRows, onDismiss = { dismiss(sheet.id) },
          wrapHeight = true) { action, cache, index ->
          if (activeSheetId == sheet.id) request(action, cache, index)
        }
      } else LazyColumn(
        modifier = Modifier.fillMaxWidth(),
        contentPadding = PaddingValues(start = 16.dp, end = 16.dp, bottom = 28.dp),
      ) {
        item {
          Text(
            text = sheet.title.resolve(resolveText),
            style = MaterialTheme.typography.titleMedium,
            color = MaterialTheme.colorScheme.onSurface,
            modifier = Modifier.padding(bottom = 12.dp),
          )
        }
        items(sheet.sections) { sec ->
          DengSemanticSectionView(
            section = sec,
            resolveText = resolveText,
            avatarContent = avatarContent,
            onTrigger = executeOrConfirm,
          )
          Spacer(Modifier.height(12.dp))
        }
        dengRows(sheetRows, null, resolveText, avatarContent) { action, cache, index ->
          if (activeSheetId == sheet.id) request(action, cache, index)
        }
      }
    }
  }

  val dialog = pending
  val confirmAction = dialog?.action
  val confirmCfg = confirmAction?.confirm
  if (confirmAction != null && confirmCfg != null) {
    AlertDialog(
      onDismissRequest = { if (pending === dialog) pending = null },
      title = { Text(confirmCfg.title.resolve(resolveText)) },
      text = confirmCfg.body?.let { b ->
        { Text(b.resolve(resolveText)) }
      },
      confirmButton = {
        TextButton(
          onClick = {
            if (pending !== dialog) return@TextButton
            pending = null
            if (!dialog.matches()) return@TextButton
            execute(confirmAction)
          },
        ) {
          Text(
            text = confirmCfg.confirmLabel.resolve(resolveText),
            color = if (confirmCfg.destructive) MaterialTheme.colorScheme.error else MaterialTheme.colorScheme.primary,
          )
        }
      },
      dismissButton = {
        TextButton(onClick = { if (pending === dialog) pending = null }) {
          Text(
            confirmCfg.cancelLabel?.resolve(resolveText)
              ?: LocalLabels.current?.cancel
              ?: resolveText("app.cancel", emptyMap()),
          )
        }
      },
    )
  }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun DengRefreshContainer(
  refresh: DengUiRefresh?,
  onTrigger: (DengUiAction) -> Unit,
  modifier: Modifier = Modifier,
  content: @Composable () -> Unit,
) {
  if (refresh == null) {
    Box(modifier) { content() }
  } else {
    PullToRefreshBox(
      isRefreshing = refresh.refreshing,
      onRefresh = { onTrigger(refresh.action) },
      modifier = modifier,
    ) {
      content()
    }
  }
}

@Composable
private fun DengStickySectionHeader(
  header: DengUiText,
  resolveText: (String, Map<String, String>) -> String,
  listState: LazyListState,
  headerIndex: Int,
) {
  Surface(
    color = MaterialTheme.colorScheme.background,
    modifier = Modifier.fillMaxWidth().graphicsLayer {
      // Compose pins until the next sticky header, even over unrelated
      // ordinary sections. Each header owns exactly one lazy item.
      val info = listState.layoutInfo
      val body = info.visibleItemsInfo.firstOrNull { it.index == headerIndex + 1 }
      translationY = when {
        body != null -> (body.offset + body.size - info.viewportStartOffset - size.height)
          .coerceIn(-size.height, 0f)
        listState.firstVisibleItemIndex > headerIndex -> -size.height
        else -> 0f
      }
    },
  ) {
    Text(
      text = header.resolve(resolveText),
      style = MaterialTheme.typography.labelLarge,
      color = MaterialTheme.colorScheme.onSurfaceVariant,
      modifier = Modifier.padding(horizontal = 4.dp, vertical = 6.dp),
    )
  }
}

@Composable
private fun DengSemanticSectionView(
  section: DengUiSection,
  resolveText: (String, Map<String, String>) -> String,
  avatarContent: (@Composable (String, DengUiIcon?) -> Unit)?,
  onTrigger: (DengUiAction) -> Unit,
  showHeader: Boolean = true,
) {
  Column(
    verticalArrangement = Arrangement.spacedBy(6.dp),
    modifier = Modifier.fillMaxWidth(),
  ) {
    if (showHeader) {
      section.header?.let { hdr ->
        Text(
          text = hdr.resolve(resolveText),
          style = MaterialTheme.typography.labelLarge,
          color = MaterialTheme.colorScheme.onSurfaceVariant,
          modifier = Modifier.padding(horizontal = 4.dp),
        )
      }
    }

    val isStandaloneButtonSection = section.items.size == 1 &&
      section.items[0] is DengUiItem.Button
    if (section.composition != null) {
      DengComposition(section.composition, section.items, resolveText, onTrigger) { slot ->
        val item = section.items[slot]
        item.WithItemKey(slot) {
          DengSemanticItemView(item, resolveText, avatarContent, onTrigger = onTrigger)
        }
      }
    } else if (section.reorderable) {
      DengReorderableSection(section, resolveText, avatarContent, onTrigger)
    } else if (isStandaloneButtonSection && LocalStyle.current == null) {
      val btn = (section.items[0] as DengUiItem.Button).button
      DengSemanticButtonRow(button = btn, resolveText = resolveText, onTrigger = onTrigger)
    } else {
      Surface(
        shape = RoundedCornerShape((LocalStyle.current?.radius ?: 18).dp),
        color = MaterialTheme.colorScheme.surfaceContainerLow,
        modifier = Modifier.fillMaxWidth(),
      ) {
        val motion = LocalMotion.current
        val order = rememberRowOrder(section, motion, LocalDurationScale.current)
        val inset = if (isStandaloneButtonSection) 6.dp else 0.dp
        Column(modifier = Modifier.fillMaxWidth().padding(vertical = inset)) {
          section.items.forEachIndexed { idx, item ->
            // Move the entire composition group with the item on prepend.
            // Remembering only the ID in a positional slot restarts every row.
            item.WithItemKey(idx) {
              if (motion != null && (item is DengUiItem.Row || item is DengUiItem.Banner)) {
                Box(revealTransform(motion, order.entering())) {
                  DengSemanticItemView(item, resolveText, avatarContent, onTrigger = onTrigger)
                }
              } else DengSemanticItemView(item, resolveText, avatarContent, onTrigger = onTrigger)
              if (idx + 1 < section.items.size && item !is DengUiItem.Divider && section.items[idx + 1] !is DengUiItem.Divider) {
                HorizontalDivider(
                  color = MaterialTheme.colorScheme.outlineVariant.copy(alpha = 0.5f),
                  modifier = Modifier.padding(horizontal = 16.dp),
                )
              }
            }
          }
        }
      }
    }

    section.footer?.let { ftr ->
      Text(
        text = ftr.resolve(resolveText),
        style = MaterialTheme.typography.bodySmall,
        color = MaterialTheme.colorScheme.onSurfaceVariant,
        modifier = Modifier.padding(horizontal = 4.dp),
      )
    }
  }
}

@Composable
internal fun DengSemanticButtonRow(
  button: DengUiButton,
  resolveText: (String, Map<String, String>) -> String,
  onTrigger: (DengUiAction) -> Unit,
  modifier: Modifier = Modifier,
  customLabel: (@Composable () -> Unit)? = null,
) {
  val label = button.label.resolve(resolveText)
  val tagged = modifier.testTag(button.id)
  val caption: @Composable () -> Unit = {
    button.icon?.let {
      DengIcon(it, size = 18.dp)
      Spacer(Modifier.size(6.dp))
    }
    Text(label, textAlign = TextAlign.Center)
  }
  val look = button.look
  if (look != null) {
    val colors = MaterialTheme.colorScheme
    val danger = button.role == DengUiButtonRole.Destructive
    val accent = if (danger) colors.error else colors.primary
    val preset = look.preset ?: when (button.role) {
      DengUiButtonRole.Primary -> "filled"
      DengUiButtonRole.Secondary -> "outlined"
      else -> "plain"
    }
    val filled = preset == "filled"
    Button(
      onClick = { onTrigger(button.action) }, enabled = !button.disabled,
      // Constrain the Material button including content padding. Leave
      // unspecified sizing to Material and allow wrapped labels to grow.
      modifier = tagged.fillMaxWidth()
        .then(look.minHeight?.let { Modifier.heightIn(min = maxOf(48, it).dp) } ?: Modifier)
        .then(if (customLabel != null) Modifier.semantics { contentDescription = label } else Modifier),
      shape = look.radius?.let { RoundedCornerShape(it.dp) } ?: CircleShape,
      border = if (preset == "outlined") BorderStroke(1.dp, accent) else null,
      colors = ButtonDefaults.buttonColors(
        containerColor = if (filled) accent else Color.Transparent,
        contentColor = if (!filled) accent else if (danger) colors.onError else colors.onPrimary,
        disabledContainerColor = if (filled) colors.onSurface.copy(alpha = .12f) else Color.Transparent,
      ),
    ) {
      if (customLabel == null) caption()
      else Box(Modifier.clearAndSetSemantics {}) { customLabel() }
    }
    return
  }
  when (button.role) {
    DengUiButtonRole.Primary -> Button(
      onClick = { onTrigger(button.action) },
      enabled = !button.disabled,
      shape = CircleShape,
      modifier = tagged
        .fillMaxWidth()
        .defaultMinSize(minHeight = 48.dp),
    ) {
      caption()
    }
    DengUiButtonRole.Secondary, DengUiButtonRole.Destructive -> if (LocalPalette.current != null) {
      val colors = MaterialTheme.colorScheme
      val danger = button.role == DengUiButtonRole.Destructive
      TextButton(
        onClick = { onTrigger(button.action) }, enabled = !button.disabled,
        colors = ButtonDefaults.textButtonColors(
          containerColor = if (danger) Color.Transparent else colors.surfaceContainerHighest,
          contentColor = if (danger) colors.error else colors.onSurface,
        ),
        modifier = tagged.fillMaxWidth().defaultMinSize(minHeight = 48.dp),
      ) {
        caption()
      }
    } else OutlinedButton(
      onClick = { onTrigger(button.action) },
      enabled = !button.disabled,
      colors = ButtonDefaults.outlinedButtonColors(
        contentColor = if (button.role == DengUiButtonRole.Destructive)
          MaterialTheme.colorScheme.error else MaterialTheme.colorScheme.onSurface,
      ),
      shape = CircleShape,
      modifier = tagged
        .fillMaxWidth()
        .defaultMinSize(minHeight = 48.dp),
    ) {
      caption()
    }
    DengUiButtonRole.Plain -> TextButton(
      onClick = { onTrigger(button.action) },
      enabled = !button.disabled,
      modifier = tagged.defaultMinSize(minHeight = 48.dp),
    ) {
      caption()
    }
  }
}

@Composable
private fun DengSlotScreenTitleText(
  fallback: DengUiText,
  resolveText: (String, Map<String, String>) -> String,
  modifier: Modifier = Modifier,
  fontSize: androidx.compose.ui.unit.TextUnit = androidx.compose.ui.unit.TextUnit.Unspecified,
  lineHeight: androidx.compose.ui.unit.TextUnit = androidx.compose.ui.unit.TextUnit.Unspecified,
  color: Color = Color.Unspecified,
  fontFamily: FontFamily? = null,
  fontWeight: FontWeight? = null,
) {
  val slots = LocalDengSlots.current
  val active = slots?.titleCell?.title ?: fallback
  Text(
    text = active.resolve(resolveText),
    modifier = modifier,
    fontSize = fontSize,
    lineHeight = lineHeight,
    color = color,
    fontFamily = fontFamily,
    fontWeight = fontWeight,
  )
}

@Composable
private fun DengSlotRowTexts(
  id: String,
  fallbackTitle: DengUiText,
  fallbackSubtitle: DengUiText?,
  titleColor: Color,
  resolveText: (String, Map<String, String>) -> String,
) {
  val slots = LocalDengSlots.current
  val cell = remember(slots, id) { slots?.cell(id) }
  val activeTitle = cell?.title ?: fallbackTitle
  val activeSub = if (slots != null) cell?.subtitle else fallbackSubtitle
  Text(
    text = activeTitle.resolve(resolveText),
    style = MaterialTheme.typography.bodyLarge,
    color = titleColor,
  )
  activeSub?.let { sub ->
    Text(
      text = sub.resolve(resolveText),
      style = MaterialTheme.typography.bodySmall,
      color = MaterialTheme.colorScheme.onSurfaceVariant,
    )
  }
}

@Composable
private fun DengSlotRowValueText(
  id: String,
  fallbackValue: DengUiText?,
  resolveText: (String, Map<String, String>) -> String,
) {
  val slots = LocalDengSlots.current
  val cell = remember(slots, id) { slots?.cell(id) }
  val activeValue = if (slots != null) cell?.valueText else fallbackValue
  activeValue?.let { valText ->
    Text(
      text = valText.resolve(resolveText),
      style = MaterialTheme.typography.bodyMedium,
      color = MaterialTheme.colorScheme.onSurfaceVariant,
    )
  }
}

@Composable
private fun DengProgress(item: DengUiItem.Progress, resolveText: (String, Map<String, String>) -> String) {
  val slots = LocalDengSlots.current
  val cell = remember(slots, item.id) { slots?.cell(item.id) }
  val activeCompleted = if (slots != null) cell?.progressCompleted else item.completed
  val activeLabel = cell?.progressLabel ?: item.label
  val name = item.title.resolve(resolveText)
  val status = activeLabel.resolve(resolveText)
  val fraction = activeCompleted?.let { it.toFloat() / item.total }
  val motion = LocalMotion.current
  val scale = dengMotionScale()
  val muted = MaterialTheme.colorScheme.onSurfaceVariant
  Column(
    verticalArrangement = Arrangement.spacedBy(8.dp),
    modifier = Modifier.fillMaxWidth().testTag(item.id).clearAndSetSemantics {
      contentDescription = name
      stateDescription = status
      progressBarRangeInfo = if (fraction != null) ProgressBarRangeInfo(fraction, 0f..1f)
        else ProgressBarRangeInfo.Indeterminate
    }.padding(16.dp),
  ) {
    if (LocalDensity.current.fontScale >= 1.3f) {
      Text(name)
      Text(status, color = muted)
    } else {
      Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        Text(name, modifier = Modifier.weight(1f))
        Text(status, modifier = Modifier.weight(1f), textAlign = TextAlign.End, color = muted)
      }
    }
    val bar = Modifier.fillMaxWidth()
    // The shared palette also maps secondaryContainer to the accent. The
    // Material default track would therefore look full at every value.
    val track = MaterialTheme.colorScheme.primary.copy(alpha = .18f)
    if (fraction == null) {
      if (scale == 0f || (LocalStyle.current != null && motion == null)) {
        Box(bar.height(4.dp).background(track, CircleShape))
      } else {
        LinearProgressIndicator(modifier = bar, trackColor = track)
      }
    } else if (motion != null && scale > 0f) {
      val fill = remember(item.id) { Animatable(fraction) }
      LaunchedEffect(fraction, motion) {
        fill.animateTo(fraction, tween(motion.ms, easing = motion.easing))
      }
      LinearProgressIndicator(progress = { fill.value }, modifier = bar, trackColor = track)
    } else {
      LinearProgressIndicator(progress = { fraction }, modifier = bar, trackColor = track)
    }
  }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun DengSemanticItemView(
  item: DengUiItem,
  resolveText: (String, Map<String, String>) -> String,
  avatarContent: (@Composable (String, DengUiIcon?) -> Unit)?,
  onTrigger: (DengUiAction) -> Unit,
) {
  when (item) {
    is DengUiItem.Row -> DengRowContent(
      item = item.label(),
      current = false,
      resolveText = resolveText,
      actions = item.actions,
      onTrigger = onTrigger,
      onClick = item.action?.let { act -> { onTrigger(act) } },
    )

    is DengUiItem.TextField -> DengSlotTextFieldLeaf(item, resolveText, onTrigger)

    is DengUiItem.Toggle -> DengSlotToggleLeaf(item, resolveText, onTrigger)

    is DengUiItem.Picker -> {
      val vertical = LocalDensity.current.fontScale >= 1.3f
      if (item.style == DengUiPickerStyle.Menu && LocalStyle.current != null) {
        var expanded by remember(item.id) { mutableStateOf(false) }
        FlowRow(
          Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 6.dp),
          itemVerticalAlignment = Alignment.CenterVertically,
          horizontalArrangement = Arrangement.SpaceBetween,
          maxItemsInEachRow = if (vertical) 1 else 2,
        ) {
          Text(item.title.resolve(resolveText))
          Box {
            TextButton(onClick = { expanded = true }, modifier = Modifier.testTag(item.id)) {
              val label = item.options.firstOrNull { it.value == item.selected }?.label?.resolve(resolveText)
              Text((label ?: item.selected) + " ▾")
            }
            DropdownMenu(expanded = expanded, onDismissRequest = { expanded = false }) {
              item.options.forEach { opt ->
                DropdownMenuItem(text = { Text(opt.label.resolve(resolveText)) },
                  enabled = opt.value != item.selected,
                  modifier = Modifier.testTag(item.id + ":" + opt.value),
                  onClick = { expanded = false; onTrigger(opt.action) })
              }
            }
          }
        }
      } else Column(
        verticalArrangement = Arrangement.spacedBy(8.dp),
        modifier = Modifier
          .fillMaxWidth()
          .testTag(item.id)
          .selectableGroup()
          .padding(16.dp),
      ) {
        Text(item.title.resolve(resolveText), style = MaterialTheme.typography.bodyMedium)
        if (vertical || item.style == DengUiPickerStyle.Menu) {
          item.options.forEach { opt ->
            val selected = opt.value == item.selected
            Row(
              verticalAlignment = Alignment.CenterVertically,
              horizontalArrangement = Arrangement.spacedBy(8.dp),
              modifier = Modifier
                .fillMaxWidth()
                .defaultMinSize(minHeight = 48.dp)
                .clip(RoundedCornerShape(12.dp))
                .testTag(item.id + ":" + opt.value)
                .selectable(selected = selected, role = Role.RadioButton) { if (!selected) onTrigger(opt.action) }
                .padding(horizontal = 8.dp, vertical = 4.dp),
            ) {
              RadioButton(selected = selected, onClick = null)
              Text(
                text = opt.label.resolve(resolveText),
                style = MaterialTheme.typography.bodyLarge,
                modifier = Modifier.weight(1f),
              )
            }
          }
        } else {
          SingleChoiceSegmentedButtonRow(modifier = Modifier.fillMaxWidth()) {
            item.options.forEachIndexed { idx, opt ->
              val selected = opt.value == item.selected
              SegmentedButton(
                modifier = Modifier.testTag(item.id + ":" + opt.value),
                selected = selected,
                onClick = { if (!selected) onTrigger(opt.action) },
                icon = {},
                contentPadding = PaddingValues(horizontal = 4.dp),
                shape = SegmentedButtonDefaults.itemShape(index = idx, count = item.options.size),
              ) {
                Text(
                  text = opt.label.resolve(resolveText),
                  maxLines = 1,
                  overflow = TextOverflow.Ellipsis,
                )
              }
            }
          }
        }
      }
    }

    is DengUiItem.Banner -> {
      val b = item.banner
      Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(8.dp),
        modifier = Modifier
          .fillMaxWidth()
          .padding(horizontal = 16.dp, vertical = 10.dp),
      ) {
        b.icon?.let { ic ->
          DengIcon(ic, size = 16.dp, tint = b.tone.color())
        }
        Text(
          text = b.text.resolve(resolveText),
          style = MaterialTheme.typography.bodySmall,
          color = b.tone.color(),
          modifier = Modifier.weight(1f),
        )
        b.retryAction?.let { retry ->
          TextButton(onClick = { onTrigger(retry) }, modifier = Modifier.testTag(b.id)) {
            Text(b.retryLabel?.resolve(resolveText) ?: LocalLabels.current?.retry ?: resolveText("app.retry", emptyMap()))
          }
        }
      }
    }

    is DengUiItem.Progress -> DengProgress(item, resolveText)
    is DengUiItem.Graphic -> {
      val motion = LocalMotion.current
      val shapes = item.graphic.shapes
      val transform = if (motion != null && motion.shouldReveal(null) &&
        rememberValueReveal(shapes, motion, LocalDurationScale.current)) {
        key(shapes) { revealTransform(motion, true) }
      } else Modifier
      DengGraphicView(item.graphic, resolveText, transform, onTrigger)
    }

    is DengUiItem.Slider -> DengSlotSliderLeaf(item, resolveText, onTrigger)

    is DengUiItem.DatePicker -> DengSemanticDatePickerRow(item, resolveText, onTrigger)

    is DengUiItem.SearchPicker -> DengSlotSearchPickerLeaf(item, resolveText, onTrigger)

    is DengUiItem.Table -> DengDataTable(item, resolveText, onTrigger)

    is DengUiItem.Menu -> {
      var expanded by remember(item.id) { mutableStateOf(false) }
      Box(modifier = Modifier.fillMaxWidth()) {
        Row(
          verticalAlignment = Alignment.CenterVertically,
          horizontalArrangement = Arrangement.spacedBy(12.dp),
          modifier = Modifier
            .fillMaxWidth()
            .defaultMinSize(minHeight = 52.dp)
            .testTag(item.id)
            .clickable(enabled = !item.disabled, role = Role.Button) { expanded = true }
            .padding(horizontal = 16.dp, vertical = 12.dp),
        ) {
          item.icon?.let { ic -> DengIcon(ic, size = 18.dp) }
          Text(item.title.resolve(resolveText), style = MaterialTheme.typography.bodyLarge, modifier = Modifier.weight(1f))
          Icon(
            imageVector = Icons.AutoMirrored.Rounded.KeyboardArrowRight,
            contentDescription = null,
            tint = MaterialTheme.colorScheme.onSurfaceVariant,
          )
        }
        DropdownMenu(expanded = expanded, onDismissRequest = { expanded = false }) {
          item.actions.forEach { btn ->
            DropdownMenuItem(
              text = {
                Text(
                  text = btn.label.resolve(resolveText),
                  color = if (btn.role == DengUiButtonRole.Destructive) MaterialTheme.colorScheme.error
                    else MaterialTheme.colorScheme.onSurface,
                )
              },
              enabled = !btn.disabled,
              leadingIcon = btn.icon?.let { ic -> { DengIcon(ic, size = 18.dp) } },
              onClick = { expanded = false; onTrigger(btn.action) },
            )
          }
        }
      }
    }

    is DengUiItem.Button -> {
      Box(modifier = Modifier.padding(horizontal = 16.dp, vertical = 8.dp)) {
        DengSemanticButtonRow(button = item.button, resolveText = resolveText, onTrigger = onTrigger)
      }
    }

    DengUiItem.Divider -> HorizontalDivider(modifier = Modifier.padding(horizontal = 16.dp))
  }
}

private fun formatSliderNumber(value: Double): String =
  if (value % 1.0 == 0.0) value.toLong().toString() else String.format(Locale.US, "%g", value)

@Composable
private fun DengSearchBar(
  search: DengUiSearch,
  resolveText: (String, Map<String, String>) -> String,
  onTrigger: (DengUiAction) -> Unit,
) {
  val focusRegistry = LocalDengFocusRegistry.current
  val focusRequester = remember(search.id) { FocusRequester() }
  DisposableEffect(focusRegistry, search.id, focusRequester) {
    focusRegistry?.register(search.id, focusRequester)
    onDispose { focusRegistry?.unregister(search.id, focusRequester) }
  }
  LaunchedEffect(focusRegistry, search.id, focusRequester) {
    focusRegistry?.flushPending(search.id, focusRequester)
  }
  var draft by remember(search.id) { mutableStateOf<String?>(null) }
  LaunchedEffect(search.value) { draft = null }
  val activeValue = draft ?: search.value
  val prompt = (search.placeholder ?: DengUiText.Key("app.search", emptyMap())).resolve(resolveText)
  OutlinedTextField(
    value = activeValue,
    onValueChange = { raw ->
      val single = raw.replace("\r", "").replace("\n", "")
      draft = single
      if (single != search.value) search.edit(single)?.let(onTrigger)
    },
    enabled = !search.disabled,
    singleLine = true,
    shape = RoundedCornerShape(14.dp),
    leadingIcon = { Icon(Icons.Rounded.Search, contentDescription = null) },
    trailingIcon = if (activeValue.isNotEmpty() && !search.disabled) {
      {
        IconButton(onClick = {
          draft = ""
          search.edit("")?.let(onTrigger)
        }) {
          Icon(
            Icons.Rounded.Close,
            contentDescription = LocalLabels.current?.done ?: resolveText("app.done", emptyMap()),
          )
        }
      }
    } else null,
    placeholder = { Text(prompt) },
    keyboardOptions = KeyboardOptions(imeAction = ImeAction.Search),
    keyboardActions = KeyboardActions(onSearch = {
      if (!search.disabled) search.onSubmit?.let(onTrigger)
    }),
    modifier = Modifier
      .fillMaxWidth()
      .focusRequester(focusRequester)
      .onFocusChanged { focusRegistry?.setFocused(search.id, it.isFocused) }
      .testTag(search.id),
  )
}

@Composable
private fun DengSlotTextFieldLeaf(
  item: DengUiItem.TextField,
  resolveText: (String, Map<String, String>) -> String,
  onTrigger: (DengUiAction) -> Unit,
) {
  val slots = LocalDengSlots.current
  val cell = remember(slots, item.id) { slots?.cell(item.id) }
  val focusRegistry = LocalDengFocusRegistry.current
  val focusRequester = remember(item.id) { FocusRequester() }
  DisposableEffect(focusRegistry, item.id, focusRequester) {
    focusRegistry?.register(item.id, focusRequester)
    onDispose { focusRegistry?.unregister(item.id, focusRequester) }
  }
  LaunchedEffect(focusRegistry, item.id, focusRequester) {
    focusRegistry?.flushPending(item.id, focusRequester)
  }
  val activeValue = cell?.stringValue ?: item.value
  val activeError = if (cell?.hasErrorText == true) cell.errorText else item.error
  val singleLine = item.maxLines == 1
  val keyboardType = when (item.keyboard) {
    DengUiKeyboard.Default -> KeyboardType.Text
    DengUiKeyboard.Email -> KeyboardType.Email
    DengUiKeyboard.Number -> KeyboardType.Number
    DengUiKeyboard.Decimal -> KeyboardType.Decimal
    DengUiKeyboard.Phone -> KeyboardType.Phone
    DengUiKeyboard.Url -> KeyboardType.Uri
  }
  val imeAction = when (item.submitLabel) {
    DengUiSubmitLabel.Default -> ImeAction.Default
    DengUiSubmitLabel.Done -> ImeAction.Done
    DengUiSubmitLabel.Next -> ImeAction.Next
    DengUiSubmitLabel.Go -> ImeAction.Go
    DengUiSubmitLabel.Search -> ImeAction.Search
    DengUiSubmitLabel.Send -> ImeAction.Send
  }
  val submitHandler: () -> Unit = { if (!item.disabled) item.onSubmit?.let(onTrigger) }
  OutlinedTextField(
    value = activeValue,
    onValueChange = { text -> item.edit(text)?.let(onTrigger) },
    enabled = !item.disabled,
    singleLine = singleLine,
    minLines = item.minLines,
    maxLines = item.maxLines,
    isError = activeError != null,
    supportingText = activeError?.let { err -> { Text(err.resolve(resolveText)) } },
    visualTransformation = if (singleLine && item.secure) PasswordVisualTransformation() else VisualTransformation.None,
    keyboardOptions = if (singleLine) {
      KeyboardOptions(keyboardType = keyboardType, imeAction = imeAction)
    } else KeyboardOptions.Default,
    keyboardActions = if (singleLine && item.onSubmit != null) {
      KeyboardActions(
        onDone = { submitHandler() },
        onNext = { submitHandler() },
        onGo = { submitHandler() },
        onSearch = { submitHandler() },
        onSend = { submitHandler() },
      )
    } else KeyboardActions.Default,
    label = { Text(item.title.resolve(resolveText)) },
    placeholder = item.placeholder?.let { hint -> { Text(hint.resolve(resolveText)) } },
    modifier = Modifier
      .fillMaxWidth()
      .padding(horizontal = 16.dp, vertical = 8.dp)
      .focusRequester(focusRequester)
      .onFocusChanged { focusRegistry?.setFocused(item.id, it.isFocused) }
      .testTag(item.id),
  )
}

@Composable
private fun DengSlotSearchPickerLeaf(
  item: DengUiItem.SearchPicker,
  resolveText: (String, Map<String, String>) -> String,
  onTrigger: (DengUiAction) -> Unit,
) {
  val slots = LocalDengSlots.current
  val cell = remember(slots, item.id) { slots?.cell(item.id) }
  val activeSelected = if (cell?.hasChoiceValue == true) cell.choiceValue else item.selected
  val selectedChoice = activeSelected?.let { sel -> item.options.firstOrNull { it.value == sel } }
  val label = item.title.resolve(resolveText)
  val displayText = when {
    selectedChoice != null -> {
      val base = selectedChoice.label.resolve(resolveText)
      selectedChoice.detail?.let { "$base · ${it.resolve(resolveText)}" } ?: base
    }
    else -> item.placeholder?.resolve(resolveText) ?: ""
  }
  var showDialog by remember(item.id) { mutableStateOf(false) }

  Row(
    verticalAlignment = Alignment.CenterVertically,
    horizontalArrangement = Arrangement.spacedBy(8.dp),
    modifier = Modifier
      .fillMaxWidth()
      .defaultMinSize(minHeight = 52.dp)
      .testTag(item.id)
      .clickable(enabled = !item.disabled, role = Role.Button) { showDialog = true }
      .padding(horizontal = 16.dp, vertical = 12.dp),
  ) {
    Text(label, style = MaterialTheme.typography.bodyLarge, modifier = Modifier.weight(1f))
    Text(
      text = displayText.ifEmpty { "Select" },
      style = MaterialTheme.typography.bodyMedium,
      color = if (selectedChoice == null) MaterialTheme.colorScheme.onSurfaceVariant else MaterialTheme.colorScheme.onSurface,
      maxLines = 1,
    )
    if (item.clearable && activeSelected != null && !item.disabled) {
      IconButton(onClick = { item.select("")?.let(onTrigger) }) {
        Icon(Icons.Rounded.Close, contentDescription = "Clear")
      }
    } else {
      Icon(
        imageVector = Icons.AutoMirrored.Rounded.KeyboardArrowRight,
        contentDescription = null,
        tint = MaterialTheme.colorScheme.onSurfaceVariant,
      )
    }
  }

  if (showDialog) {
    var query by remember(item.id) { mutableStateOf("") }
    val trimmed = query.trim().lowercase()
    val filtered = remember(item.options, trimmed, resolveText) {
      if (trimmed.isEmpty()) item.options
      else item.options.filter { opt ->
        opt.label.resolve(resolveText).lowercase().contains(trimmed) ||
          (opt.detail?.resolve(resolveText)?.lowercase()?.contains(trimmed) == true) ||
          opt.value.lowercase().contains(trimmed)
      }
    }
    AlertDialog(
      onDismissRequest = { showDialog = false },
      title = { Text(label) },
      text = {
        Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
          OutlinedTextField(
            value = query,
            onValueChange = { query = it },
            singleLine = true,
            placeholder = { Text(item.placeholder?.resolve(resolveText) ?: label) },
            leadingIcon = { Icon(Icons.Rounded.Search, contentDescription = null) },
            modifier = Modifier.fillMaxWidth(),
          )
          LazyColumn(modifier = Modifier.fillMaxWidth()) {
            items(filtered, key = { it.value }) { opt ->
              val isSel = opt.value == activeSelected
              Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(10.dp),
                modifier = Modifier
                  .fillMaxWidth()
                  .defaultMinSize(minHeight = 48.dp)
                  .clickable {
                    showDialog = false
                    item.select(opt.value)?.let(onTrigger)
                  }
                  .padding(horizontal = 8.dp, vertical = 8.dp),
              ) {
                opt.icon?.let { ic -> DengIcon(ic, size = 18.dp) }
                Column(modifier = Modifier.weight(1f)) {
                  Text(opt.label.resolve(resolveText), style = MaterialTheme.typography.bodyLarge)
                  opt.detail?.let { d ->
                    Text(d.resolve(resolveText), style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                  }
                }
                if (isSel) {
                  Icon(Icons.Rounded.Check, contentDescription = null, tint = MaterialTheme.colorScheme.primary)
                }
              }
            }
          }
        }
      },
      confirmButton = {
        TextButton(onClick = { showDialog = false }) { Text("Done") }
      },
    )
  }
}

@Composable
private fun DengSlotToggleLeaf(
  item: DengUiItem.Toggle,
  resolveText: (String, Map<String, String>) -> String,
  onTrigger: (DengUiAction) -> Unit,
) {
  val slots = LocalDengSlots.current
  val cell = remember(slots, item.id) { slots?.cell(item.id) }
  val checked = cell?.boolValue ?: item.checked
  Row(
    verticalAlignment = Alignment.CenterVertically,
    horizontalArrangement = Arrangement.spacedBy(12.dp),
    modifier = Modifier
      .fillMaxWidth()
      .defaultMinSize(minHeight = 52.dp)
      .testTag(item.id)
      .toggleable(value = checked, role = Role.Switch) { onTrigger(item.action) }
      .padding(horizontal = 16.dp, vertical = 8.dp),
  ) {
    Column(modifier = Modifier.weight(1f)) {
      Text(
        text = item.title.resolve(resolveText),
        style = MaterialTheme.typography.bodyLarge,
      )
      item.subtitle?.let { sub ->
        Text(
          text = sub.resolve(resolveText),
          style = MaterialTheme.typography.bodySmall,
          color = MaterialTheme.colorScheme.onSurfaceVariant,
        )
      }
    }
    Switch(checked = checked, onCheckedChange = null)
  }
}

@Composable
private fun DengSlotSliderLeaf(
  item: DengUiItem.Slider,
  resolveText: (String, Map<String, String>) -> String,
  onTrigger: (DengUiAction) -> Unit,
) {
  val slots = LocalDengSlots.current
  val cell = remember(slots, item.id) { slots?.cell(item.id) }
  var dragging by remember(item.id) { mutableStateOf(false) }
  var localValue by remember(item.id) { mutableStateOf<Double?>(null) }
  val currentItem by rememberUpdatedState(item)
  val currentOnTrigger by rememberUpdatedState(onTrigger)
  val scope = rememberCoroutineScope()
  val throttle = remember(item.id) {
    DengSliderThrottle(scope = scope) { next ->
      currentItem.edit(next)?.let(currentOnTrigger)
    }
  }
  val modelValue = cell?.numberValue ?: item.value
  LaunchedEffect(modelValue, dragging) {
    if (!dragging) {
      localValue = null
      throttle.syncExternal(modelValue)
    }
  }
  val activeValue = if (dragging) (localValue ?: modelValue) else modelValue
  val activeLabel = if (slots != null) cell?.labelText else item.label
  val displayValue = activeLabel?.resolve(resolveText) ?: formatSliderNumber(activeValue)
  val stepsCount = if (item.step > 0.0) {
    ((item.max - item.min) / item.step).toInt().let { if (it > 1) it - 1 else 0 }
  } else 0
  Column(modifier = Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 10.dp)) {
    Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
      Text(item.title.resolve(resolveText), style = MaterialTheme.typography.bodyLarge)
      Text(displayValue, style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
    }
    Slider(
      value = activeValue.toFloat(),
      onValueChange = { next ->
        val d = next.toDouble()
        dragging = true
        localValue = d
        throttle.onInput(d)
      },
      onValueChangeFinished = {
        val v = localValue
        dragging = false
        localValue = null
        if (v != null) throttle.flush(v) else throttle.flush()
      },
      valueRange = item.min.toFloat()..item.max.toFloat(),
      steps = stepsCount,
      enabled = !item.disabled,
      modifier = Modifier.fillMaxWidth().testTag(item.id),
    )
  }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun DengSemanticDatePickerRow(
  item: DengUiItem.DatePicker,
  resolveText: (String, Map<String, String>) -> String,
  onTrigger: (DengUiAction) -> Unit,
) {
  val slots = LocalDengSlots.current
  val cell = remember(slots, item.id) { slots?.cell(item.id) }
  val activeValue = cell?.stringValue ?: item.value
  var showDateDialog by remember(item.id) { mutableStateOf(false) }
  var showTimeDialog by remember(item.id) { mutableStateOf(false) }
  var pendingDatePart by remember(item.id) { mutableStateOf<String?>(null) }

  val initialDate = remember(activeValue, item.mode) {
    val dateStr = when (item.mode) {
      DengUiDateMode.Date -> activeValue
      DengUiDateMode.DateTime -> activeValue.substringBefore('T')
      DengUiDateMode.Time -> ""
    }
    runCatching { LocalDate.parse(dateStr, DateTimeFormatter.ISO_LOCAL_DATE) }.getOrNull()
  }
  val initialTime = remember(activeValue, item.mode) {
    val timeStr = when (item.mode) {
      DengUiDateMode.Time -> activeValue
      DengUiDateMode.DateTime -> activeValue.substringAfter('T', "")
      DengUiDateMode.Date -> ""
    }
    runCatching { LocalTime.parse(timeStr) }.getOrNull() ?: LocalTime.NOON
  }

  Row(
    verticalAlignment = Alignment.CenterVertically,
    horizontalArrangement = Arrangement.spacedBy(12.dp),
    modifier = Modifier
      .fillMaxWidth()
      .defaultMinSize(minHeight = 52.dp)
      .testTag(item.id)
      .clickable(enabled = !item.disabled, role = Role.Button) {
        if (item.mode == DengUiDateMode.Time) showTimeDialog = true else showDateDialog = true
      }
      .padding(horizontal = 16.dp, vertical = 12.dp),
  ) {
    Text(item.title.resolve(resolveText), style = MaterialTheme.typography.bodyLarge, modifier = Modifier.weight(1f))
    Text(activeValue, style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
  }

  if (showDateDialog) {
    val minDate = remember(item.min, item.mode) {
      item.min?.substringBefore('T')?.let { runCatching { LocalDate.parse(it) }.getOrNull() }
    }
    val maxDate = remember(item.max, item.mode) {
      item.max?.substringBefore('T')?.let { runCatching { LocalDate.parse(it) }.getOrNull() }
    }
    val selectable = remember(minDate, maxDate) {
      object : SelectableDates {
        override fun isSelectableDate(utcTimeMillis: Long): Boolean {
          val d = Instant.ofEpochMilli(utcTimeMillis).atZone(ZoneOffset.UTC).toLocalDate()
          if (minDate != null && d < minDate) return false
          if (maxDate != null && d > maxDate) return false
          return true
        }
      }
    }
    val state = rememberDatePickerState(
      initialSelectedDateMillis = initialDate?.atStartOfDay(ZoneOffset.UTC)?.toInstant()?.toEpochMilli(),
      selectableDates = selectable,
    )
    DatePickerDialog(
      onDismissRequest = { showDateDialog = false },
      confirmButton = {
        TextButton(onClick = {
          showDateDialog = false
          val millis = state.selectedDateMillis ?: return@TextButton
          val picked = Instant.ofEpochMilli(millis).atZone(ZoneOffset.UTC).toLocalDate()
            .format(DateTimeFormatter.ISO_LOCAL_DATE)
          if (item.mode == DengUiDateMode.Date) {
            item.edit(picked)?.let(onTrigger)
          } else {
            pendingDatePart = picked
            showTimeDialog = true
          }
        }) { Text(LocalLabels.current?.done ?: resolveText("app.done", emptyMap())) }
      },
      dismissButton = {
        TextButton(onClick = { showDateDialog = false }) {
          Text(LocalLabels.current?.cancel ?: resolveText("app.cancel", emptyMap()))
        }
      },
    ) {
      DatePicker(state = state)
    }
  }

  if (showTimeDialog) {
    val timeState = rememberTimePickerState(initialHour = initialTime.hour, initialMinute = initialTime.minute)
    AlertDialog(
      onDismissRequest = { showTimeDialog = false; pendingDatePart = null },
      text = { TimePicker(state = timeState) },
      confirmButton = {
        TextButton(onClick = {
          showTimeDialog = false
          val timeFormatted = String.format(Locale.US, "%02d:%02d", timeState.hour, timeState.minute)
          val full = if (item.mode == DengUiDateMode.DateTime) {
            val d = pendingDatePart ?: item.value.substringBefore('T')
            "${d}T$timeFormatted"
          } else timeFormatted
          pendingDatePart = null
          item.edit(full)?.let(onTrigger)
        }) { Text(LocalLabels.current?.done ?: resolveText("app.done", emptyMap())) }
      },
      dismissButton = {
        TextButton(onClick = { showTimeDialog = false; pendingDatePart = null }) {
          Text(LocalLabels.current?.cancel ?: resolveText("app.cancel", emptyMap()))
        }
      },
    )
  }
}
