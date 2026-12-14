package ai.dengui.android

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.LinearOutSlowInEasing
import androidx.compose.animation.core.tween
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

private class Targets {
  var origin = Offset.Zero
  val marks = mutableSetOf<Mark>()

  fun collect(artwork: Boolean): Map<String, Rect> = marks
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
  // Draw the artwork once above the two route surfaces. The original
  // node still owns layout, input and semantics.
  return placed.drawWithContent {
    layer.record { this@drawWithContent.drawContent() }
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
    next.path.dropLast(1) == old.path && next.path.size == old.path.size + 1 -> before[nextId]
    old.path.dropLast(1) == next.path && old.path.size == next.path.size + 1 -> after[oldId]
    else -> null
  }?.intersect(viewport) ?: return null
  return rect.takeIf { it.isFinite && it.width >= 8f && it.height >= 8f }
}

private fun DrawScope.drawArt(targets: Targets, from: Map<String, Rect>, t: Float) {
  val viewport = Rect(Offset.Zero, size)
  val art = targets.marks.filter { it.layer != null }
  val counts = art.groupingBy { it.id }.eachCount()
  for (mark in art) {
    val graphic = mark.layer ?: continue
    if (graphic.size.width <= 0 || graphic.size.height <= 0) continue
    val box = mark.box.translate(-targets.origin)
    if (!viewport.overlaps(box)) continue
    val start = from[mark.id]?.takeIf { counts[mark.id] == 1 && viewport.overlaps(it) }
    val rect = if (start == null) box else lerp(start, box, t)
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
  val last = remember { LastRoute(key, eligible) }
  val reveal = remember(key) { key != last.key && (!eligible || !last.eligible) }
  SideEffect { last.key = key; last.eligible = eligible }
  // Leaving the public drawing group drops both previous render layers.
  if (!motion || navigation.presented) return this
  val opacity = remember(key) { Animatable(if (reveal) .36f else 1f) }
  LaunchedEffect(key) {
    if (reveal) opacity.animateTo(1f, tween(theme.fade, easing = LinearOutSlowInEasing))
  }
  val surface = if (reveal) graphicsLayer { alpha = opacity.value } else this
  if (!eligible) return surface
  val first = rememberGraphicsLayer()
  val second = rememberGraphicsLayer()
  val layers = remember(first, second) { RouteLayers(first) }
  val progress = remember(key) { Animatable(if (layers.drawn == null) 1f else 0f) }
  val duration = remember(key) {
    val move = layers.drawn?.let { key.from(it) }
    when {
      move == RouteMove.Next || move == RouteMove.Previous -> theme.tab
      (move == RouteMove.Push && card != null) || (move == RouteMove.Pop && layers.lastCard != null) -> theme.card
      else -> theme.route
    }
  }
  LaunchedEffect(key) {
    if (progress.value < 1f) progress.animateTo(1f, tween(duration, easing = LinearOutSlowInEasing))
  }
  return surface.onGloballyPositioned { targets?.origin = it.positionInRoot() }.drawWithContent {
    val viewport = Rect(Offset.Zero, size)
    val boxes = targets?.collect(false).orEmpty()
    if (layers.drawn != key) {
      val prior = layers.drawn
      layers.move = prior?.let { key.from(it) }
      layers.priorArt = if (prior?.tab == key.tab) layers.artwork else emptyMap()
      layers.rect = prior?.let { sourceCard(it, key, layers.lastCard, card, layers.lastBoxes, boxes, viewport) }
      layers.outgoing = layers.active.takeIf { layers.move != null }
      layers.active = if (layers.active === first) second else first
      layers.drawn = key
    }
    layers.lastBoxes = boxes
    layers.lastCard = card
    layers.artwork = targets?.collect(true).orEmpty()
    val current = layers.active
    current.alpha = 1f
    current.record {
      drawRect(background)
      this@drawWithContent.drawContent()
    }
    val t = progress.value
    val move = layers.move
    val old = layers.outgoing
    val rect = layers.rect
    if (old == null || move == null || t >= 1f || old.size != current.size) {
      if (old != null) old.record { /* Drop the previous display list. */ }
      layers.outgoing = null
      layers.priorArt = emptyMap()
      layers.rect = null
      drawLayer(current)
    } else if (rect != null) {
      val opening = move == RouteMove.Push
      val amount = if (opening) t else 1f - t
      val shape = lerp(rect, viewport, amount)
      val radius = theme.corner.dp.toPx() * (1f - amount)
      val aperture = Path().apply { addRoundRect(RoundRect(shape, CornerRadius(radius))) }
      drawLayer(current)
      old.alpha = ((1f - t) / .12f).coerceIn(0f, 1f)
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
    if (targets != null) clipRect { drawArt(targets, layers.priorArt, t) }
  }
}
