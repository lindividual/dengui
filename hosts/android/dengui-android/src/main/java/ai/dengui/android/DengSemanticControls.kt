package ai.dengui.android

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.tween
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.ui.layout.LayoutCoordinates
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.layout.width
import androidx.compose.material.icons.rounded.DragHandle
import androidx.compose.material.icons.rounded.KeyboardArrowDown
import androidx.compose.material.icons.rounded.KeyboardArrowUp
import androidx.compose.material.icons.rounded.UnfoldMore
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.zIndex
import androidx.compose.foundation.lazy.items
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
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
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.input.key.key
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.input.VisualTransformation
import androidx.compose.foundation.layout.defaultMinSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.KeyboardArrowRight
import androidx.compose.material.icons.rounded.CheckCircle
import androidx.compose.material.icons.rounded.Check
import androidx.compose.material.icons.rounded.MoreVert
import androidx.compose.material.icons.rounded.Search
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.DatePicker
import androidx.compose.material3.DatePickerDialog
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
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
import androidx.compose.material3.rememberDatePickerState
import androidx.compose.material3.rememberTimePickerState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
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
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.unit.Dp
import kotlinx.coroutines.Dispatchers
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
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import java.time.Instant
import java.time.LocalDate
import java.time.LocalTime
import java.time.ZoneOffset
import java.time.format.DateTimeFormatter
import java.util.Locale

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

