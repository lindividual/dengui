package ai.dengui.android

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.CubicBezierEasing
import androidx.compose.animation.core.LinearOutSlowInEasing
import androidx.compose.animation.core.tween
import kotlin.math.abs
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.runtime.key
import androidx.compose.runtime.remember
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.*
import androidx.compose.ui.graphics.ClipOp
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.clipPath
import androidx.compose.ui.graphics.drawscope.clipRect
import androidx.compose.ui.graphics.drawscope.scale
import androidx.compose.ui.graphics.drawscope.translate
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.layer.GraphicsLayer
import androidx.compose.ui.graphics.layer.drawLayer
import androidx.compose.ui.graphics.rememberGraphicsLayer
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.positionInRoot
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.toSize

internal data class RouteKey(val tab: Int, val path: List<Int>, val step: Int) {
  fun from(old: RouteKey): RouteMove? = when {
    path.isEmpty() || old.path.isEmpty() -> null
    tab != old.tab -> if (tab > old.tab) RouteMove.Next else RouteMove.Previous
    path != old.path -> if (old.path.take(path.size) == path) RouteMove.Pop else RouteMove.Push
    step != old.step -> if (step < old.step) RouteMove.Pop else RouteMove.Push
    else -> null
  }
}

internal enum class RouteMove { Push, Pop, Next, Previous }

private class Mark(val id: String, val layer: GraphicsLayer?) {
  var box = Rect.Zero
}

private class ViewportOrigin {
  var offset = Offset.Zero
}

private class Targets {
  val marks = mutableSetOf<Mark>()
  var activeShared: Set<String> = emptySet()

  fun collect(artwork: Boolean, origin: Offset): Map<String, Rect> = marks
    .filter { (it.layer != null) == artwork && it.id.isNotEmpty() }
    .groupBy { it.id }.filterValues { it.size == 1 }
    .mapValues { it.value.single().box.translate(-origin) }
}

private val LocalTargets = compositionLocalOf<Targets?> { null }

@Composable
private fun Modifier.mark(id: String, artwork: Boolean): Modifier {
  val targets = LocalTargets.current ?: return this
  if (id.isEmpty()) return this
  val layer = if (artwork) rememberGraphicsLayer() else null
  val mark = remember(targets, id, layer) { Mark(id, layer) }
  DisposableEffect(mark) {
    targets.marks.add(mark)
    onDispose { targets.marks.remove(mark) }
  }
  val placed = onGloballyPositioned {
    mark.box = Rect(it.positionInRoot(), it.size.toSize())
  }
  if (layer == null) return placed
  // Draw the artwork in place at rest and record offscreen only for matched IDs during transitions.
  return placed.drawWithContent {
    if (id in targets.activeShared) {
      layer.record { this@drawWithContent.drawContent() }
    } else {
      drawContent()
    }
  }
}

@Composable
fun Modifier.dengCardSource(id: String) = mark(id, false)

@Composable
fun Modifier.dengSharedElement(id: String) = mark(id, true)

/** Scope matching to this viewport. No retained coordinates across private surfaces. */
@Composable
fun DengRouteViewport(
  path: DengRoutePath, surface: Color, modifier: Modifier = Modifier,
  step: Int = 0, allowsExit: Boolean = false, card: String? = null,
  content: @Composable BoxScope.() -> Unit
) {
  val enabled = LocalDengMotionEnabled.current && dengMotionScale() > 0f &&
    !path.presented && allowsExit
  val targets = if (enabled) remember(path.tab, path.path, step) { Targets() } else null
  CompositionLocalProvider(LocalTargets provides targets) {
    Box(modifier.dengRouteTransition(path, surface, step, allowsExit, card)) {
      // A reused scrolling RenderNode would also redraw inside the outgoing layer.
      key(path.tab, path.path, step) { content() }
    }
  }
}

internal fun sourceCard(
  old: RouteKey, next: RouteKey, oldId: String?, nextId: String?,
  before: Map<String, Rect>, after: Map<String, Rect>, viewport: Rect
): Rect? {
  if (old.tab != next.tab) return null
  val rect = when {
    next.path.dropLast(1) == old.path && next.path.size == old.path.size + 1 ->
      nextId?.takeIf { it.isNotEmpty() }?.let { before[it] }
    old.path.dropLast(1) == next.path && old.path.size == next.path.size + 1 ->
      oldId?.takeIf { it.isNotEmpty() }?.let { after[it] }
    else -> null
  }?.intersect(viewport) ?: return null
  return rect.takeIf { it.isFinite && it.width >= 8f && it.height >= 8f }
}

