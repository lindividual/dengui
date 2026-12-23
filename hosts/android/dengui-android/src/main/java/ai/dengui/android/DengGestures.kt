package ai.dengui.android

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.spring
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.gestures.calculateRotation
import androidx.compose.foundation.gestures.calculateZoom
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.onLongClick
import androidx.compose.ui.semantics.semantics
import kotlinx.coroutines.Job
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import org.json.JSONObject
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.sqrt

data class DengGestureBinding(
  val property: String,
  val source: String,
  val factor: Double,
  val min: Double,
  val max: Double,
  val rubberBand: Double,
) {
  companion object {
    private val props = setOf("OffsetX", "OffsetY", "Scale", "Rotation", "Opacity")
    private val sources = setOf("Drag", "Pinch", "Rotate")
    internal fun read(json: JSONObject): DengGestureBinding = with(json) {
      val property = getString("property")
      val source = getString("source")
      val factor = getDouble("factor")
      val min = getDouble("min")
      val max = getDouble("max")
      val rubberBand = getDouble("rubber_band")
      require(property in props && source in sources)
      require(factor.isFinite() && min.isFinite() && max.isFinite() && rubberBand.isFinite())
      require(min <= max && rubberBand in 0.0..1.0)
      require(property != "Scale" || min > 0.0)
      require(property != "Opacity" || (min >= 0.0 && max <= 1.0))
      DengGestureBinding(property, source, factor, min, max, rubberBand)
    }
  }
}

data class DengSpringSnap(
  val threshold: Double,
  val velocityThreshold: Double,
  val stiffness: Double,
  val damping: Double,
  val commitTarget: Double,
) {
  companion object {
    internal fun read(json: JSONObject): DengSpringSnap = with(json) {
      val threshold = getDouble("threshold")
      val velocityThreshold = getDouble("velocity_threshold")
      val stiffness = getDouble("stiffness")
      val damping = getDouble("damping")
      val commitTarget = getDouble("commit_target")
      require(
        threshold.isFinite() && velocityThreshold.isFinite() &&
          stiffness.isFinite() && damping.isFinite() && commitTarget.isFinite(),
      )
      require(threshold > 0.0 && velocityThreshold >= 0.0 && stiffness > 0.0 && damping > 0.0)
      DengSpringSnap(threshold, velocityThreshold, stiffness, damping, commitTarget)
    }
  }
}

data class DengGestureTransform(
  val offsetX: Float = 0f,
  val offsetY: Float = 0f,
  val scale: Float = 1f,
  val rotation: Float = 0f,
  val opacity: Float = 1f,
) {
  companion object {
    val Identity = DengGestureTransform()
  }
}

data class DengSnapDecision(
  val committed: Boolean,
  val direction: Double,
  val targetOffset: Double,
)

