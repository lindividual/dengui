package ai.dengui.android

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.Immutable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.paneTitle
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp

/** A single elevated surface around platform buttons. The caller owns safe insets. */
@Composable
fun DengFloatingToolbar(
  modifier: Modifier = Modifier,
  surface: Color = MaterialTheme.colorScheme.surface,
  outline: Color = MaterialTheme.colorScheme.outlineVariant,
  content: @Composable RowScope.() -> Unit,
) {
  Surface(modifier = modifier, shape = CircleShape, color = surface,
    border = BorderStroke(1.dp, outline), shadowElevation = 8.dp) {
    Row(Modifier.padding(4.dp), verticalAlignment = Alignment.CenterVertically,
      horizontalArrangement = Arrangement.spacedBy(4.dp), content = content)
  }
}

/** A selectable group of peer destinations. Use one selected state from the model. */
@Composable
fun DengFloatingNavigationBar(
  modifier: Modifier = Modifier,
  surface: Color = MaterialTheme.colorScheme.surface,
  outline: Color = MaterialTheme.colorScheme.outlineVariant,
  content: @Composable RowScope.() -> Unit,
) {
  DengFloatingToolbar(modifier.selectableGroup(), surface, outline, content)
}

@Immutable
data class DengUiFloatingBars(val navigation: String?, val toolbar: String?)

internal data class DengBarPlacement(
  val toolbar: DengUiSection?,
  val commands: List<DengUiButton>,
)

// Consume only well-formed groups in their original order. A bad reference
// leaves the controls available in the normal page and navigation renderers.
internal fun DengUiScreen.barPlacement(): DengBarPlacement? {
  val hint = floatingBars ?: return null
  if (style == null || layout == null) return null
  val routes = destinations()
  if (hint.navigation != null) {
    if (routes == null || routes.spec.section != hint.navigation ||
        routes.spec.style != "bottom" || routes.section.composition != null) return null
  } else if (navigation != null || hint.toolbar == null) return null
  val id = hint.toolbar ?: return DengBarPlacement(null, emptyList())
  val index = if (routes == null) 0 else 1
  val group = layout.getOrNull(index) ?: return null
  val section = sections.getOrNull(index) ?: return null
  if (!group.valid || group.columns != 1 || group.count != 1 || id.isEmpty() ||
      section.id != id || hint.navigation == id || section.header?.resolve { key, _ -> key }.isNullOrBlank() ||
      section.footer != null || section.reorderable || section.composition != null ||
      section.items.isEmpty()) return null
  val seen = routes?.buttons.orEmpty().mapTo(mutableSetOf()) { it.id }
  val commands = section.items.map { item ->
    val command = (item as? DengUiItem.Button)?.button ?: return null
    if (command.id.isEmpty() || command.label.resolve { key, _ -> key }.isBlank() ||
        !seen.add(command.id)) return null
    command
  }
  return DengBarPlacement(section, commands)
}

@Composable
internal fun DengSelectionToolbar(
  bar: DengBarPlacement,
  resolveText: (String, Map<String, String>) -> String,
  activate: (DengUiAction) -> Unit,
) {
  val title = bar.toolbar?.header?.resolve(resolveText) ?: return
  Row(Modifier.fillMaxWidth().padding(16.dp), horizontalArrangement = Arrangement.Center) {
    DengFloatingToolbar(Modifier.semantics { paneTitle = title }) {
      Row(Modifier.horizontalScroll(rememberScrollState())) {
        bar.commands.forEach { button ->
          TextButton(onClick = { activate(button.action) }, enabled = !button.disabled,
            modifier = Modifier.widthIn(min = 48.dp).heightIn(min = 48.dp).testTag(button.id)) {
            if (button.icon != null) DengIcon(button.icon, size = 20.dp)
            Text(button.label.resolve(resolveText), modifier = Modifier.padding(horizontal = 6.dp),
              color = if (button.role == DengUiButtonRole.Destructive && !button.disabled)
                MaterialTheme.colorScheme.error else Color.Unspecified)
          }
        }
      }
    }
  }
}
