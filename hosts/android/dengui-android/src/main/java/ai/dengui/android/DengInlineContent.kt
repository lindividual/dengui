package ai.dengui.android

import androidx.compose.animation.core.*
import androidx.compose.foundation.LocalIndication
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.ui.graphics.TransformOrigin
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.platform.LocalLayoutDirection

import androidx.compose.foundation.layout.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.*
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import org.json.JSONObject

/** Optional application override. The system animation scale still wins. */
val LocalDengMotionEnabled = compositionLocalOf { true }

internal fun dengPressScale(scale: Float): Float =
  if (scale.isFinite()) scale.coerceIn(0.9f, 1f) else 1f

/** Retains normal indication, keyboard, disabled state and accessibility actions. */
@Composable
fun Modifier.dengClickable(
  enabled: Boolean = true, role: Role = Role.Button, scale: Float = LocalDengMotionTheme.current.pressScale, onClick: () -> Unit
): Modifier {
  val source = remember { MutableInteractionSource() }
  val pressed by source.collectIsPressedAsState()
  val motion = LocalDengMotionEnabled.current && dengMotionScale() > 0f
  val theme = LocalDengMotionTheme.current
  val amount by animateFloatAsState(
    if (motion && pressed && enabled) dengPressScale(scale) else 1f,
    if (!motion) snap() else if (pressed) tween(theme.press) else spring(0.72f, 410f * 320f * 320f / (theme.release * theme.release)),
    label = "Dengui press"
  )
  return graphicsLayer {
    scaleX = if (motion) amount else 1f
    scaleY = scaleX
  }.clickable(interactionSource = source, indication = LocalIndication.current,
    enabled = enabled, role = role, onClick = onClick)
}

enum class DengArrival(internal val x: Float, internal val y: Float,
                       internal val scale: Float, internal val opacity: Float) {
  Page(0f, 21f, .975f, .32f), Detail(34f, 5f, .954f, .3f),
  Returning(-26f, 0f, .985f, .5f), Reply(0f, 12f, 1f, .15f)
}

/** Animate a route change without composing the outgoing page twice. */
@Composable
fun Modifier.dengArrival(key: Any?, style: DengArrival = DengArrival.Page): Modifier {
  val enabled = LocalDengMotionEnabled.current && dengMotionScale() > 0f
  val theme = LocalDengMotionTheme.current
  val phase = remember { Animatable(0f) }
  val direction = LocalLayoutDirection.current
  var previous by remember { mutableStateOf(key) }
  LaunchedEffect(key, enabled) {
    val changed = previous != key
    previous = key
    if (enabled && changed) {
      phase.snapTo(1f)
      phase.animateTo(0f, tween(theme.route, easing = LinearOutSlowInEasing))
    } else phase.snapTo(0f)
  }
  return graphicsLayer {
    val amount = if (enabled) phase.value else 0f
    transformOrigin = TransformOrigin(.5f, 0f)
    alpha = 1f - amount * (1f - style.opacity)
    scaleX = 1f - amount * (1f - style.scale)
    scaleY = scaleX
    translationX = style.x.dp.toPx() * amount * (if (direction == LayoutDirection.Rtl) -1 else 1)
    translationY = style.y.dp.toPx() * amount
  }
}

/** A single stack embedded in the parent's existing scrolling surface. */
@Immutable
@ConsistentCopyVisibility
data class DengInlinePage internal constructor(
  internal val screen: DengUiScreen,
  internal val sections: Map<String, String>,
  internal val items: Map<String, String>,
  internal val wrap: Set<String>,
) {
  val id: String get() = screen.id

  companion object {
    fun fromJson(value: JSONObject): DengInlinePage {
      val screen = DengUiScreen.fromJson(value)
      require(screen.sheets.isEmpty() && screen.rowSource == null &&
        screen.navigation == null && screen.presentation == null && screen.route == null) {
        "Inline content needs a flat semantic screen"
      }
      val names = value.getJSONObject("inline")
      fun variants(key: String): Map<String, String> {
        val obj = names.getJSONObject(key)
        return obj.keys().asSequence().associateWith { obj.getString(it) }
      }
      val rows = names.getJSONArray("wrap")
      return DengInlinePage(screen, variants("sections"), variants("items"),
        (0 until rows.length()).map { rows.getString(it) }.toSet())
    }
  }
}

