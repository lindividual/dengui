package ai.dengui.compose

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.layout.boundsInRoot
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.drawscope.clipRect
import androidx.compose.ui.graphics.drawscope.scale
import androidx.compose.ui.graphics.drawscope.translate
import androidx.compose.ui.graphics.vector.PathParser
import androidx.compose.ui.input.pointer.PointerEventType
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.TextFieldValue
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.testTag
import androidx.compose.ui.semantics.testTagsAsResourceId
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import org.json.JSONObject

private fun prop(node: MirrorStore.MirrorNode, type: String): JSONObject? {
    val props = node.props ?: return null
    for (i in 0 until props.length()) {
        val item = props.optJSONObject(i) ?: continue
        if (item.optString("type") == type) return item
    }
    return null
}

private fun numberProp(node: MirrorStore.MirrorNode, type: String, fallback: Float = 0f): Float =
    prop(node, type)?.optDouble("value", fallback.toDouble())?.toFloat() ?: fallback

private fun shapeViewport(node: MirrorStore.MirrorNode): Pair<Float, Float> {
    val square = numberProp(node, "shape-viewport", 24f).coerceAtLeast(1f)
    val rect = prop(node, "shape-viewport-size") ?: return square to square
    val width = rect.optDouble("width", Double.NaN).toFloat()
    val height = rect.optDouble("height", Double.NaN).toFloat()
    return if (!width.isNaN() && !width.isInfinite() && width > 0f &&
        !height.isNaN() && !height.isInfinite() && height > 0f
    ) {
        width to height
    } else {
        square to square
    }
}

private fun boolProp(node: MirrorStore.MirrorNode, type: String): Boolean =
    prop(node, type)?.optBoolean("value", false) == true

private fun stringProp(node: MirrorStore.MirrorNode, type: String): String =
    prop(node, type)?.optString("value", "") ?: ""

private fun colorProp(node: MirrorStore.MirrorNode, type: String): Color? {
    val item = prop(node, type) ?: return null
    return Color(item.optLong("value", 0).toInt())
}

private data class EdgePadding(
    val top: Float,
    val leading: Float,
    val bottom: Float,
    val trailing: Float,
)

private fun edgePadding(node: MirrorStore.MirrorNode): EdgePadding? {
    val uniform = prop(node, "padding")?.optDouble("value", 0.0)?.toFloat() ?: 0f
    val hasAny = prop(node, "padding") != null || prop(node, "padding-top") != null ||
        prop(node, "padding-leading") != null || prop(node, "padding-bottom") != null ||
        prop(node, "padding-trailing") != null
    if (!hasAny) return null
    fun edge(type: String): Float = prop(node, type)?.optDouble("value", uniform.toDouble())?.toFloat() ?: uniform
    return EdgePadding(
        top = edge("padding-top"),
        leading = edge("padding-leading"),
        bottom = edge("padding-bottom"),
        trailing = edge("padding-trailing"),
    )
}

private fun optionalNumberProp(node: MirrorStore.MirrorNode, type: String): Float? =
    prop(node, type)?.optDouble("value")?.toFloat()

private fun effectiveMinimum(minimum: Float?, maximum: Float?): Float? {
    val minValue = minimum?.coerceAtLeast(0f) ?: return null
    val maxValue = maximum?.coerceAtLeast(0f)
    return if (maxValue != null && minValue > maxValue) maxValue else minValue
}

private fun clampedDimension(value: Float, minimum: Float?, maximum: Float?): Float {
    val positive = value.coerceAtLeast(0f)
    val lower = effectiveMinimum(minimum, maximum) ?: 0f
    val atLeast = maxOf(positive, lower)
    val upper = maximum?.coerceAtLeast(0f)
    return if (upper != null) minOf(atLeast, upper) else atLeast
}

private fun explicitLayoutWeight(node: MirrorStore.MirrorNode): Float? =
    prop(node, "layout-weight")?.optDouble("value")?.toFloat()

private fun sizeType(node: MirrorStore.MirrorNode, type: String): String? =
    prop(node, type)?.optJSONObject("size")?.optString("type")

private fun sizeValue(node: MirrorStore.MirrorNode, type: String): Float =
    prop(node, type)?.optJSONObject("size")?.optDouble("value", 0.0)?.toFloat() ?: 0f