@ConsistentCopyVisibility
data class DengGestureSpec internal constructor(
  val id: String, val kinds: Set<String>, val axis: String, val live: Boolean,
  val preview: Boolean,
  val bindings: List<DengGestureBinding>? = null,
  val snap: DengSpringSnap? = null,
) {
  companion object {
    private val allowed = setOf("Tap", "DoubleTap", "LongPress", "Drag", "Swipe", "Pinch", "Rotate")
    internal fun read(json: JSONObject): DengGestureSpec = with(json) {
      val id = get("id") as String
      require(id.matches(Regex("[a-zA-Z0-9._:-]{1,128}")))
      val raw = getJSONArray("kinds")
      require(raw.length() in 1..allowed.size)
      val kinds = List(raw.length()) { raw.get(it) as String }.toSet()
      require(kinds.size == raw.length() && allowed.containsAll(kinds))
      val axis = get("axis") as String
      require(axis in setOf("both", "horizontal", "vertical"))
      val bindings = if (has("bindings") && !isNull("bindings")) {
        val arr = getJSONArray("bindings")
        require(arr.length() in 1..8)
        val parsed = List(arr.length()) { DengGestureBinding.read(arr.getJSONObject(it)) }
        require(parsed.map { it.property }.toSet().size == parsed.size)
        require(parsed.all { it.source in kinds })
        parsed
      } else null
      val snap = if (has("snap") && !isNull("snap")) {
        DengSpringSnap.read(getJSONObject("snap"))
      } else null
      DengGestureSpec(id, kinds, axis, get("live") as Boolean, get("preview") as Boolean, bindings, snap)
    }

    private fun clampWithRubberBand(value: Double, min: Double, max: Double, rubberBand: Double): Double = when {
      value < min -> min + (value - min) * rubberBand
      value > max -> max + (value - max) * rubberBand
      else -> value
    }
  }

  internal fun evaluateBindings(delta: Offset, scale: Float = 1f, rotation: Float = 0f): DengGestureTransform {
    var ox = 0.0
    var oy = 0.0
    var sc = 1.0
    var rot = 0.0
    var op = 1.0
    val bs = bindings
    if (!bs.isNullOrEmpty()) {
      for (b in bs) {
        val rawInput = when (b.source) {
          "Drag" -> if (b.property == "OffsetY") delta.y.toDouble() else if (axis == "vertical") delta.y.toDouble() else delta.x.toDouble()
          "Pinch" -> scale.toDouble() - 1.0
          "Rotate" -> rotation.toDouble()
          else -> continue
        }
        val base = if (b.property == "Scale" || b.property == "Opacity") 1.0 else 0.0
        val signedInput = if (b.property == "Opacity" && b.factor < 0.0) abs(rawInput) else rawInput
        val rawVal = base + signedInput * b.factor
        val clamped = clampWithRubberBand(rawVal, b.min, b.max, b.rubberBand)
        when (b.property) {
          "OffsetX" -> ox = clamped
          "OffsetY" -> oy = clamped
          "Scale" -> sc = max(0.0001, clamped)
          "Rotation" -> rot = clamped
          "Opacity" -> op = clamped.coerceIn(0.0, 1.0)
        }
      }
      return DengGestureTransform(ox.toFloat(), oy.toFloat(), sc.toFloat(), rot.toFloat(), op.toFloat())
    }
    if (preview) {
      return DengGestureTransform(delta.x, delta.y, max(0.0001f, scale), rotation, 1f)
    }
    return DengGestureTransform.Identity
  }

  internal fun evaluateSnap(delta: Offset, velocity: Offset): DengSnapDecision? {
    val s = snap ?: return null
    val useY = axis == "vertical" || (axis == "both" && abs(delta.y) > abs(delta.x))
    val primaryDelta = if (useY) delta.y.toDouble() else delta.x.toDouble()
    val primaryVelocity = if (useY) velocity.y.toDouble() else velocity.x.toDouble()
    val committed = abs(primaryDelta) >= s.threshold ||
      (s.velocityThreshold > 0.0 && abs(primaryVelocity) >= s.velocityThreshold && primaryDelta * primaryVelocity >= 0.0)
    val direction = if (primaryDelta >= 0.0) 1.0 else -1.0
    val targetOffset = if (committed) direction * s.commitTarget else 0.0
    return DengSnapDecision(committed, direction, targetOffset)
  }

  internal fun accepts(delta: Offset) = axis == "both" ||
    (axis == "horizontal") == (abs(delta.x) >= abs(delta.y))

  internal fun action(kind: String, phase: String = "Ended", delta: Offset = Offset.Zero,
                      scale: Float = 1f, rotation: Float = 0f): DengUiAction? {
    if (kind !in kinds || (!live && phase != "Ended")) return null
    val move = kind == "Drag" || kind == "Swipe"
    val event = JSONObject().put("id", id).put("kind", kind).put("phase", phase)
      .put("dx", if (move) delta.x else 0f).put("dy", if (move) delta.y else 0f)
      .put("scale", if (kind == "Pinch") scale else 1f)
      .put("rotation", if (kind == "Rotate") rotation else 0f)
    return DengUiAction(JSONObject().put("gesture", event), null, false, null)
  }
}