internal fun matchedSharedRects(
  old: RouteKey, next: RouteKey,
  before: Map<String, Rect>, after: Map<String, Rect>, viewport: Rect
): Map<String, Pair<Rect, Rect>> {
  if (old.tab != next.tab || next.from(old) == null) return emptyMap()
  val matches = LinkedHashMap<String, Pair<Rect, Rect>>()
  for ((id, end) in after) {
    if (id.isEmpty()) continue
    val start = before[id] ?: continue
    if (!start.isFinite || !end.isFinite) continue
    if (start.width <= 0f || start.height <= 0f || end.width <= 0f || end.height <= 0f) continue
    if (viewport.overlaps(start) && viewport.overlaps(end)) {
      matches[id] = start to end
    }
  }
  return matches
}

internal fun transitionDuration(
  old: RouteKey?, next: RouteKey, oldCard: String?, nextCard: String?,
  before: Map<String, Rect>, viewport: Rect, hasTargets: Boolean, theme: DengMotionTheme,
  after: Map<String, Rect> = emptyMap()
): Int {
  val move = old?.let { next.from(it) }
  if (move == RouteMove.Next || move == RouteMove.Previous) return theme.tab
  val directPush = old != null && old.tab == next.tab &&
    next.path.size == old.path.size + 1 && next.path.dropLast(1) == old.path
  val directPop = old != null && old.tab == next.tab &&
    old.path.size == next.path.size + 1 && old.path.dropLast(1) == next.path
  return when {
    hasTargets && (directPush || directPop) &&
      sourceCard(old!!, next, oldCard, nextCard, before, after, viewport) != null -> theme.card
    else -> theme.route
  }
}

private fun DrawScope.drawArt(
  targets: Targets, origin: Offset, from: Map<String, Rect>, matched: Set<String>, t: Float
) {
  val viewport = Rect(Offset.Zero, size)
  val art = targets.marks.filter { it.layer != null && it.id in matched }
  val counts = art.groupingBy { it.id }.eachCount()
  for (mark in art) {
    val graphic = mark.layer ?: continue
    if (graphic.size.width <= 0 || graphic.size.height <= 0) continue
    val box = mark.box.translate(-origin)
    if (!viewport.overlaps(box)) continue
    val start = from[mark.id]?.takeIf { counts[mark.id] == 1 && viewport.overlaps(it) } ?: continue
    val rect = lerp(start, box, t)
    val scale = minOf(rect.width / graphic.size.width, rect.height / graphic.size.height)
    translate(rect.center.x, rect.center.y) {
      scale(scale, scale, Offset.Zero) {
        translate(-graphic.size.width * .5f, -graphic.size.height * .5f) { drawLayer(graphic) }
      }
    }
  }
}

private class LastRoute(var key: RouteKey, var eligible: Boolean)

private class RouteLayers(first: GraphicsLayer) {
  var active = first
  var outgoing: GraphicsLayer? = null
  var drawn: RouteKey? = null
  var move: RouteMove? = null
  var lastCard: String? = null
  var lastBoxes = emptyMap<String, Rect>()
  var artwork = emptyMap<String, Rect>()
  var priorArt = emptyMap<String, Rect>()
  var matchedArt = emptySet<String>()
  var lastViewport = Rect.Zero
  var rect: Rect? = null
}

/**
 * A pair of render layers, with only one live composition. Apply outside the
 * scrolling viewport. Set allowsExit only for public content. Private screens
 * draw directly and never become an outgoing render layer.
 */