private fun verticalAlignmentOf(node: MirrorStore.MirrorNode): Alignment.Vertical =
    when (stringProp(node, "hstack-alignment")) {
        "top" -> Alignment.Top
        "bottom" -> Alignment.Bottom
        else -> Alignment.CenterVertically
    }

private fun horizontalAlignmentOf(node: MirrorStore.MirrorNode): Alignment.Horizontal =
    when (stringProp(node, "vstack-alignment")) {
        "trailing" -> Alignment.End
        "center" -> Alignment.CenterHorizontally
        else -> Alignment.Start
    }

private fun boxAlignmentOf(node: MirrorStore.MirrorNode): Alignment =
    when (stringProp(node, "zstack-alignment")) {
        "topLeading" -> Alignment.TopStart
        "top" -> Alignment.TopCenter
        "topTrailing" -> Alignment.TopEnd
        "leading" -> Alignment.CenterStart
        "trailing" -> Alignment.CenterEnd
        "bottomLeading" -> Alignment.BottomStart
        "bottom" -> Alignment.BottomCenter
        "bottomTrailing" -> Alignment.BottomEnd
        // dengui's zstack default is center, matching SwiftUI's ZStack
        else -> Alignment.Center
    }

private fun layoutModifier(
    node: MirrorStore.MirrorNode,
    base: Modifier,
    inScroll: Boolean,
    clickHandler: Int?,
    store: MirrorStore,
    suppressWidthFill: Boolean = false,
    suppressHeightFill: Boolean = false,
): Modifier {
    var modifier = base
    // Compose modifier order is outer-to-inner, so offset must be first to
    // translate the complete styled node without changing its footprint.
    prop(node, "offset")?.let { offset ->
        val x = offset.optDouble("x", 0.0).toFloat()
        val y = offset.optDouble("y", 0.0).toFloat()
        if (x != 0f || y != 0f) modifier = modifier.offset(x = x.dp, y = y.dp)
    }
    node.on["hover"]?.let { handler ->
        modifier = modifier.pointerInput(handler) {
            awaitPointerEventScope {
                while (true) {
                    when (awaitPointerEvent().type) {
                        PointerEventType.Enter -> store.postUiEvent(handler, "true")
                        PointerEventType.Exit -> store.postUiEvent(handler, "false")
                        else -> Unit
                    }
                }
            }
        }
    }
    clickHandler?.let { handler ->
        modifier = modifier.clickable { store.postUiEvent(handler, "") }
    }
    val minWidth = effectiveMinimum(optionalNumberProp(node, "min-width"), optionalNumberProp(node, "max-width"))
    val maxWidth = optionalNumberProp(node, "max-width")?.coerceAtLeast(0f)
    val minHeight = effectiveMinimum(optionalNumberProp(node, "min-height"), optionalNumberProp(node, "max-height"))
    val maxHeight = optionalNumberProp(node, "max-height")?.coerceAtLeast(0f)
    // widthIn/heightIn sit outside the size modifiers: Fill then fills the
    // clamped constraint rather than infinity, while Px is clamped below too.
    if (minWidth != null || maxWidth != null) {
        modifier = modifier.widthIn(
            min = minWidth?.dp ?: Dp.Unspecified,
            max = maxWidth?.dp ?: Dp.Unspecified,
        )
    }
    if (minHeight != null || maxHeight != null) {
        modifier = modifier.heightIn(
            min = minHeight?.dp ?: Dp.Unspecified,
            max = maxHeight?.dp ?: Dp.Unspecified,
        )
    }
    when (sizeType(node, "width")) {
        "fill" -> if (!suppressWidthFill) modifier = modifier.fillMaxWidth()
        "fraction" -> modifier = modifier.fillMaxWidth(sizeValue(node, "width").coerceIn(0f, 1f))
        "px" -> modifier = modifier.width(
            clampedDimension(
                sizeValue(node, "width"),
                optionalNumberProp(node, "min-width"),
                optionalNumberProp(node, "max-width"),
            ).dp,
        )
    }
    when (sizeType(node, "height")) {
        "fill" -> if (!inScroll && !suppressHeightFill) modifier = modifier.fillMaxHeight()
        "fraction" -> modifier = modifier.fillMaxHeight(sizeValue(node, "height").coerceIn(0f, 1f))
        "px" -> modifier = modifier.height(
            clampedDimension(
                sizeValue(node, "height"),
                optionalNumberProp(node, "min-height"),
                optionalNumberProp(node, "max-height"),
            ).dp,
        )
    }
    val testId = stringProp(node, "test-id")
    if (testId.isNotEmpty()) {
        modifier = modifier.onGloballyPositioned { coords ->
            val bounds = coords.boundsInRoot()
            store.reportFrame(testId, bounds.left, bounds.top, bounds.width, bounds.height, store.revision)
        }
    }
    val label = stringProp(node, "accessibility-label")
    val hint = stringProp(node, "accessibility-hint")
    if (testId.isNotEmpty() || label.isNotEmpty() || hint.isNotEmpty()) {
        modifier = modifier.semantics {
            if (testId.isNotEmpty()) testTag = testId
            val description = listOf(label, hint).filter { it.isNotEmpty() }.joinToString(", ")
            if (description.isNotEmpty()) contentDescription = description
        }
    }
    val background = colorProp(node, "background")
    if (background != null) {
        modifier = modifier.background(background, androidx.compose.foundation.shape.RoundedCornerShape(numberProp(node, "corner-radius").dp))
    }
    // padding sits inside the background, mirroring the SwiftUI mirror's
    // .padding().background() chain — reversed here because in Compose the
    // earlier modifier is the outer one.
    edgePadding(node)?.let { padding ->
        modifier = modifier.padding(
            start = padding.leading.dp,
            top = padding.top.dp,
            end = padding.trailing.dp,
            bottom = padding.bottom.dp,
        )
    }
    return modifier
}

