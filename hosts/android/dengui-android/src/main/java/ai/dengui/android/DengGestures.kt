package ai.dengui.android

import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.gestures.calculateRotation
import androidx.compose.foundation.gestures.calculateZoom
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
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

@ConsistentCopyVisibility
data class DengGestureSpec internal constructor(
  val id: String, val kinds: Set<String>, val axis: String, val live: Boolean,
  val preview: Boolean,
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
      DengGestureSpec(id, kinds, axis, get("live") as Boolean, get("preview") as Boolean)
    }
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
  val kinds = spec.kinds
  val shift = remember(spec) { mutableStateOf(Offset.Zero) }
  val zoom = remember(spec) { mutableStateOf(1f) }
  val turn = remember(spec) { mutableStateOf(0f) }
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
        var scale = 1f
        var radians = 0f
        var dragging = false
        var transforming = false
        var pinching = false
        var rotating = false
        var held = false
        fun send(kind: String, phase: String = "Ended") {
          if (spec.preview && kind in kinds) {
            val reset = phase == "Ended" || phase == "Cancelled"
            when (kind) {
              "Drag" -> shift.value = if (reset) Offset.Zero else delta
              "Pinch" -> zoom.value = if (reset) 1f else scale
              "Rotate" -> turn.value = if (reset) 0f else radians
            }
          }
          spec.action(kind, phase, delta, scale, radians)?.let(dispatch)
        }
        fun finish(phase: String) {
          if (dragging) {
            dragging = false
            send("Drag", phase)
            if (phase == "Ended" && max(abs(delta.x), abs(delta.y)) >= 48f) send("Swipe")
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
  }.then(if (spec.preview) Modifier.graphicsLayer {
    translationX = shift.value.x * density
    translationY = shift.value.y * density
    scaleX = zoom.value
    scaleY = zoom.value
    rotationZ = Math.toDegrees(turn.value.toDouble()).toFloat()
  } else Modifier)
}
