package ai.dengui.android

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.LinearOutSlowInEasing
import androidx.compose.animation.core.tween
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.remember
import androidx.compose.runtime.SideEffect
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.clipRect
import androidx.compose.ui.graphics.drawscope.translate
import androidx.compose.ui.graphics.layer.GraphicsLayer
import androidx.compose.ui.graphics.layer.drawLayer
import androidx.compose.ui.graphics.rememberGraphicsLayer
import androidx.compose.ui.unit.LayoutDirection

internal data class RouteKey(val tab: Int, val path: List<Int>, val step: Int) {
  fun from(old: RouteKey): RouteMove? = when {
    path.isEmpty() || old.path.isEmpty() -> null
    tab != old.tab -> if (tab > old.tab) RouteMove.Next else RouteMove.Previous
    path != old.path -> if (old.path.take(path.size) == path) RouteMove.Pop else RouteMove.Push
    step != old.step -> if (step < old.step) RouteMove.Pop else RouteMove.Push
    else -> null
  }
}

internal enum class RouteMove(val enter: Float, val exit: Float, val duration: Int) {
  Push(1f, -.26f, 340), Pop(-.26f, 1f, 340),
  Next(.12f, -.12f, 240), Previous(-.12f, .12f, 240)
}

private class LastRoute(var key: RouteKey, var eligible: Boolean)

private class RouteLayers(first: GraphicsLayer) {
  var active = first
  var outgoing: GraphicsLayer? = null
  var drawn: RouteKey? = null
  var move: RouteMove? = null
}

/**
 * A pair of render layers, with only one live composition. Apply outside the
 * scrolling viewport. Set allowsExit only for public content. Private screens
 * draw directly and never become an outgoing render layer.
 */
@Composable
fun Modifier.dengRouteTransition(
  navigation: DengRoutePath, background: Color, step: Int = 0, allowsExit: Boolean = false
): Modifier {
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
    if (reveal) opacity.animateTo(1f, tween(220, easing = LinearOutSlowInEasing))
  }
  val surface = if (reveal) graphicsLayer { alpha = opacity.value } else this
  if (!eligible) return surface
  val first = rememberGraphicsLayer()
  val second = rememberGraphicsLayer()
  val layers = remember(first, second) { RouteLayers(first) }
  val progress = remember(key) { Animatable(if (layers.drawn == null) 1f else 0f) }
  LaunchedEffect(key) {
    val move = layers.drawn?.let { key.from(it) } ?: layers.move
    if (progress.value < 1f) progress.animateTo(1f, tween(move?.duration ?: 340, easing = LinearOutSlowInEasing))
  }
  return surface.drawWithContent {
    if (layers.drawn != key) {
      layers.move = layers.drawn?.let { key.from(it) }
      layers.outgoing = layers.active.takeIf { layers.move != null }
      layers.active = if (layers.active === first) second else first
      layers.drawn = key
    }
    val current = layers.active
    current.alpha = 1f
    current.record {
      drawRect(background)
      this@drawWithContent.drawContent()
    }
    val t = progress.value
    val move = layers.move
    val old = layers.outgoing
    if (old == null || move == null || t >= 1f || old.size != current.size) {
      if (old != null) old.record { /* Drop the previous display list. */ }
      layers.outgoing = null
      drawLayer(current)
    } else {
      val w = size.width * if (layoutDirection == LayoutDirection.Rtl) -1f else 1f
      val tab = move == RouteMove.Next || move == RouteMove.Previous
      clipRect {
        if (move == RouteMove.Push) translate(w * move.exit * t) { drawLayer(old) }
        translate(w * move.enter * (1f - t)) { drawLayer(current) }
        if (move != RouteMove.Push) {
          old.alpha = if (tab) 1f - t else 1f
          translate(w * move.exit * t) { drawLayer(old) }
        }
      }
    }
  }
}
