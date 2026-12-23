package ai.dengui.android

import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.displayCutout
import androidx.compose.foundation.layout.ime
import androidx.compose.foundation.layout.systemBars
import androidx.compose.foundation.layout.union
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.State
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.MotionDurationScale
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.LayoutDirection
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.compose.LocalLifecycleOwner
import org.json.JSONObject

// The capture application runs in its own process. No global device
// animation or font preference is changed, even if a capture crashes.
internal var dengCaptureReduceMotion = false
@Volatile internal var dengCaptureViewport: ViewportFacts? = null

@Composable
internal fun dengMotionScale(): Float {
  if (BuildConfig.DEBUG && dengCaptureReduceMotion) return 0f
  return rememberCoroutineScope().coroutineContext[MotionDurationScale]?.scaleFactor ?: 1f
}

/** Mount the process's core. Compose owns measurement, insets, editing and sheets. */
@Composable
fun DenguiView(
  core: DengCore<JSONObject>,
  modifier: Modifier = Modifier,
  slice: String = "main",
  resolveText: (String, Map<String, String>) -> String = { name, _ ->
    when (name) {
      "app.done" -> "Done"
      "app.cancel" -> "Cancel"
      "app.retry" -> "Retry"
      "app.search" -> "Search"
      else -> name
    }
  },
  onScreenCommitted: ((DengUiScreen) -> Unit)? = null,
  customSlot: ((DengCustomSlot) -> (@Composable () -> Unit)?)? = null,
) {
  val bounds = remember { mutableStateOf(IntSize.Zero) }
  BindEnvironment(core, bounds)
  key(core, slice) {
    val slotStore = remember { DengSlotStore() }
    var screen by remember { mutableStateOf(DengUiScreen.Empty) }
    DisposableEffect(core, slice) {
      val unsub = core.observeRawSlice(slice) { raw ->
        if (raw == null) {
          slotStore.reset()
          screen = DengUiScreen.Empty
        } else if (isValuesPatchJson(raw) && screen.id.isNotEmpty()) {
          val values = raw.getJSONObject("\$values")
          if (values.has("\$lists")) {
            val next = screen.applyValuesPatch(values)
            slotStore.syncFrom(next)
            screen = next
          } else {
            slotStore.applyPatch(values)
          }
        } else {
          val next = DengUiScreen.fromJson(raw)
          slotStore.syncFrom(next)
          screen = next
        }
      }
      val unsubBin = core.observeScreenBinary(
        slice,
        onScreen = { next ->
          slotStore.syncFrom(next)
          screen = next
        },
        onPatch = { patch ->
          if (screen.id.isNotEmpty()) {
            if (patch.hasListOps) {
              val next = screen.applyBinaryPatch(patch)
              slotStore.syncFrom(next)
              screen = next
            } else {
              slotStore.applyBinaryPatch(patch)
            }
          }
        },
        onClear = {
          slotStore.reset()
          screen = DengUiScreen.Empty
        },
      )
      onDispose {
        unsub()
        unsubBin()
      }
    }
    if (onScreenCommitted != null) SideEffect { onScreenCommitted(screen) }
    CompositionLocalProvider(LocalDengSlots provides slotStore) {
      DengSemanticScreen(
        screen = screen, resolveText = resolveText, dispatch = core::dispatch,
        rowProvider = core, modifier = modifier.onSizeChanged { bounds.value = it },
        customSlot = customSlot,
      )
    }
  }
}

/**
 * Subscribe to an auxiliary `view_slices` entry (such as a compact telemetry or custom canvas slice)
 * independently from the structural semantic screen slice.
 */
@Composable
fun <T> rememberDengSlice(
  core: DengCore<*>,
  key: String,
  initial: T,
  decode: (JSONObject) -> T,
): State<T> {
  val flow = remember(core, key) { core.sliceFlow(key, initial, decode) }
  return flow.collectAsState()
}

// Keep layout and preference reads out of the subtree that observes the page.
// A model update by itself should never feed another timestamp to the core.
@Composable
private fun BindEnvironment(core: DengCore<JSONObject>, bounds: State<IntSize>) {
  val lifecycle = LocalLifecycleOwner.current.lifecycle
  val publisher = remember(core) { EnvironmentPublisher(core::setEnvironment) }
  DisposableEffect(core, lifecycle) {
    core.start()
    val observer = LifecycleEventObserver { owner, _ ->
      publisher.phase(owner.lifecycle.currentState)
    }
    lifecycle.addObserver(observer)
    publisher.phase(lifecycle.currentState)
    onDispose { lifecycle.removeObserver(observer) }
  }
  val size = bounds.value
  if (size.width <= 0 || size.height <= 0) return
  val density = LocalDensity.current
  val direction = LocalLayoutDirection.current
  val bars = WindowInsets.systemBars.union(WindowInsets.displayCutout)
  val duration = dengMotionScale()
  val facts = ViewportFacts(
    width = size.width, height = size.height, density = density.density, fontScale = density.fontScale,
    dark = isSystemInDarkTheme(), reduceMotion = duration == 0f,
    locale = LocalConfiguration.current.locales[0].toLanguageTag(),
    top = bars.getTop(density), bottom = bars.getBottom(density),
    left = bars.getLeft(density, direction), right = bars.getRight(density, direction),
    rtl = direction == LayoutDirection.Rtl, keyboard = WindowInsets.ime.getBottom(density),
  )
  SideEffect {
    if (BuildConfig.DEBUG) dengCaptureViewport = facts
    publisher.update(facts)
  }
}

internal data class ViewportFacts(
  val width: Int, val height: Int, val density: Float, val fontScale: Float,
  val dark: Boolean, val reduceMotion: Boolean, val locale: String,
  val top: Int, val bottom: Int, val left: Int, val right: Int, val rtl: Boolean, val keyboard: Int,
) {
  fun json(phase: String, now: Long): JSONObject {
    fun dp(px: Int) = px.toDouble() / density
    return JSONObject()
      .put("os", "android").put("host", "compose")
      .put("viewport_width", dp(width)).put("viewport_height", dp(height))
      .put("safe_area_top", dp(top)).put("safe_area_bottom", dp(bottom))
      .put("safe_area_leading", dp(if (rtl) right else left))
      .put("safe_area_trailing", dp(if (rtl) left else right))
      .put("keyboard_visible", keyboard > 0).put("keyboard_bottom_inset", dp(keyboard))
      .put("horizontal_size_class", if (dp(width - left - right) < 600) "compact" else "regular")
      .put("vertical_size_class", if (dp(height - top - bottom) < 480) "compact" else "regular")
      .put("scale", density.toDouble()).put("font_scale", fontScale.toDouble())
      .put("color_scheme", if (dark) "dark" else "light").put("reduce_motion", reduceMotion)
      .put("locale", locale).put("lifecycle", phase).put("now_ms", now)
  }
}

internal class EnvironmentPublisher(private val send: (JSONObject) -> Unit) {
  private var facts: ViewportFacts? = null
  private var phase = "background"

  fun phase(state: Lifecycle.State) {
    val next = when (state) {
      Lifecycle.State.RESUMED -> "active"
      Lifecycle.State.STARTED -> "inactive"
      else -> "background"
    }
    if (next == phase) return
    phase = next
    facts?.let { send(it.json(phase, System.currentTimeMillis())) }
  }

  fun update(value: ViewportFacts) {
    if (value == facts) return
    facts = value
    send(value.json(phase, System.currentTimeMillis()))
  }
}