@Composable
fun Modifier.dengRouteTransition(
  navigation: DengRoutePath, background: Color, step: Int = 0, allowsExit: Boolean = false, card: String? = null
): Modifier {
  val theme = LocalDengMotionTheme.current
  val targets = LocalTargets.current
  val motion = LocalDengMotionEnabled.current && dengMotionScale() > 0f
  val key = RouteKey(navigation.tab, navigation.path, step)
  val eligible = motion && allowsExit && !navigation.presented
  val origin = remember { ViewportOrigin() }
  val located = onGloballyPositioned { origin.offset = it.positionInRoot() }
  val last = remember { LastRoute(key, eligible) }
  val reveal = remember(key) { key != last.key && (!eligible || !last.eligible) }
  SideEffect { last.key = key; last.eligible = eligible }
  // Leaving the public drawing group drops both previous render layers.
  if (!motion || navigation.presented) return located
  val opacity = remember(key) { Animatable(if (reveal) .36f else 1f) }
  LaunchedEffect(key) {
    if (reveal) opacity.animateTo(1f, tween(theme.fade, easing = LinearOutSlowInEasing))
  }
  val surface = if (reveal) located.graphicsLayer { alpha = opacity.value } else located
  if (!eligible) return surface
  val first = rememberGraphicsLayer()
  val second = rememberGraphicsLayer()
  val layers = remember(first, second) { RouteLayers(first) }
  val progress = remember(key) { Animatable(if (layers.drawn == null) 1f else 0f) }
  LaunchedEffect(key) {
    if (progress.value < 1f) {
      if (layers.drawn != key) withFrameNanos {}
      val matched = layers.drawn == key
      val isTab = matched && (layers.move == RouteMove.Next || layers.move == RouteMove.Previous)
      val isCard = matched && layers.rect != null
      val duration = when {
        isTab -> theme.tab
        isCard -> theme.card
        else -> theme.route
      }
      val easing = if (isCard) CubicBezierEasing(0.22f, 0.78f, 0.2f, 1f) else LinearOutSlowInEasing
      progress.animateTo(1f, tween(duration, easing = easing))
    }
  }
  return surface.drawWithContent {
    val viewport = Rect(Offset.Zero, size)
    val boxes = targets?.collect(false, origin.offset).orEmpty()
    val currentArt = targets?.collect(true, origin.offset).orEmpty()
    if (layers.drawn != key) {
      val prior = layers.drawn
      layers.move = prior?.let { key.from(it) }
      layers.priorArt = if (prior?.tab == key.tab) layers.artwork else emptyMap()
      layers.rect = prior?.let { sourceCard(it, key, layers.lastCard, card, layers.lastBoxes, boxes, viewport) }
      layers.matchedArt = if (prior != null && layers.move != null) {
        matchedSharedRects(prior, key, layers.priorArt, currentArt, viewport).keys
      } else emptySet()
      layers.outgoing = layers.active.takeIf { layers.move != null }
      layers.active = if (layers.active === first) second else first
      layers.drawn = key
    }
    layers.lastBoxes = boxes
    layers.lastCard = card
    layers.artwork = currentArt
    layers.lastViewport = viewport
    val t = progress.value
    val move = layers.move
    val old = layers.outgoing
    val rect = layers.rect
    val sizeMatches = old != null &&
      abs(old.size.width.toFloat() - size.width) <= 1f &&
      abs(old.size.height.toFloat() - size.height) <= 1f
    val animating = old != null && move != null && t < 1f && sizeMatches
    targets?.activeShared = if (animating) layers.matchedArt else emptySet()
    val current = layers.active
    current.alpha = 1f
    current.record {
      drawRect(background)
      this@drawWithContent.drawContent()
    }
    if (!animating || old.size != current.size) {
      if (animating && targets != null && targets.activeShared.isNotEmpty()) {
        targets.activeShared = emptySet()
        current.record {
          drawRect(background)
          this@drawWithContent.drawContent()
        }
      } else {
        targets?.activeShared = emptySet()
      }
      old?.record { /* Drop the previous display list. */ }
      layers.outgoing = null
      layers.priorArt = emptyMap()
      layers.matchedArt = emptySet()
      layers.rect = null
      drawLayer(current)
    } else {
      if (rect != null) {
        val opening = move == RouteMove.Push
        val amount = if (opening) t else 1f - t
        val shape = lerp(rect, viewport, amount)
        val radius = theme.corner.dp.toPx() * (1f - amount)
        val aperture = Path().apply { addRoundRect(RoundRect(shape, CornerRadius(radius))) }
        drawLayer(current)
        old.alpha = ((1f - t) / .36f).coerceIn(0f, 1f)
        clipPath(aperture, if (opening) ClipOp.Difference else ClipOp.Intersect) { drawLayer(old) }
      } else {
        val w = size.width * if (layoutDirection == LayoutDirection.Rtl) -1f else 1f
        val tab = move == RouteMove.Next || move == RouteMove.Previous
        val enter = when (move) {
          RouteMove.Push -> 1f
          RouteMove.Pop -> -theme.parallax
          RouteMove.Next -> .12f
          RouteMove.Previous -> -.12f
        }
        val exit = if (tab) -enter else if (move == RouteMove.Push) -theme.parallax else 1f
        clipRect {
          if (move == RouteMove.Push) translate(w * exit * t) { drawLayer(old) }
          translate(w * enter * (1f - t)) { drawLayer(current) }
          if (move != RouteMove.Push) {
            old.alpha = if (tab) 1f - t else 1f
            translate(w * exit * t) { drawLayer(old) }
          }
        }
      }
      if (targets != null && layers.matchedArt.isNotEmpty()) {
        clipRect { drawArt(targets, origin.offset, layers.priorArt, layers.matchedArt, t) }
      }
    }
  }
}