@Composable
internal fun Modifier.dengGestures(spec: DengGestureSpec, activate: (DengUiAction) -> Unit): Modifier {
  val dispatch by rememberUpdatedState(activate)
  val scope = rememberCoroutineScope()
  val kinds = spec.kinds
  val hasLocal = !spec.bindings.isNullOrEmpty() || spec.preview
  val offsetX = remember(spec) { Animatable(0f) }
  val offsetY = remember(spec) { Animatable(0f) }
  val zoom = remember(spec) { Animatable(1f) }
  val turn = remember(spec) { Animatable(0f) }
  val opacity = remember(spec) { Animatable(1f) }
  return semantics(mergeDescendants = true) {
    spec.action("Tap")?.let { onClick { dispatch(it); true } }
    spec.action("LongPress")?.let { onLongClick { dispatch(it); true } }
  }.pointerInput(spec) {
    coroutineScope {
      var pending: Job? = null
      var firstTap = Offset.Zero
      awaitEachGesture {
        val down = awaitFirstDown(requireUnconsumed = false)
        // Child buttons own clicks. Wait for motion before consuming their stream.
        val childPressed = down.isConsumed
        var delta = Offset.Zero
        var prevDelta = Offset.Zero
        var prevTime = down.uptimeMillis
        var velocity = Offset.Zero
        var scale = 1f
        var radians = 0f
        var dragging = false
        var transforming = false
        var pinching = false
        var rotating = false
        var held = false
        fun settle(target: DengGestureTransform) {
          if (!hasLocal) return
          val s = spec.snap
          scope.launch {
            if (s != null) {
              val ratio = (s.damping / (2.0 * sqrt(s.stiffness))).toFloat().coerceIn(0.1f, 2f)
              val specAnim = spring<Float>(dampingRatio = ratio, stiffness = s.stiffness.toFloat())
              launch { offsetX.animateTo(target.offsetX, specAnim) }
              launch { offsetY.animateTo(target.offsetY, specAnim) }
              launch { zoom.animateTo(target.scale, specAnim) }
              launch { turn.animateTo(target.rotation, specAnim) }
              launch { opacity.animateTo(target.opacity, specAnim) }
            } else {
              offsetX.snapTo(target.offsetX)
              offsetY.snapTo(target.offsetY)
              zoom.snapTo(target.scale)
              turn.snapTo(target.rotation)
              opacity.snapTo(target.opacity)
            }
          }
        }
        fun send(kind: String, phase: String = "Ended", decision: DengSnapDecision? = null) {
          if (hasLocal && (!spec.bindings.isNullOrEmpty() || kind in kinds)) {
            val reset = phase == "Ended" || phase == "Cancelled"
            if (reset) {
              val target = if (decision?.committed == true) {
                if (spec.axis == "vertical") DengGestureTransform(offsetY = decision.targetOffset.toFloat())
                else DengGestureTransform(offsetX = decision.targetOffset.toFloat())
              } else DengGestureTransform.Identity
              settle(target)
            } else {
              val next = spec.evaluateBindings(delta, scale, radians)
              scope.launch {
                offsetX.snapTo(next.offsetX)
                offsetY.snapTo(next.offsetY)
                zoom.snapTo(next.scale)
                turn.snapTo(next.rotation)
                opacity.snapTo(next.opacity)
              }
            }
          }
          val allowDispatch = spec.snap == null || spec.live || kind != "Drag" && kind != "Swipe" || (decision?.committed == true)
          if (allowDispatch) {
            spec.action(kind, phase, delta, scale, radians)?.let(dispatch)
          }
        }
        fun finish(phase: String) {
          if (dragging) {
            dragging = false
            val decision = if (phase == "Ended") spec.evaluateSnap(delta, velocity) else null
            send("Drag", phase, decision)
            if (phase == "Ended" && max(abs(delta.x), abs(delta.y)) >= 48f) {
              send("Swipe", "Ended", decision)
            }
          }
          if (transforming) {
            transforming = false
            if (pinching) send("Pinch", phase)
            if (rotating) send("Rotate", phase)
          }
        }
        val hold = if (!childPressed && "LongPress" in kinds) launch {
          delay(500)
          held = true
          send("LongPress")
        } else null
        try {
          while (true) {
            val event = awaitPointerEvent()
            if (event.changes.any { it.isConsumed }) break
            val pressed = event.changes.count { it.pressed }
            if (held) {
              event.changes.forEach { it.consume() }
              if (pressed == 0) break
              continue
            }
            if (pressed > 2) break
            if (transforming) {
              scale = (scale * event.calculateZoom()).coerceIn(0.0001f, 10000f)
              radians += Math.toRadians(event.calculateRotation().toDouble()).toFloat()
              event.changes.forEach { it.consume() }
              if (pressed < 2) {
                finish("Ended")
                break
              }
              if (!pinching && abs(scale - 1f) >= 0.05f) {
                pinching = true
                send("Pinch", "Started")
              }
              if (!rotating && abs(radians) >= 0.1f) {
                rotating = true
                send("Rotate", "Started")
              }
              if (pinching) send("Pinch", "Changed")
              if (rotating) send("Rotate", "Changed")
              continue
            }
            if (pressed == 2) {
              hold?.cancel()
              if ("Pinch" !in kinds && "Rotate" !in kinds) break
              finish("Cancelled")
              transforming = true
              event.changes.forEach { it.consume() }
              continue
            }
            val change = event.changes.firstOrNull { it.id == down.id } ?: break
            delta = (change.position - down.position) / density
            val dt = change.uptimeMillis - prevTime
            if (dt > 0) {
              velocity = (delta - prevDelta) * (1000f / dt.toFloat())
              prevDelta = delta
              prevTime = change.uptimeMillis
            }
            if (!dragging && delta.getDistance() >= 8f) {
              hold?.cancel()
              if (("Drag" !in kinds && "Swipe" !in kinds) || !spec.accepts(delta)) break
              dragging = true
              send("Drag", "Started")
            }
            if (dragging) {
              change.consume()
              if (pressed == 0) {
                finish("Ended")
                break
              }
              send("Drag", "Changed")
            } else if (pressed == 0) {
              if (childPressed) break
              change.consume()
              if ("DoubleTap" !in kinds) send("Tap")
              else if (pending?.isActive == true && (change.position - firstTap).getDistance() <= 32 * density) {
                pending?.cancel()
                send("DoubleTap")
              } else {
                if (pending?.isActive == true) {
                  pending?.cancel()
                  send("Tap")
                }
                firstTap = change.position
                pending = launch { delay(300); send("Tap") }
              }
              break
            }
          }
        } finally {
          hold?.cancel()
          finish("Cancelled")
        }
      }
    }
  }.then(if (hasLocal) Modifier.graphicsLayer {
    translationX = offsetX.value * density
    translationY = offsetY.value * density
    scaleX = zoom.value
    scaleY = zoom.value
    rotationZ = Math.toDegrees(turn.value.toDouble()).toFloat()
    alpha = opacity.value
  } else Modifier)
}