@OptIn(ExperimentalFoundationApi::class)
@Composable
internal fun DengRowContent(
  item: DengRowLabel,
  current: Boolean,
  resolveText: (String, Map<String, String>) -> String,
  actions: List<DengUiButton>,
  onTrigger: ((DengUiAction) -> Unit)?,
  onClick: (() -> Unit)?,
) {
  val customSlot = item.content
  var menuOpen by remember(item.id, actions) { mutableStateOf(false) }
  val hasMenu = actions.isNotEmpty() && !item.disabled && onTrigger != null
  val row = Modifier.fillMaxWidth()
    .defaultMinSize(minHeight = if (onClick == null) 48.dp else 52.dp)
    .then(if (current) Modifier.semantics { selected = true } else Modifier)
  val tappable = when {
    hasMenu -> row.testTag(item.id).dengAnchor(item.id).combinedClickable(
      enabled = !item.disabled,
      onClick = { onClick?.invoke() },
      onLongClick = { menuOpen = true },
    )
    onClick != null -> row.testTag(item.id).dengAnchor(item.id).clickable(enabled = !item.disabled, role = Role.Button, onClick = onClick)
    else -> row
  }
  if (customSlot != null) {
    Box(modifier = tappable) {
      DengComposition(customSlot, emptyList(), resolveText, onTrigger ?: {}) {}
      if (hasMenu) {
        DropdownMenu(expanded = menuOpen, onDismissRequest = { menuOpen = false }) {
          actions.forEach { btn ->
            DropdownMenuItem(
              text = { Text(btn.label.resolve(resolveText)) },
              enabled = !btn.disabled,
              onClick = { menuOpen = false; onTrigger?.invoke(btn.action) },
            )
          }
        }
      }
    }
    return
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
internal fun DengReorderableSection(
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
  val handleCoords = remember(section.id, baseIds) { mutableMapOf<String, LayoutCoordinates>() }
  var containerCoords by remember(section.id) { mutableStateOf<LayoutCoordinates?>(null) }
  val currentSection by rememberUpdatedState(section)
  val currentOnTrigger by rememberUpdatedState(onTrigger)

  Surface(
    shape = RoundedCornerShape((LocalStyle.current?.radius ?: 18).dp),
    color = MaterialTheme.colorScheme.surfaceContainerLow,
    modifier = Modifier.fillMaxWidth(),
  ) {
    Column(
      modifier = Modifier
        .fillMaxWidth()
        .onGloballyPositioned { containerCoords = it }
        // Track drags in fixed section coordinates so reordering rows and translating
        // the dragged row never corrupt pointer deltas or lose progress across slow frames.
        .pointerInput(section.id, baseIds) {
          awaitEachGesture {
            val down = awaitFirstDown(requireUnconsumed = false)
            val container = containerCoords
            if (container == null || !container.isAttached) return@awaitEachGesture
            val id = handleCoords.entries.firstOrNull { (_, coords) ->
              coords.isAttached && container.localBoundingBoxOf(coords, clipBounds = false).contains(down.position)
            }?.key ?: return@awaitEachGesture
            val startY = down.position.y
            down.consume()
            draggingId = id
            dragOffsetY = 0f
            var committed = false
            try {
              while (true) {
                val event = awaitPointerEvent()
                val change = event.changes.firstOrNull { it.id == down.id } ?: break
                if (!change.pressed) {
                  if (change.isConsumed) break
                  change.consume()
                  val (finalOrder, _) = reorderPreview(baseIds, id, change.position.y - startY, heights)
                  val action = if (finalOrder != baseIds) currentSection.reorderAction(finalOrder) else null
                  draggingId = null
                  dragOffsetY = 0f
                  if (action != null) {
                    // Hold finalOrder until baseIds updates to avoid a snap-back frame before dispatch commits.
                    order = finalOrder
                    committed = true
                    currentOnTrigger(action)
                  } else {
                    order = baseIds
                  }
                  break
                }
                change.consume()
                val distance = change.position.y - startY
                val (preview, offset) = reorderPreview(baseIds, id, distance, heights)
                if (preview != order) order = preview
                dragOffsetY = offset
              }
            } finally {
              if (!committed) {
                draggingId = null
                dragOffsetY = 0f
                order = baseIds
              }
            }
          }
        },
    ) {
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
                .onGloballyPositioned { coords ->
                  handleCoords[id] = coords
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
          val cellSlot = row.cellContents[ci]
          if (cellSlot != null) {
            Box(
              modifier = Modifier
                .width((col.width ?: 110).dp)
                .padding(horizontal = 12.dp, vertical = 10.dp),
            ) {
              DengComposition(cellSlot, emptyList(), resolveText, onTrigger) {}
            }
          } else {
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
      }
      if (idx + 1 < item.rows.size) {
        HorizontalDivider(color = MaterialTheme.colorScheme.outlineVariant.copy(alpha = 0.5f))
      }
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
  val tagged = modifier.testTag(button.id).dengAnchor(button.id)
  val sectionSlot = if (customLabel == null) button.content else null
  if (sectionSlot != null) {
    Box(
      modifier = tagged
        .clickable(enabled = !button.disabled, role = Role.Button) { onTrigger(button.action) },
    ) {
      DengComposition(sectionSlot, emptyList(), resolveText, onTrigger) {}
    }
    return
  }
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
private fun DengRichText(
  text: DengUiText,
  style: TextStyle,
  color: Color,
  resolveText: (String, Map<String, String>) -> String,
) {
  when (text) {
    is DengUiText.Rich -> {
      val primaryColor = MaterialTheme.colorScheme.primary
      val mutedColor = MaterialTheme.colorScheme.onSurfaceVariant
      val errorColor = MaterialTheme.colorScheme.error
      val annotated = buildAnnotatedString {
        for (sp in text.spans) {
          val spanColor = when (sp.tone) {
            DengUiTone.Secondary -> mutedColor
            DengUiTone.Accent -> primaryColor
            DengUiTone.Destructive -> errorColor
            DengUiTone.Positive -> Color(0xFF1F7A4D)
            DengUiTone.Warning -> Color(0xFFB45309)
            DengUiTone.Default, null -> if (sp.link != null) primaryColor else Color.Unspecified
          }
          val dec = when {
            sp.strikethrough && (sp.underline || sp.link != null) ->
              TextDecoration.combine(listOf(TextDecoration.LineThrough, TextDecoration.Underline))
            sp.strikethrough -> TextDecoration.LineThrough
            sp.underline || sp.link != null -> TextDecoration.Underline
            else -> null
          }
          val start = length
          withStyle(
            SpanStyle(
              fontWeight = if (sp.bold) FontWeight.SemiBold else null,
              fontStyle = if (sp.italic) FontStyle.Italic else null,
              fontFamily = if (sp.code) FontFamily.Monospace else null,
              textDecoration = dec,
              color = spanColor,
            )
          ) {
            append(sp.text)
          }
          val url = sp.link
          if (url != null && (url.startsWith("https://") || url.startsWith("http://") || url.startsWith("mailto:"))) {
            addStringAnnotation(tag = "URL", annotation = url, start = start, end = length)
          }
        }
      }
      val maxLines = text.lineLimit ?: Int.MAX_VALUE
      val overflow = if (text.lineLimit != null) TextOverflow.Ellipsis else TextOverflow.Clip
      if (text.selectable) {
        SelectionContainer {
          Text(text = annotated, style = style, color = color, maxLines = maxLines, overflow = overflow)
        }
      } else {
        Text(text = annotated, style = style, color = color, maxLines = maxLines, overflow = overflow)
      }
    }
    else -> {
      Text(text = text.resolve(resolveText), style = style, color = color)
    }
  }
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
  val activeSub = if (cell?.hasSubtitle == true) cell.subtitle else fallbackSubtitle
  DengRichText(
    text = activeTitle,
    style = MaterialTheme.typography.bodyLarge,
    color = titleColor,
    resolveText = resolveText,
  )
  activeSub?.let { sub ->
    DengRichText(
      text = sub,
      style = MaterialTheme.typography.bodySmall,
      color = MaterialTheme.colorScheme.onSurfaceVariant,
      resolveText = resolveText,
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
  val activeValue = if (cell?.hasValueText == true) cell.valueText else fallbackValue
  activeValue?.let { valText ->
    DengRichText(
      text = valText,
      style = MaterialTheme.typography.bodyMedium,
      color = MaterialTheme.colorScheme.onSurfaceVariant,
      resolveText = resolveText,
    )
  }
}

@Composable
private fun DengProgress(item: DengUiItem.Progress, resolveText: (String, Map<String, String>) -> String) {
  val slots = LocalDengSlots.current
  val cell = remember(slots, item.id) { slots?.cell(item.id) }
  val activeCompleted = if (cell?.hasProgressCompleted == true) cell.progressCompleted else item.completed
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
      val menuSlot = item.content
      var expanded by remember(item.id) { mutableStateOf(false) }
      Box(modifier = Modifier.fillMaxWidth()) {
        if (menuSlot != null) {
          Box(
            modifier = Modifier
              .testTag(item.id)
              .clickable(enabled = !item.disabled, role = Role.Button) { expanded = true },
          ) {
            DengComposition(menuSlot, emptyList(), resolveText, onTrigger) {}
          }
        } else {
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
internal fun DengSearchBar(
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
  val activeLabel = if (cell?.hasLabelText == true) cell.labelText else item.label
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
