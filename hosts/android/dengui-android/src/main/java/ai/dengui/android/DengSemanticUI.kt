package ai.dengui.android

import androidx.activity.compose.BackHandler
import androidx.activity.compose.PredictiveBackHandler
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.ExperimentalSharedTransitionApi
import androidx.compose.animation.SharedTransitionLayout
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInHorizontally
import androidx.compose.animation.slideOutHorizontally
import androidx.compose.animation.togetherWith
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.snapshotFlow
import kotlinx.coroutines.CancellationException
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.items
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.graphics.compositeOver
import androidx.compose.ui.unit.sp
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.ui.input.key.KeyEventType
import androidx.compose.ui.input.key.isAltPressed
import androidx.compose.ui.input.key.isCtrlPressed
import androidx.compose.ui.input.key.isMetaPressed
import androidx.compose.ui.input.key.isShiftPressed
import androidx.compose.ui.input.key.key
import androidx.compose.ui.input.key.onPreviewKeyEvent
import androidx.compose.ui.input.key.type
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListScope
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.ArrowBack
import androidx.compose.material.icons.rounded.CheckCircle
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.layout.boundsInWindow
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntRect
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.roundToIntRect
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import androidx.compose.ui.window.Popup
import androidx.compose.ui.window.PopupPositionProvider
import androidx.compose.ui.window.PopupProperties
import androidx.compose.material.icons.rounded.Info
import androidx.compose.material.icons.rounded.WarningAmber
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.CenterAlignedTopAppBar
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.material3.pulltorefresh.PullToRefreshBox
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.collectAsState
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
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.unit.Dp
import kotlinx.coroutines.delay
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.testTagsAsResourceId
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import org.json.JSONObject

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
    val slots = LocalDengSlots.current
    val activeSelectedRow = if (slots?.hasTransient == true) slots.selectedRow else selectedRow
    DengPagedRow(label, activeSelectedRow != null && activeSelectedRow == label?.id,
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
      else CompositionLocalProvider(LocalDengSlots provides null) {
        DengRowContent(row, current, resolveText, emptyList(), null, onClick)
      }
      if (divider) HorizontalDivider(Modifier.padding(horizontal = 16.dp))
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
    val contentWidthDp = (minOf(maxWidth.value, style.maxWidth.toFloat()) - 2f * style.inset).coerceAtLeast(160f)
    if (onDismiss == null) {
      DengScrollEffect(screen.scrollTo, listState) { targetId ->
        var idx = 1 // title header
        if (screen.search != null) idx += 1
        for (group in groups) {
          if (group.columns == 1 && group.sections.any { (it.stickyHeader && it.header != null) || (it.grid != null && it.composition == null) }) {
            for (section in group.sections) {
              val grid = if (section.composition == null) section.grid else null
              if (grid != null) {
                if (section.header != null) {
                  if (section.id == targetId) return@DengScrollEffect idx
                  idx += 1
                }
                val cols = grid.resolvedColumns(contentWidthDp)
                val chunks = section.items.chunked(cols)
                for (rowItems in chunks) {
                  if (section.id == targetId || rowItems.any { it.itemKey == targetId }) return@DengScrollEffect idx
                  idx += 1
                }
                if (section.footer != null) idx += 1
              } else {
                val hasSticky = section.stickyHeader && section.header != null
                if (hasSticky) idx += 1
                if (section.id == targetId || section.items.any { it.itemKey == targetId }) return@DengScrollEffect idx
                idx += 1
              }
            }
          } else {
            for (line in group.sections.chunked(group.columns)) {
              if (line.any { sec -> sec.id == targetId || sec.items.any { it.itemKey == targetId } }) return@DengScrollEffect idx
              idx += 1
            }
          }
        }
        null
      }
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
        if (group.columns == 1 && group.sections.any { (it.stickyHeader && it.header != null) || (it.grid != null && it.composition == null) }) {
          group.sections.forEach { section ->
            val grid = if (section.composition == null) section.grid else null
            if (grid != null) {
              if (section.stickyHeader && section.header != null) {
                stickyHeader(key = "${section.id}.\$header") { index ->
                  DengStickySectionHeader(section.header, resolveText, listState, index)
                }
              } else if (section.header != null) {
                item(key = "${section.id}.\$header") {
                  Text(
                    text = section.header.resolve(resolveText),
                    style = MaterialTheme.typography.labelLarge,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    modifier = Modifier.padding(horizontal = 4.dp),
                  )
                }
              }
              val cols = grid.resolvedColumns(contentWidthDp)
              val chunks = section.items.chunked(cols)
              items(chunks.size, key = { rIdx -> "${section.id}.\$grid.${chunks[rIdx].first().itemKey ?: rIdx}" }) { rIdx ->
                val rowItems = chunks[rIdx]
                CompositionLocalProvider(LocalMotion provides group.motion, LocalDurationScale provides durationScale) {
                  Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.spacedBy(grid.spacing.dp),
                  ) {
                    rowItems.forEachIndexed { cIdx, item ->
                      Surface(
                        shape = RoundedCornerShape((LocalStyle.current?.radius ?: 18).dp),
                        color = MaterialTheme.colorScheme.surfaceContainerLow,
                        modifier = Modifier.weight(1f),
                      ) {
                        item.WithItemKey(rIdx * cols + cIdx) {
                          DengSemanticItemView(item, resolveText, avatarContent, onTrigger = executeOrConfirm)
                        }
                      }
                    }
                    repeat(cols - rowItems.size) { Spacer(Modifier.weight(1f)) }
                  }
                }
              }
              section.footer?.let { ftr ->
                item(key = "${section.id}.\$footer") {
                  Text(
                    text = ftr.resolve(resolveText),
                    style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    modifier = Modifier.padding(horizontal = 4.dp),
                  )
                }
              }
            } else if (section.stickyHeader && section.header != null) {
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

@OptIn(ExperimentalMaterial3Api::class, ExperimentalFoundationApi::class, ExperimentalSharedTransitionApi::class)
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

  val style = screen.style
  val detail = if (sheet != null && style != null) remember(sheet, style) {
    DengUiScreen(sheet.id, sheet.title, DengUiTitleMode.Inline, sheet.sections, emptyList(), style)
  } else null
  val focusRegistry = remember(screen.id) { DengFocusRegistry() }
  DengFocusEffect(screen.focus, focusRegistry)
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
  val anchorBounds = remember { mutableMapOf<String, IntRect>() }
  val hostVars = remember { mutableStateMapOf<String, Double>() }
  SharedTransitionLayout(modifier = Modifier.fillMaxSize()) {
  CompositionLocalProvider(
    LocalDengAnchorBounds provides anchorBounds,
    LocalDengHostVars provides hostVars,
    LocalDengSharedTransitionScope provides this,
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
    DengScrollEffect(screen.scrollTo, listState) { targetId ->
      var idx = if (screen.search != null) 1 else 0
      for (section in screen.sections) {
        if (section.stickyHeader && section.header != null) idx += 1
        if (section.id == targetId || section.items.any { it.itemKey == targetId }) return@DengScrollEffect idx
        idx += 1
      }
      null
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
  val navStack = screen.navStack
  val navDepth = navStack?.entries?.size ?: 0
  val topNavEntry = navStack?.entries?.lastOrNull()
  var prevNavDepth by remember { mutableIntStateOf(navDepth) }
  var backProgress by remember { mutableFloatStateOf(0f) }
  SideEffect { prevNavDepth = navDepth }
  if (navStack != null && topNavEntry != null) {
    PredictiveBackHandler(enabled = pending == null && (sheet == null || split)) { progress ->
      try {
        progress.collect { backEvent ->
          backProgress = backEvent.progress.coerceIn(0f, 1f)
        }
        backProgress = 0f
        executeOrConfirm(navStack.onPop)
      } catch (_: CancellationException) {
        backProgress = 0f
      }
    }
  }
  AnimatedContent(
    targetState = topNavEntry,
    transitionSpec = {
      val pushing = navDepth >= prevNavDepth
      if (pushing) {
        (slideInHorizontally { it } + fadeIn()) togetherWith (slideOutHorizontally { -it / 3 } + fadeOut())
      } else {
        (slideInHorizontally { -it / 3 } + fadeIn()) togetherWith (slideOutHorizontally { it } + fadeOut())
      }
    },
    label = "deng_nav_stack",
  ) { entry ->
    if (entry != null && navStack != null) {
      CompositionLocalProvider(LocalDengAnimatedVisibilityScope provides this) {
        Surface(
          color = MaterialTheme.colorScheme.background,
          modifier = Modifier
            .fillMaxSize()
            .graphicsLayer {
              if (backProgress > 0f) {
                translationX = size.width * backProgress * 0.35f
                val s = 1f - backProgress * 0.04f
                scaleX = s
                scaleY = s
              }
            },
        ) {
          Column(Modifier.fillMaxSize()) {
            TopAppBar(
              title = { Text(entry.title.resolve(resolveText)) },
              navigationIcon = {
                IconButton(onClick = { executeOrConfirm(navStack.onPop) }) {
                  Icon(
                    Icons.AutoMirrored.Rounded.ArrowBack,
                    contentDescription = LocalLabels.current?.cancel ?: resolveText("app.back", emptyMap()),
                  )
                }
              },
              colors = TopAppBarDefaults.topAppBarColors(
                containerColor = MaterialTheme.colorScheme.background,
                titleContentColor = MaterialTheme.colorScheme.onBackground,
              ),
            )
            val navListState = rememberLazyListState()
            LaunchedEffect(navListState) {
              snapshotFlow {
                val offset = navListState.firstVisibleItemScrollOffset.toDouble() + navListState.firstVisibleItemIndex * 80.0
                val total = (navListState.layoutInfo.totalItemsCount.coerceAtLeast(1) * 80.0)
                offset to (offset / total).coerceIn(0.0, 1.0)
              }.collect { (offset, prog) ->
                hostVars["scroll:main:offset_y"] = offset
                hostVars["scroll:main:progress"] = prog
              }
            }
            LazyColumn(
              state = navListState,
              contentPadding = PaddingValues(start = 16.dp, end = 16.dp, top = 8.dp, bottom = bottomContentPadding),
              verticalArrangement = Arrangement.spacedBy(12.dp),
              modifier = Modifier.fillMaxSize(),
            ) {
              items(entry.sections, key = { it.id }) { sec ->
                DengSemanticSectionView(
                  section = sec,
                  resolveText = resolveText,
                  avatarContent = avatarContent,
                  onTrigger = executeOrConfirm,
                )
              }
            }
          }
        }
      }
    }
  }
  val popover = screen.popover
  if (popover != null) {
    val density = LocalDensity.current
    val gapPx = with(density) { 8.dp.roundToPx() }
    val padPx = with(density) { 12.dp.roundToPx() }
    val registeredAnchors = anchorBounds
    val positionProvider = remember(popover.anchorId, popover.edge, gapPx, padPx) {
      object : PopupPositionProvider {
        override fun calculatePosition(
          anchorBounds: IntRect,
          windowSize: IntSize,
          layoutDirection: LayoutDirection,
          popupContentSize: IntSize,
        ): IntOffset {
          val recorded = registeredAnchors[popover.anchorId]
          val resolvedAnchor = if (recorded != null && (recorded.width > 0 || recorded.height > 0)) recorded else anchorBounds
          val placed = DengPopoverLayout.resolve(
            preferredEdge = popover.edge,
            anchor = resolvedAnchor,
            windowSize = windowSize,
            popupSize = popupContentSize,
            gap = gapPx,
            pad = padPx,
          )
          return IntOffset(placed.x, placed.y)
        }
      }
    }
    Popup(
      popupPositionProvider = positionProvider,
      onDismissRequest = { executeOrConfirm(popover.onDismiss) },
      properties = PopupProperties(focusable = true),
    ) {
      Surface(
        shape = RoundedCornerShape((style?.radius ?: 16).dp),
        shadowElevation = 8.dp,
        color = MaterialTheme.colorScheme.surfaceContainerLow,
        border = BorderStroke(1.dp, MaterialTheme.colorScheme.outlineVariant),
        modifier = Modifier
          .widthIn(min = 240.dp, max = 380.dp)
          .heightIn(max = 420.dp),
      ) {
        Column(
          verticalArrangement = Arrangement.spacedBy(8.dp),
          modifier = Modifier
            .verticalScroll(rememberScrollState())
            .padding(12.dp),
        ) {
          popover.sections.forEach { sec ->
            DengSemanticSectionView(
              section = sec,
              resolveText = resolveText,
              avatarContent = avatarContent,
              onTrigger = executeOrConfirm,
            )
          }
        }
      }
    }
  }
  DengToastHost(
    fallback = screen.toast,
    bottomContentPadding = bottomContentPadding,
    resolveText = resolveText,
    executeOrConfirm = executeOrConfirm,
    modifier = Modifier.align(Alignment.BottomCenter),
  )
  }
  }
  }
  }

  if (sheet != null && !split) {
    if (screen.presentation?.placement == "fullscreen") {
      Dialog(
        onDismissRequest = { dismiss(sheet.id) },
        properties = DialogProperties(usePlatformDefaultWidth = false),
      ) {
        Surface(
          color = MaterialTheme.colorScheme.background,
          modifier = controlIDs.fillMaxSize(),
        ) {
          if (detail != null && style != null) key(sheet.id) {
            DengStyledPane(detail, style, Modifier.fillMaxSize(), 28.dp, resolveText,
              avatarContent, executeOrConfirm, sheetRows, onDismiss = { dismiss(sheet.id) }) { action, cache, index ->
              if (activeSheetId == sheet.id) request(action, cache, index)
            }
          } else Column(Modifier.fillMaxSize()) {
            TopAppBar(
              title = { Text(sheet.title.resolve(resolveText)) },
              actions = {
                TextButton(onClick = { dismiss(sheet.id) }) {
                  Text(LocalLabels.current?.done ?: resolveText("app.done", emptyMap()))
                }
              },
              colors = TopAppBarDefaults.topAppBarColors(
                containerColor = MaterialTheme.colorScheme.background,
                titleContentColor = MaterialTheme.colorScheme.onBackground,
              ),
            )
            LazyColumn(
              modifier = Modifier.fillMaxSize(),
              contentPadding = PaddingValues(start = 16.dp, end = 16.dp, bottom = 28.dp),
            ) {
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
      }
    } else {
      val sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = screen.presentation?.placement != "bottom")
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
      onRefresh = { if (!refresh.refreshing) onTrigger(refresh.action) },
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
    } else if (section.grid != null) {
      val grid = section.grid
      BoxWithConstraints(modifier = Modifier.fillMaxWidth()) {
        val cols = grid.resolvedColumns(maxWidth.value.coerceAtLeast(160f))
        val chunks = section.items.chunked(cols)
        Column(
          verticalArrangement = Arrangement.spacedBy(grid.spacing.dp),
          modifier = Modifier.fillMaxWidth(),
        ) {
          chunks.forEachIndexed { rIdx, rowItems ->
            Row(
              modifier = Modifier.fillMaxWidth(),
              horizontalArrangement = Arrangement.spacedBy(grid.spacing.dp),
            ) {
              rowItems.forEachIndexed { cIdx, item ->
                Surface(
                  shape = RoundedCornerShape((LocalStyle.current?.radius ?: 18).dp),
                  color = MaterialTheme.colorScheme.surfaceContainerLow,
                  modifier = Modifier.weight(1f),
                ) {
                  item.WithItemKey(rIdx * cols + cIdx) {
                    DengSemanticItemView(item, resolveText, avatarContent, onTrigger = onTrigger)
                  }
                }
              }
              repeat(cols - rowItems.size) { Spacer(Modifier.weight(1f)) }
            }
          }
        }
      }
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
private fun DengFocusEffect(
  fallback: DengUiFocus?,
  focusRegistry: DengFocusRegistry,
) {
  val slots = LocalDengSlots.current
  val activeFocus = if (slots?.hasTransient == true) slots.focus else fallback
  LaunchedEffect(activeFocus) {
    focusRegistry.dispatch(activeFocus)
  }
}

@Composable
private fun DengScrollEffect(
  fallback: DengUiScrollTarget?,
  listState: LazyListState,
  findIndex: (String) -> Int?,
) {
  val slots = LocalDengSlots.current
  val activeScroll = if (slots?.hasTransient == true) slots.scrollTo else fallback
  var lastConsumed by remember { mutableStateOf<DengUiScrollTarget?>(null) }
  LaunchedEffect(activeScroll) {
    val target = activeScroll ?: return@LaunchedEffect
    if (target == lastConsumed) return@LaunchedEffect
    val index = findIndex(target.id) ?: return@LaunchedEffect
    lastConsumed = target
    val viewport = listState.layoutInfo.viewportSize.height
    val offset = when (target.anchor) {
      DengUiScrollAnchor.Start -> 0
      DengUiScrollAnchor.Center -> -(viewport / 3)
      DengUiScrollAnchor.End -> -(viewport * 2 / 3)
    }
    if (target.animated) {
      listState.animateScrollToItem(index, offset)
    } else {
      listState.scrollToItem(index, offset)
    }
  }
}

@Composable
private fun DengToastHost(
  fallback: DengUiToast?,
  bottomContentPadding: Dp,
  resolveText: (String, Map<String, String>) -> String,
  executeOrConfirm: (DengUiAction) -> Unit,
  modifier: Modifier = Modifier,
) {
  val slots = LocalDengSlots.current
  val activeToast = if (slots?.hasTransient == true) slots.toast else fallback
  var dismissedToastId by remember { mutableStateOf<String?>(null) }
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
  if (activeToast != null && dismissedToastId != activeToast.id) {
    Surface(
      shape = RoundedCornerShape(14.dp),
      shadowElevation = 6.dp,
      color = MaterialTheme.colorScheme.surfaceContainerLow,
      border = BorderStroke(1.dp, MaterialTheme.colorScheme.outlineVariant),
      modifier = modifier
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

internal val LocalDengAnchorBounds = staticCompositionLocalOf<MutableMap<String, IntRect>?> { null }

@Composable
internal fun Modifier.dengAnchor(id: String): Modifier {
  val registry = LocalDengAnchorBounds.current ?: return this
  return this.onGloballyPositioned { coords ->
    registry[id] = coords.boundsInWindow().roundToIntRect()
  }
}

internal data class ResolvedPopoverPosition(val edge: String, val x: Int, val y: Int)

internal object DengPopoverLayout {
  fun resolve(
    preferredEdge: String,
    anchor: IntRect,
    windowSize: IntSize,
    popupSize: IntSize,
    gap: Int = 8,
    pad: Int = 12,
  ): ResolvedPopoverPosition {
    val spaceAbove = anchor.top - gap - pad
    val spaceBelow = windowSize.height - anchor.bottom - gap - pad
    val spaceLeft = anchor.left - gap - pad
    val spaceRight = windowSize.width - anchor.right - gap - pad
    var resolved = preferredEdge
    if (preferredEdge == "bottom" && spaceBelow < popupSize.height && spaceAbove > spaceBelow) {
      resolved = "top"
    } else if (preferredEdge == "top" && spaceAbove < popupSize.height && spaceBelow > spaceAbove) {
      resolved = "bottom"
    } else if (preferredEdge == "trailing" && spaceRight < popupSize.width && spaceLeft > spaceRight) {
      resolved = "leading"
    } else if (preferredEdge == "leading" && spaceLeft < popupSize.width && spaceRight > spaceLeft) {
      resolved = "trailing"
    }
    var x = anchor.left
    var y = anchor.bottom + gap
    when (resolved) {
      "top" -> y = anchor.top - popupSize.height - gap
      "trailing" -> {
        x = anchor.right + gap
        y = anchor.top
      }
      "leading" -> {
        x = anchor.left - popupSize.width - gap
        y = anchor.top
      }
    }
    val maxX = maxOf(pad, windowSize.width - popupSize.width - pad)
    val maxY = maxOf(pad, windowSize.height - popupSize.height - pad)
    return ResolvedPopoverPosition(
      edge = resolved,
      x = x.coerceIn(pad, maxX),
      y = y.coerceIn(pad, maxY),
    )
  }
}
