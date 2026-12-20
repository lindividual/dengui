package ai.dengui.android

import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.TextButton
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.paneTitle
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

@Immutable
data class DengUiNavigation(
  val section: String, val selected: String, val railWidth: Int,
  val style: String? = null, val destinations: List<String>? = null,
) {
  internal val valid get() = when (style) {
    null -> railWidth == 0 || railWidth in 208..320
    "rail" -> railWidth in 80..128
    "sidebar" -> railWidth in 208..320
    "top", "bottom", "tabs", "menu" -> railWidth == 0
    else -> false
  }
}

@Immutable
internal data class DengDestinations(
  val spec: DengUiNavigation, val title: DengUiText, val buttons: List<DengUiButton>, val section: DengUiSection,
) {
  val rail get() = spec.railWidth > 0
  val top get() = spec.style in listOf("top", "tabs", "menu")
}

// An older or invalid extension leaves the original section visible.
internal fun DengUiScreen.destinations(): DengDestinations? {
  val spec = navigation ?: return null
  val first = layout?.firstOrNull() ?: return null
  val section = sections.firstOrNull() ?: return null
  val title = section.header ?: return null
  if (style == null || !first.valid || first.count != 1 || first.columns != 1 ||
      section.id != spec.section || section.footer != null || section.items.size < 2 ||
      !spec.valid || (spec.destinations == null) != (section.composition == null)) return null
  val expected = spec.destinations?.toSet()
  if (expected != null && (expected.size < 2 || expected.size != spec.destinations.size)) return null
  val ids = HashSet<String>()
  val buttons = section.items.mapNotNull {
    if (expected != null && (it as? DengUiItem.Button)?.button?.id !in expected) return@mapNotNull null
    val button = (it as? DengUiItem.Button)?.button ?: return null
    if (button.id.isEmpty() || !ids.add(button.id) || button.role == DengUiButtonRole.Destructive) return null
    button
  }
  if (expected != null && ids != expected) return null
  if (buttons.none { it.id == spec.selected && !it.disabled }) return null
  return DengDestinations(spec, title, buttons, section)
}

@Composable
internal fun DengStyledWindow(
  modifier: Modifier, style: DengUiStyle, destinations: DengDestinations?,
  resolveText: (String, Map<String, String>) -> String,
  activate: (DengUiAction) -> Unit,
  accessory: @Composable (DengUiItem) -> Unit,
  hasRoute: Boolean = false,
  bars: DengBarPlacement? = null,
  panes: @Composable RowScope.() -> Unit,
) {
  val spacing = Arrangement.spacedBy(style.gap.dp)
  if (destinations == null) {
    if (bars?.toolbar == null) {
      Row(modifier, horizontalArrangement = spacing, content = panes)
    } else {
      Column(modifier) {
        Row(Modifier.fillMaxWidth().weight(1f), horizontalArrangement = spacing, content = panes)
        DengSelectionToolbar(bars, resolveText, activate)
      }
    }
    return
  }
  val title = destinations.title.resolve(resolveText)
  // Keep the editable pane and scroll state at the same composition slot
  // when changing placement. Reset the pane only on a real route change.
  Column(modifier) {
    if (destinations.top) {
      DengNavigation(destinations, title, style, resolveText, activate, accessory)
    }
    Row(Modifier.fillMaxWidth().weight(1f)) {
      if (destinations.rail) {
        DengNavigation(destinations, title, style, resolveText, activate, accessory)
      }
      if (hasRoute) {
        Row(Modifier.weight(1f).fillMaxHeight(), horizontalArrangement = spacing, content = panes)
      } else {
        key(destinations.spec.selected) {
          Row(Modifier.weight(1f).fillMaxHeight(), horizontalArrangement = spacing, content = panes)
        }
      }
    }
    if (bars?.toolbar != null) {
      DengSelectionToolbar(bars, resolveText, activate)
    } else if (bars != null) {
      DengFloatingNavigationBar(Modifier.fillMaxWidth().padding(16.dp)) {
        DengNavigation(destinations, title, style, resolveText, activate, accessory)
      }
    } else if (!destinations.rail && !destinations.top) {
      DengNavigation(destinations, title, style, resolveText, activate, accessory)
    }
  }
}

