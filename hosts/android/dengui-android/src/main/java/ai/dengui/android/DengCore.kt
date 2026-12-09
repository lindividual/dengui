package ai.dengui.android

import android.content.Context
import android.content.res.Configuration
import android.os.Handler
import android.os.Looper
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch
import org.json.JSONArray
import org.json.JSONObject
import java.util.Locale
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.CopyOnWriteArrayList
import java.util.concurrent.CountDownLatch
import java.util.concurrent.atomic.AtomicBoolean

class DengCore<VM>(
  initial: VM,
  private val decodeViewModel: (JSONObject) -> VM,
  val effectRuntime: EffectRuntime,
  val subscriptionRuntime: SubscriptionRuntime = SubscriptionRuntime(),
) {
  private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
  private val mainHandler = Handler(Looper.getMainLooper())

  private val _viewModel = MutableStateFlow(initial)
  val viewModel: StateFlow<VM> = _viewModel.asStateFlow()

  private val _rev = MutableStateFlow(0)
  val rev: StateFlow<Int> = _rev.asStateFlow()

  private val _pendingEffects = MutableStateFlow(0)
  val pendingEffects: StateFlow<Int> = _pendingEffects.asStateFlow()

  private val _activeSubscriptions = MutableStateFlow(0)
  val activeSubscriptions: StateFlow<Int> = _activeSubscriptions.asStateFlow()

  private val _slices = MutableStateFlow<Map<String, Any?>>(emptyMap())
  val slices: StateFlow<Map<String, Any?>> = _slices.asStateFlow()

  private val sliceFlows = ConcurrentHashMap<String, MutableStateFlow<Any?>>()
  private val typedSliceUpdaters = ConcurrentHashMap<String, CopyOnWriteArrayList<(JSONObject) -> Unit>>()
  private val effectJobs = ConcurrentHashMap<Int, Job>()
  private val debugStarted = AtomicBoolean(false)

  private var started = false
  private var isDraining = false
  private val opQueue = ArrayDeque<() -> Unit>()

  init {
    effectRuntime.subscriptionRuntime = subscriptionRuntime
  }

  fun sliceFlow(key: String): StateFlow<Any?> {
    val flow = sliceFlows.computeIfAbsent(key) {
      MutableStateFlow(_slices.value[key])
    }
    return flow.asStateFlow()
  }

  fun <T> sliceFlow(
    key: String,
    initial: T,
    decode: (JSONObject) -> T,
  ): StateFlow<T> {
    val current = (_slices.value[key] as? JSONObject)?.let(decode) ?: initial
    val typed = MutableStateFlow(current)
    val list = typedSliceUpdaters.computeIfAbsent(key) { CopyOnWriteArrayList() }
    list.add { obj -> typed.value = decode(obj) }
    return typed.asStateFlow()
  }

  fun startDebugServer(enabled: Boolean, port: Int = 9229) {
    if (!enabled || !debugStarted.compareAndSet(false, true)) return
    DebugServer.startIfEnabled(enabled = true, port = port) { line ->
      if (Looper.myLooper() == Looper.getMainLooper()) {
        handleDebugCommand(line)
      } else {
        var out = "{\"ok\":false,\"error\":\"main thread sync aborted\"}"
        val latch = CountDownLatch(1)
        mainHandler.post {
          out = handleDebugCommand(line)
          latch.countDown()
        }
        latch.await()
        out
      }
    }
  }

  fun updateAndroidEnvironment(context: Context, lifecycle: String = "active") {
    val metrics = context.resources.displayMetrics
    val night = (context.resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK) ==
      Configuration.UI_MODE_NIGHT_YES
    val widthDp = metrics.widthPixels.toDouble() / metrics.density.toDouble()
    val heightDp = metrics.heightPixels.toDouble() / metrics.density.toDouble()
    setEnvironment(
      JSONObject()
        .put("os", "android")
        .put("host", "compose")
        .put("viewport_width", widthDp)
        .put("viewport_height", heightDp)
        .put("scale", metrics.density.toDouble())
        .put("color_scheme", if (night) "dark" else "light")
        .put("lifecycle", lifecycle)
        .put("locale", Locale.getDefault().toLanguageTag()),
    )
  }

  private fun postMain(block: () -> Unit) {
    if (Looper.myLooper() == Looper.getMainLooper()) {
      enqueueAndDrain(block)
    } else {
      mainHandler.post { enqueueAndDrain(block) }
    }
  }

  private fun enqueueAndDrain(block: () -> Unit) {
    opQueue.addLast(block)
    drainQueue()
  }

  private fun drainQueue() {
    if (isDraining) return
    isDraining = true
    try {
      while (opQueue.isNotEmpty()) {
        val next = opQueue.removeFirst()
        next()
      }
    } finally {
      isDraining = false
    }
  }

  fun start() {
    postMain {
      if (started) return@postMain
      started = true
      NativeBridge.nativeSetup()
      applyStepJson(NativeBridge.nativeSnapshot())
    }
  }

  fun dispatch(event: JSONObject) {
    val json = event.toString()
    postMain {
      applyStepJson(NativeBridge.nativeDispatch(json))
    }
  }

  fun dispatchBatch(events: JSONArray) {
    val json = events.toString()
    postMain {
      applyStepJson(NativeBridge.nativeDispatch(json))
    }
  }

  fun setEnvironment(env: JSONObject) {
    val json = env.toString()
    postMain {
      applyStepJson(NativeBridge.nativeSetEnv(json))
    }
  }

  fun resolve(effectId: Int, result: JSONObject) {
    val json = result.toString()
    postMain {
      applyStepJson(NativeBridge.nativeResolve(effectId, json))
    }
  }

  fun handleDebugCommand(line: String): String {
    drainQueue()
    val response = NativeBridge.nativeDebug(line)
    val parsed = try {
      JSONObject(response)
    } catch (_: Throwable) {
      null
    }
    val stepObj = parsed?.optJSONObject("step")
    if (stepObj != null) {
      applyStep(stepObj)
    }
    return response
  }

  fun close() {
    effectJobs.values.forEach { it.cancel() }
    effectJobs.clear()
    subscriptionRuntime.stopAll()
    scope.cancel()
  }

  private fun applyStepJson(raw: String) {
    val step = try {
      JSONObject(raw)
    } catch (_: Throwable) {
      return
    }
    applyStep(step)
  }

  private fun applyStep(step: JSONObject) {
    if (!step.has("rev")) return
    val nextRev = step.optInt("rev", _rev.value)
    _rev.value = nextRev
    _pendingEffects.value = step.optInt("pending_effects", 0)
    if (step.has("active_subscriptions")) {
      _activeSubscriptions.value = step.optInt("active_subscriptions", _activeSubscriptions.value)
    }

    val cancelled = step.optJSONArray("cancelled_effects")
    if (cancelled != null) {
      for (i in 0 until cancelled.length()) {
        val effId = cancelled.optInt(i)
        effectJobs.remove(effId)?.cancel()
      }
    }

    val stepSlices = step.optJSONObject("slices")
    if (stepSlices != null && stepSlices.length() > 0) {
      val updated = _slices.value.toMutableMap()
      val keys = stepSlices.keys()
      while (keys.hasNext()) {
        val k = keys.next()
        if (stepSlices.isNull(k)) {
          updated.remove(k)
          sliceFlows[k]?.value = null
        } else {
          val v = stepSlices.get(k)
          updated[k] = v
          sliceFlows[k]?.value = v
          if (v is JSONObject) {
            typedSliceUpdaters[k]?.forEach { updater -> updater(v) }
          }
        }
      }
      _slices.value = updated
    }

    val changed = step.optBoolean("changed", false)
    val vmObj = step.optJSONObject("view_model")
    if (vmObj != null && (changed || nextRev <= 1)) {
      _viewModel.value = decodeViewModel(vmObj)
    }

    val subOps = step.optJSONArray("sub_ops")
    if (subOps != null && subOps.length() > 0) {
      subscriptionRuntime.apply(subOps) { subId, payload ->
        resolve(subId, payload)
      }
    }

    val effects = step.optJSONArray("effects")
    if (effects != null) {
      for (i in 0 until effects.length()) {
        val eff = effects.optJSONObject(i) ?: continue
        scheduleEffect(eff)
      }
    }
  }

  private fun scheduleEffect(eff: JSONObject) {
    val id = eff.optInt("id", -1)
    val kind = eff.optString("kind", "")
    val payload = eff.optJSONObject("payload") ?: JSONObject()
    val expectsResult = eff.optBoolean("expects_result", false)

    val job = scope.launch {
      try {
        val result = effectRuntime.run(kind, payload)
        effectJobs.remove(id)
        if (expectsResult) {
          resolve(id, result)
        }
      } catch (_: CancellationException) {
        effectJobs.remove(id)
      } catch (t: Throwable) {
        effectJobs.remove(id)
        if (expectsResult) {
          resolve(id, JSONObject().put("ok", false).put("error", t.message ?: t.toString()))
        }
      }
    }
    if (id >= 0) {
      effectJobs[id] = job
    }
  }
}