/** Local themes receive resolved values and gated actions, not wire events. */
class DengInlineControl internal constructor(
  val id: String,
  val variant: String,
  val title: String,
  val kind: Kind,
  val subtitle: String? = null,
  val value: String? = null,
  val icon: String? = null,
  val disabled: Boolean = false,
) {
  class Option(val id: String, val label: String, val choose: () -> Unit)
  sealed interface Kind
  data object Label : Kind
  class Button(val role: String, val activate: () -> Unit) : Kind
  class ActionRow(val activate: () -> Unit) : Kind
  class Picker(val options: List<Option>) : Kind
  class Toggle(val checked: Boolean, val change: () -> Unit) : Kind
  class Field(val multiline: Boolean, val edit: (String) -> Unit) : Kind
  class Slider(val value: Double, val min: Double, val max: Double, val step: Double, val label: String?, val edit: (Double) -> Unit) : Kind
  class DatePicker(val value: String, val mode: DengUiDateMode, val min: String?, val max: String?, val edit: (String) -> Unit) : Kind
  class Menu(val actions: List<Option>) : Kind

  companion object {
    internal fun make(
      item: DengUiItem,
      page: DengInlinePage,
      resolve: (String, Map<String, String>) -> String,
      trigger: (DengUiAction) -> Unit,
    ): DengInlineControl? {
      val id = item.slotKey(0) as? String ?: return null
      val variant = page.items[id].orEmpty()
      return when (item) {
        is DengUiItem.Row -> {
          val rowKind = item.action?.let { act -> ActionRow { if (!item.disabled) trigger(act) } } ?: Label
          DengInlineControl(id, variant, item.title.resolve(resolve), rowKind,
            item.subtitle?.resolve(resolve), item.value?.resolve(resolve), item.icon?.wire, item.disabled)
        }
        is DengUiItem.Button -> item.button.let { b ->
          DengInlineControl(id, variant, b.label.resolve(resolve),
            Button(b.role.wire) { if (!b.disabled) trigger(b.action) }, icon = b.icon?.wire,
            disabled = b.disabled)
        }
        is DengUiItem.Picker -> DengInlineControl(id, variant, item.title.resolve(resolve),
          Picker(item.options.map { option ->
            Option(option.value, option.label.resolve(resolve)) { trigger(option.action) }
          }), value = item.selected)
        is DengUiItem.Toggle -> DengInlineControl(id, variant, item.title.resolve(resolve),
          Toggle(item.checked) { trigger(item.action) }, item.subtitle?.resolve(resolve))
        is DengUiItem.TextField -> DengInlineControl(id, variant, item.title.resolve(resolve),
          Field(item.maxLines > 1) { edit -> item.edit(edit)?.let(trigger) },
          item.placeholder?.resolve(resolve), item.value, disabled = item.disabled)
        is DengUiItem.Slider -> DengInlineControl(id, variant, item.title.resolve(resolve),
          Slider(item.value, item.min, item.max, item.step, item.label?.resolve(resolve)) { edit ->
            item.edit(edit)?.let(trigger)
          }, item.label?.resolve(resolve), disabled = item.disabled)
        is DengUiItem.DatePicker -> DengInlineControl(id, variant, item.title.resolve(resolve),
          DatePicker(item.value, item.mode, item.min, item.max) { edit ->
            item.edit(edit)?.let(trigger)
          }, value = item.value, disabled = item.disabled)
        is DengUiItem.Menu -> DengInlineControl(id, variant, item.title.resolve(resolve),
          Menu(item.actions.map { btn ->
            Option(btn.id, btn.label.resolve(resolve)) { if (!item.disabled && !btn.disabled) trigger(btn.action) }
          }), icon = item.icon?.wire, disabled = item.disabled)
        else -> null
      }
    }
  }
}

/** Inline content never creates a second navigation host, runtime or scroll
 * surface. Invoke the final argument of control for the stock semantic row. */
@Composable
fun DengInlineContent(
  page: DengInlinePage,
  dispatch: (JSONObject) -> Unit,
  modifier: Modifier = Modifier,
  spacing: Dp = 16.dp,
  gap: Dp = 8.dp,
  resolveText: (String, Map<String, String>) -> String = { key, _ -> key },
  graphicCaption: (@Composable (String, String) -> Unit)? = null,
  section: @Composable (String, @Composable () -> Unit) -> Unit = { _, body -> body() },
  control: @Composable (DengInlineControl, @Composable () -> Unit) -> Unit = { _, fallback -> fallback() },
) {
  var pending by remember(page) { mutableStateOf<DengUiAction?>(null) }
  val current by rememberUpdatedState(page)
  val trigger = rememberActionHandler { action ->
    if (pending == null && !action.dismissSheet && action.openSheet == null && action.eventJson != null) {
      if (action.confirm == null) dispatch(action.eventJson) else pending = action
    }
  }
  Column(modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(spacing)) {
    for (group in page.screen.sections) key(group.id) {
      section(page.sections[group.id].orEmpty()) {
        Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(gap)) {
          group.header?.let {
            Text(it.resolve(resolveText), Modifier.semantics { heading() }, style = MaterialTheme.typography.labelLarge)
          }
          val rows: @Composable () -> Unit = {
            group.items.forEachIndexed { index, item ->
              item.WithItemKey(index) {
                val fallback: @Composable () -> Unit = {
                  DengSemanticItemView(item, resolveText, null, trigger)
                }
                val cell = DengInlineControl.make(item, page, resolveText, trigger)
                if (item is DengUiItem.Graphic && graphicCaption != null) {
                  DengGraphicView(item.graphic, resolveText, Modifier, trigger, graphicCaption)
                } else if (cell == null) fallback() else control(cell, fallback)
              }
            }
          }
          if (group.id in page.wrap) {
            FlowRow(horizontalArrangement = Arrangement.spacedBy(gap), verticalArrangement = Arrangement.spacedBy(gap),
              itemVerticalAlignment = Alignment.CenterVertically) { rows() }
          } else rows()
          group.footer?.let { Text(it.resolve(resolveText), style = MaterialTheme.typography.bodySmall) }
        }
      }
    }
  }
  val action = pending
  val prompt = action?.confirm
  if (action != null && prompt != null) {
    AlertDialog(
      onDismissRequest = { pending = null },
      title = { Text(prompt.title.resolve(resolveText)) },
      text = { prompt.body?.let { Text(it.resolve(resolveText)) } },
      confirmButton = {
        TextButton(onClick = {
          if (current == page && pending === action) {
            pending = null
            action.eventJson?.let(dispatch)
          }
        }) {
          Text(prompt.confirmLabel.resolve(resolveText),
            color = if (prompt.destructive) MaterialTheme.colorScheme.error else MaterialTheme.colorScheme.primary)
        }
      },
      dismissButton = {
        TextButton(onClick = { pending = null }) { Text(prompt.cancelLabel?.resolve(resolveText) ?: "Cancel") }
      },
    )
  }
}