@Composable
private fun DengNavigation(
  routes: DengDestinations, title: String, style: DengUiStyle,
  resolveText: (String, Map<String, String>) -> String,
  activate: (DengUiAction) -> Unit, accessory: @Composable (DengUiItem) -> Unit,
) {
  val base = Modifier.selectableGroup().semantics { paneTitle = title }
    .background(MaterialTheme.colorScheme.surface)
  val selected = routes.spec.selected
  val tree = routes.section.composition
  val menu = routes.spec.style == "menu"
  var expanded by remember(routes.spec.section, menu) { mutableStateOf(false) }
  val trigger: (DengUiAction) -> Unit = { expanded = false; activate(it) }
  val custom = @Composable { modifier: Modifier ->
    if (tree != null) {
      val items = routes.section.items
      DengComposition(tree, items, resolveText, trigger, modifier, routes.spec) { slot ->
        val item = items[slot]
        val button = (item as? DengUiItem.Button)?.button
        if (button != null && routes.spec.destinations?.contains(button.id) == true) {
          key(button.id) {
            Destination(Modifier, button, button.id == selected, routes.spec.style != "rail",
              style, resolveText, trigger)
          }
        } else accessory(item)
      }
    }
  }
  if (menu) {
    Box(base.fillMaxWidth()) {
      TextButton(onClick = { expanded = true }) { Text(title) }
      DropdownMenu(expanded = expanded, onDismissRequest = { expanded = false }) {
        if (tree != null) custom(Modifier.width(288.dp))
        else routes.buttons.forEach { button ->
          Destination(Modifier.fillMaxWidth(), button, button.id == selected, true, style, resolveText, trigger)
        }
      }
    }
    return
  }
  if (tree != null) {
    custom(if (routes.rail) base.width(routes.spec.railWidth.dp).verticalScroll(rememberScrollState())
           else base.fillMaxWidth())
    return
  }
  val state = rememberLazyListState()
  val viewport by remember(state) { derivedStateOf { state.layoutInfo.viewportSize } }
  val index = routes.buttons.indexOfFirst { it.id == selected }
  LaunchedEffect(selected, index, viewport) {
    val layout = state.layoutInfo
    if (layout.visibleItemsInfo.none {
        it.index == index && it.offset >= layout.viewportStartOffset &&
          it.offset + it.size <= layout.viewportEndOffset
      }) state.scrollToItem(index)
  }
  if (routes.rail) {
    LazyColumn(
      modifier = base.width(routes.spec.railWidth.dp).fillMaxHeight(),
      state = state, verticalArrangement = Arrangement.spacedBy(4.dp),
      contentPadding = PaddingValues(horizontal = if (routes.spec.style == "rail") 4.dp else 10.dp, vertical = style.inset.dp),
    ) {
      items(routes.buttons, key = { it.id }) { button ->
        Destination(Modifier.fillMaxWidth(), button, button.id == selected, routes.spec.style != "rail", style, resolveText, activate)
      }
    }
  } else {
    BoxWithConstraints(base.fillMaxWidth()) {
      val count = routes.buttons.size
      val slot = maxOf((64 * maxOf(1f, LocalDensity.current.fontScale)).dp,
        (maxWidth - 16.dp - 4.dp * (count - 1)) / count)
      LazyRow(
        modifier = Modifier.fillMaxWidth(), state = state,
        contentPadding = PaddingValues(horizontal = 8.dp, vertical = 6.dp),
        horizontalArrangement = Arrangement.spacedBy(4.dp),
      ) {
        items(routes.buttons, key = { it.id }) { button ->
          Destination(Modifier.width(slot), button, button.id == selected, routes.spec.style == "top", style, resolveText, activate)
        }
      }
    }
  }
}

@Composable
private fun Destination(
  modifier: Modifier, button: DengUiButton, selected: Boolean, rail: Boolean,
  style: DengUiStyle, resolveText: (String, Map<String, String>) -> String, activate: (DengUiAction) -> Unit,
) {
  val colors = MaterialTheme.colorScheme
  val foreground by animateColorAsState(
    if (selected) colors.onPrimary else colors.onSurfaceVariant,
    tween(style.motionMs), label = "destination label",
  )
  val background by animateColorAsState(
    if (selected) colors.primary else Color.Transparent,
    tween(style.motionMs), label = "destination selection",
  )
  val control = modifier.heightIn(min = if (rail) 48.dp else 54.dp).testTag(button.id)
    .clip(RoundedCornerShape(minOf(16, style.radius).dp)).background(background)
    .selectable(selected, enabled = !button.disabled, role = Role.Tab) { activate(button.action) }
    .padding(horizontal = if (rail) 14.dp else 6.dp, vertical = if (rail) 8.dp else 6.dp)
  val tint = if (button.disabled) foreground.copy(alpha = 0.45f) else foreground
  val content = @Composable {
    button.icon?.let { DengIcon(it, size = 20.dp, tint = tint) }
    Text(
      button.label.resolve(resolveText), color = tint,
      fontWeight = if (selected) FontWeight.Bold else FontWeight.Medium,
      fontSize = if (rail) 16.sp else 13.sp, lineHeight = if (rail) 20.sp else 16.sp,
      textAlign = if (rail) TextAlign.Start else TextAlign.Center, maxLines = 2,
      overflow = TextOverflow.Ellipsis,
    )
  }
  if (rail) Row(control, horizontalArrangement = Arrangement.spacedBy(10.dp),
    verticalAlignment = Alignment.CenterVertically) { content() }
  else Column(control, verticalArrangement = Arrangement.spacedBy(3.dp, Alignment.CenterVertically),
    horizontalAlignment = Alignment.CenterHorizontally) { content() }
}