@Composable
fun SemanticRoot(store: MirrorStore) {
    val revision = store.revision
    Box(Modifier.fillMaxSize().semantics { testTagsAsResourceId = true }) {
        store.childrenOf(0).forEach { node ->
            key(node.id) {
                RenderNode(store, node, Modifier, inScroll = false)
            }
        }
    }
}

@Composable
private fun RenderNode(
    store: MirrorStore,
    node: MirrorStore.MirrorNode,
    modifier: Modifier,
    inScroll: Boolean,
    suppressWidthFill: Boolean = false,
    suppressHeightFill: Boolean = false,
) {
    val revision = store.revision
    val clickHandler = node.on["click"]
    val base = layoutModifier(
        node,
        modifier,
        inScroll,
        clickHandler,
        store,
        suppressWidthFill = suppressWidthFill,
        suppressHeightFill = suppressHeightFill,
    )
    when (node.kind) {
        "column" -> {
            Column(
                modifier = base,
                verticalArrangement = Arrangement.spacedBy(numberProp(node, "gap").dp),
                horizontalAlignment = horizontalAlignmentOf(node),
            ) {
                ColumnChildren(store, node.id, inScroll)
            }
        }
        "row" -> {
            Row(
                modifier = base,
                horizontalArrangement = Arrangement.spacedBy(numberProp(node, "gap").dp),
                verticalAlignment = verticalAlignmentOf(node),
            ) {
                RowChildren(store, node.id, inScroll)
            }
        }
        "overlay" -> {
            Box(base, contentAlignment = boxAlignmentOf(node)) {
                SimpleChildren(store, node.id, inScroll)
            }
        }
        "scroll" -> {
            val scroll = rememberScrollState()
            val horizontal = stringProp(node, "scroll-axis") == "horizontal"
            val anchor = boolProp(node, "anchor-bottom") && !horizontal
            val previousMaxValue = remember { mutableStateOf(0) }
            LaunchedEffect(anchor, scroll.maxValue) {
                if (scroll.maxValue != previousMaxValue.value) {
                    val wasAtBottom = scroll.value >= previousMaxValue.value
                    if (anchor && wasAtBottom) scroll.scrollTo(scroll.maxValue)
                    previousMaxValue.value = scroll.maxValue
                }
            }
            node.on["scroll"]?.let { handler ->
                val density = LocalDensity.current
                LaunchedEffect(handler, density.density) {
                    snapshotFlow { scroll.value }.collect { value ->
                        store.postUiEvent(handler, (value / density.density).toString())
                    }
                }
            }
            // The viewport fact is the visible box height on every scroll
            // axis. ScrollState.viewportSize is main-axis extent (width for
            // horizontalScroll), so it is not used here.
            val viewportHeightPx = remember { mutableIntStateOf(0) }
            val viewportHandler = node.on["viewport"]
            viewportHandler?.let { handler ->
                val density = LocalDensity.current
                LaunchedEffect(handler, density.density) {
                    snapshotFlow { viewportHeightPx.intValue }.collect { value ->
                        if (value > 0) store.postUiEvent(handler, (value / density.density).toString())
                    }
                }
            }
            val measured = if (viewportHandler != null) {
                base.onSizeChanged { viewportHeightPx.intValue = it.height }
            } else {
                base
            }
            if (horizontal) {
                Row(
                    modifier = measured.horizontalScroll(scroll),
                    horizontalArrangement = Arrangement.spacedBy(numberProp(node, "gap").dp),
                    verticalAlignment = verticalAlignmentOf(node),
                ) {
                    SimpleChildren(store, node.id, inScroll = true)
                }
            } else {
                Column(
                    modifier = measured.verticalScroll(scroll),
                    verticalArrangement = Arrangement.spacedBy(numberProp(node, "gap").dp),
                    horizontalAlignment = horizontalAlignmentOf(node),
                ) {
                    SimpleChildren(store, node.id, inScroll = true)
                }
            }
        }
        "text" -> SemanticText(node, base)
        "button" -> SemanticButton(store, node, base)
        "text-input" -> SemanticInput(store, node, base)
        "shape" -> {
            // Vector shape: SVG path data authored in a square or rectangular
            // viewport, uniformly aspect-fit into the node's box. PathParser is
            // the same SVG `d` format the framework emits, so icons render
            // identically to every other host.
            val (viewportWidth, viewportHeight) = shapeViewport(node)
            val fill = colorProp(node, "color") ?: Color.Black
            val pathData = node.text
            val vectorPath = remember(pathData) {
                runCatching { PathParser().parsePathString(pathData).toPath() }.getOrNull()
            }
            if (vectorPath != null) {
                Canvas(base) {
                    val factor = minOf(size.width / viewportWidth, size.height / viewportHeight)
                    val width = viewportWidth * factor
                    val height = viewportHeight * factor
                    translate(
                        left = (size.width - width) / 2f,
                        top = (size.height - height) / 2f,
                    ) {
                        scale(factor, factor, pivot = Offset.Zero) {
                            drawPath(vectorPath, color = fill)
                        }
                    }
                }
            } else {
                Box(base)
            }
        }
        "raster" -> {
            val spec = node.raster
            if (spec == null) {
                Box(base)
            } else {
                Canvas(base) {
                    val viewportW = spec.optDouble("viewport_width", 0.0).toFloat()
                    val viewportH = spec.optDouble("viewport_height", 0.0).toFloat()
                    if (viewportW <= 0f || viewportH <= 0f) return@Canvas
                    val factor = minOf(size.width / viewportW, size.height / viewportH)
                    val paintedW = viewportW * factor
                    val paintedH = viewportH * factor
                    val originX = (size.width - paintedW) / 2f
                    val originY = (size.height - paintedH) / 2f
                    clipRect(0f, 0f, size.width, size.height) {
                        translate(originX, originY) {
                            scale(factor, factor, pivot = Offset.Zero) {
                                val commands = spec.optJSONArray("commands")
                                if (commands != null) {
                                    for (i in 0 until commands.length()) {
                                        val command = commands.optJSONObject(i) ?: continue
                                        when (command.optString("cmd")) {
                                            "rect" -> {
                                                val radius = command.optDouble("radius", 0.0).toFloat()
                                                    .coerceAtLeast(0f)
                                                drawRoundRect(
                                                    color = Color(command.optLong("color", 0).toInt()),
                                                    topLeft = Offset(
                                                        command.optDouble("x", 0.0).toFloat(),
                                                        command.optDouble("y", 0.0).toFloat(),
                                                    ),
                                                    size = Size(
                                                        command.optDouble("w", 0.0).toFloat(),
                                                        command.optDouble("h", 0.0).toFloat(),
                                                    ),
                                                    cornerRadius = CornerRadius(radius, radius),
                                                )
                                            }
                                            "shape" -> {
                                                val pathData = command.optString("path", "")
                                                val vectorPath = runCatching {
                                                    PathParser().parsePathString(pathData).toPath()
                                                }.getOrNull()
                                                if (vectorPath != null) {
                                                    val legacyViewport = command.optDouble("viewport", 24.0).toFloat().coerceAtLeast(1f)
                                                    val rawViewportW = command.optDouble("viewport_width", Double.NaN).toFloat()
                                                    val rawViewportH = command.optDouble("viewport_height", Double.NaN).toFloat()
                                                    val viewportW = if (!rawViewportW.isNaN() && rawViewportW > 0f) rawViewportW else legacyViewport
                                                    val viewportH = if (!rawViewportH.isNaN() && rawViewportH > 0f) rawViewportH else legacyViewport
                                                    val targetW = command.optDouble("w", 0.0).toFloat()
                                                    val targetH = command.optDouble("h", 0.0).toFloat()
                                                    val shapeFactor = minOf(targetW / viewportW, targetH / viewportH)
                                                    val shapeW = viewportW * shapeFactor
                                                    val shapeH = viewportH * shapeFactor
                                                    translate(
                                                        left = command.optDouble("x", 0.0).toFloat() + (targetW - shapeW) / 2f,
                                                        top = command.optDouble("y", 0.0).toFloat() + (targetH - shapeH) / 2f,
                                                    ) {
                                                        scale(shapeFactor, shapeFactor, pivot = Offset.Zero) {
                                                            drawPath(
                                                                vectorPath,
                                                                color = Color(command.optLong("color", 0).toInt()),
                                                            )
                                                        }
                                                    }
                                                }
                                            }
                                            // v0 Compose raster supports vector/pixel primitives.
                                            // Text and nested clip commands intentionally fall back to absent.
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
        "spacer" -> Spacer(base)
        "image" -> Box(base)
        else -> Text(node.text.ifEmpty { node.kind }, modifier = base, color = Color.Gray)
    }
}

@Composable
private fun ColumnScope.ColumnChildren(store: MirrorStore, parentId: Int, inScroll: Boolean) {
    store.childrenOf(parentId).forEach { child ->
        key(child.id) {
            val implicit = child.kind == "spacer" || sizeType(child, "height") == "fill"
            val explicitWeight = explicitLayoutWeight(child)
            val weight = (explicitWeight ?: if (implicit) 1f else 0f).coerceAtLeast(0f)
            val weighted = !inScroll && weight > 0f
            val suppressHeightFill = explicitWeight != null && weight == 0f
            RenderNode(
                store,
                child,
                if (weighted) Modifier.weight(weight) else Modifier,
                inScroll,
                suppressHeightFill = suppressHeightFill,
            )
        }
    }
}

@Composable
private fun RowScope.RowChildren(store: MirrorStore, parentId: Int, inScroll: Boolean) {
    store.childrenOf(parentId).forEach { child ->
        key(child.id) {
            val implicit = child.kind == "spacer" || sizeType(child, "width") == "fill"
            val explicitWeight = explicitLayoutWeight(child)
            val weight = (explicitWeight ?: if (implicit) 1f else 0f).coerceAtLeast(0f)
            val suppressWidthFill = explicitWeight != null && weight == 0f
            RenderNode(
                store,
                child,
                if (weight > 0f) Modifier.weight(weight) else Modifier,
                inScroll,
                suppressWidthFill = suppressWidthFill,
            )
        }
    }
}

@Composable
private fun SimpleChildren(store: MirrorStore, parentId: Int, inScroll: Boolean) {
    store.childrenOf(parentId).forEach { child ->
        key(child.id) {
            RenderNode(store, child, Modifier, inScroll)
        }
    }
}

@Composable
private fun SemanticText(node: MirrorStore.MirrorNode, modifier: Modifier) {
    Text(
        text = node.text,
        modifier = modifier,
        color = colorProp(node, "color") ?: Color.Unspecified,
        fontSize = numberProp(node, "font-size", 14f).sp,
        fontWeight = if (boolProp(node, "bold")) FontWeight.Bold else FontWeight.Normal,
        textDecoration = if (boolProp(node, "strikethrough")) androidx.compose.ui.text.style.TextDecoration.LineThrough else null,
    )
}

private fun readableContentColor(background: Color): Color {
    if (background.alpha < 0.1f) return Color(0xff1d1b20)
    val luminance = 0.2126f * background.red + 0.7152f * background.green + 0.0722f * background.blue
    return if (luminance > 0.45f) Color(0xff1d1b20) else Color.White
}

@Composable
private fun SemanticButton(store: MirrorStore, node: MirrorStore.MirrorNode, modifier: Modifier) {
    val click = node.on["click"] ?: return
    val background = colorProp(node, "background")
    val colors = if (background != null) {
        ButtonDefaults.buttonColors(containerColor = background, contentColor = readableContentColor(background))
    } else {
        ButtonDefaults.buttonColors()
    }
    Button(onClick = { store.postUiEvent(click, "") }, modifier = modifier, colors = colors) {
        Text(
            node.text,
            color = colorProp(node, "color") ?: Color.Unspecified,
            fontSize = numberProp(node, "font-size", 14f).sp,
            fontWeight = if (boolProp(node, "bold")) FontWeight.Bold else FontWeight.Normal,
        )
    }
}

private data class InputEcho(val seq: Long, val text: String)

@Composable
private fun SemanticInput(store: MirrorStore, node: MirrorStore.MirrorNode, modifier: Modifier) {
    var localValue by remember(node.id) {
        mutableStateOf(TextFieldValue(node.text, selection = TextRange(node.text.length)))
    }
    val pendingEchoes = remember(node.id) { mutableStateListOf<InputEcho>() }
    val lastAuthoritative = remember(node.id) { mutableStateOf(node.text) }
    LaunchedEffect(node.id, store.revision) {
        val authoritative = node.text
        val authoritativeChanged = lastAuthoritative.value != authoritative
        val latestProcessed = pendingEchoes.indexOfLast { it.seq <= store.appliedInputSeq }
        var reset = false
        if (latestProcessed >= 0) {
            if (pendingEchoes[latestProcessed].text == authoritative) {
                repeat(latestProcessed + 1) { pendingEchoes.removeAt(0) }
            } else {
                reset = true
            }
        } else if (authoritativeChanged) {
            reset = true
        }
        if (reset) {
            pendingEchoes.clear()
            if (localValue.composition == null && localValue.text != authoritative) {
                localValue = TextFieldValue(authoritative, selection = TextRange(authoritative.length))
            }
        }
        lastAuthoritative.value = authoritative
    }
    val focusRequester = remember(node.id) { FocusRequester() }
    val focused = boolProp(node, "focused")
    LaunchedEffect(focused) {
        if (focused) focusRequester.requestFocus()
    }
    val textColor = colorProp(node, "color") ?: Color(0xff1d1b20)
    val placeholder = stringProp(node, "placeholder")
    BasicTextField(
        value = localValue,
        onValueChange = { value ->
            val textChanged = value.text != localValue.text
            val compositionEnded = localValue.composition != null && value.composition == null
            localValue = value
            // Composition text is transient platform-editor state. It must not
            // cross the semantic bridge before the IME commits it.
            if (value.composition == null && (textChanged || compositionEnded)) {
                node.on["input"]?.let { handler ->
                    val seq = store.postInputEvent(handler, value.text)
                    pendingEchoes.add(InputEcho(seq, value.text))
                }
            }
        },
        modifier = modifier
            .focusRequester(focusRequester)
            .onFocusChanged { state -> if (state.isFocused) store.postInputFocused() },
        textStyle = androidx.compose.ui.text.TextStyle(
            color = textColor,
            fontSize = numberProp(node, "font-size", 14f).sp,
        ),
        singleLine = true,
        cursorBrush = SolidColor(if (boolProp(node, "caret-hidden")) Color.Transparent else textColor),
        keyboardOptions = KeyboardOptions(imeAction = ImeAction.Done),
        keyboardActions = KeyboardActions(onDone = {
            node.on["submit"]?.let { handler -> store.postUiEvent(handler, "") }
        }),
        decorationBox = { inner ->
            if (localValue.text.isEmpty() && placeholder.isNotEmpty()) {
                Text(
                    placeholder,
                    color = Color(0xff8a8578),
                    fontSize = numberProp(node, "font-size", 14f).sp,
                )
            }
            inner()
        },
    )
}
