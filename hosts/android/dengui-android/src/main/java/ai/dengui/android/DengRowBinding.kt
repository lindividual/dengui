package ai.dengui.android

import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.remember

@Immutable
internal data class DengRowLabel(
  val id: String,
  val title: DengUiText,
  val subtitle: DengUiText?,
  val value: DengUiText?,
  val icon: DengUiIcon?,
  val tone: DengUiTone,
  val accessory: DengUiAccessory,
  val disabled: Boolean,
  val content: DengNode? = null,
)

internal fun DengUiItem.Row.label() =
  DengRowLabel(id, title, subtitle, value, icon, tone, accessory, disabled, content)

private class RowClick : () -> Unit {
  var target: (() -> Unit)? = null
  override fun invoke() { target?.invoke() }
}

@Composable
internal fun rememberRowClick(
  owner: Any,
  index: Int,
  row: DengRowLabel,
  confirm: DengUiConfirm?,
  trigger: () -> Unit,
): () -> Unit {
  val click = remember(owner, index, row, confirm) { RowClick() }
  DisposableEffect(click) { onDispose { click.target = null } }
  SideEffect { click.target = if (row.disabled) null else trigger }
  return click
}
