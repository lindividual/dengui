package ai.dengui.android

import android.content.Context
import android.content.res.Configuration
import android.os.Handler
import android.os.Looper
import android.util.Log
import android.view.Choreographer
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.asCoroutineDispatcher
import kotlinx.coroutines.cancel
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject
import java.lang.ref.ReferenceQueue
import java.lang.ref.WeakReference
import java.util.Locale
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.CopyOnWriteArrayList
import java.util.concurrent.CountDownLatch
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicBoolean

internal fun serializeJsonValue(value: Any?): String = when (value) {
  null, JSONObject.NULL -> "null"
  is JSONObject -> value.toString()
  is JSONArray -> value.toString()
  is String -> JSONObject.quote(value)
  is Boolean -> value.toString()
  is Int, is Long -> value.toString()
  is Double -> if (value.isFinite()) value.toString() else "null"
  is Float -> if (value.isFinite()) value.toString() else "null"
  is Number -> value.toString()
  else -> JSONObject.quote(value.toString())
}

/**
 * Coalesces high-frequency events (sliders, gestures, scroll sync) into at most
 * one batch per frame. Entries with the same non-null [key] replace the prior entry
 * at the tail (last-wins), preserving causal order of last writes across keys.
 */
class DengFrameCoalescer<T>(
  private val scheduleFrame: (callback: () -> Unit) -> () -> Unit = { callback ->
    val cancelled = AtomicBoolean(false)
    val choreo = runCatching { Choreographer.getInstance() }.getOrNull()
    if (choreo != null) {
      val frameCallback = Choreographer.FrameCallback {
        if (!cancelled.get()) callback()
      }
      choreo.postFrameCallback(frameCallback)
      val cancel: () -> Unit = {
        cancelled.set(true)
        choreo.removeFrameCallback(frameCallback)
      }
      cancel
    } else {
      val handler = Handler(Looper.getMainLooper())
      val runnable = Runnable {
        if (!cancelled.get()) callback()
      }
      handler.postDelayed(runnable, 16L)
      val cancel: () -> Unit = {
        cancelled.set(true)
        handler.removeCallbacks(runnable)
      }
      cancel
    }
  },
  private val onFlush: (List<T>) -> Unit,
) {
  private data class Entry<T>(val key: String?, val payload: T)

  private val queue = ArrayList<Entry<T>>()
  private var cancelPending: (() -> Unit)? = null

  val pendingCount: Int get() = queue.size

  fun enqueue(payload: T, key: String? = null) {
    if (key != null) {
      queue.removeAll { it.key == key }
    }
    queue.add(Entry(key, payload))
    if (cancelPending == null) {
      cancelPending = scheduleFrame { flush() }
    }
  }

  fun flush() {
    val cancel = cancelPending
    cancelPending = null
    cancel?.invoke()
    if (queue.isEmpty()) return
    val batch = queue.map { it.payload }
    queue.clear()
    onFlush(batch)
  }

  fun cancel() {
    val cancel = cancelPending
    cancelPending = null
    cancel?.invoke()
    queue.clear()
  }
}

/** Source for a semantic list. Publish a new count/generation descriptor
 * whenever the displayed items, their actions or availability change. */
interface DengRowProvider {
  fun sliceFlow(key: String): StateFlow<Any?>
  fun readRows(key: String, offset: Int, limit: Int, generation: Int): JSONObject
}

class DengCore<VM>(
  initial: VM,
  private val decodeViewModel: (JSONObject) -> VM,
  val effectRuntime: EffectRuntime,
  val subscriptionRuntime: SubscriptionRuntime = SubscriptionRuntime(effectRuntime.appContext),
  private val debugDiagnostics: Boolean = false,
  private val logDecodeError: (String, Throwable) -> Unit = { msg, err ->
    Log.e("DengCore", msg, err)
  },
  val offMainThread: Boolean = false,
  coreDispatcher: CoroutineDispatcher? = null,
  private val mainDispatcher: CoroutineDispatcher = Dispatchers.Main.immediate,
) : DengRowProvider {
  private val scope = CoroutineScope(SupervisorJob() + mainDispatcher)
  private val mainHandler = Handler(Looper.getMainLooper())

  private val ownedCoreExecutor: ExecutorService? =
    if (offMainThread && coreDispatcher == null) {
      Executors.newSingleThreadExecutor { runnable ->
        Thread(runnable, "DengCore-Worker").apply { isDaemon = true }
      }
    } else {
      null
    }
  private val resolvedCoreDispatcher: CoroutineDispatcher? =
    if (offMainThread) coreDispatcher ?: ownedCoreExecutor!!.asCoroutineDispatcher() else null
  private val coreChannel: Channel<suspend () -> Unit>? =
    if (offMainThread) Channel(Channel.UNLIMITED) else null
  private val pendingCoreOps = MutableStateFlow(0)

  init {
    val ch = coreChannel
    val disp = resolvedCoreDispatcher
    if (ch != null && disp != null) {
      scope.launch(disp) {
        for (task in ch) {
          try {
            task()
          } finally {
            pendingCoreOps.update { current -> (current - 1).coerceAtLeast(0) }
          }
        }
      }
    }
  }

  /** Suspends until all queued off-main-thread Core operations and their main-thread commits finish. */
  suspend fun awaitCoreIdle() {
    if (!offMainThread) return
    pendingCoreOps.first { it == 0 }
  }

  private sealed interface CoreStepOutcome {
    data class DecodedBinary(val frame: DengDgw2StepFrame) : CoreStepOutcome
    data class BinaryDecodeFailure(val byteCount: Int, val error: Throwable) : CoreStepOutcome
    data class JsonString(val raw: String) : CoreStepOutcome
    data object None : CoreStepOutcome
  }

  private fun runCoreStepOffMain(scheduleEffects: Boolean = true, work: () -> CoreStepOutcome) {
    val ch = coreChannel ?: return
    pendingCoreOps.update { it + 1 }
    val sent = ch.trySend {
      val outcome = work()
      withContext(mainDispatcher) {
        when (outcome) {
          is CoreStepOutcome.DecodedBinary -> applyDecodedBinaryStep(outcome.frame, scheduleEffects)
          is CoreStepOutcome.BinaryDecodeFailure ->
            recordDecodeError("dgw2_step", "DGW2(${outcome.byteCount} bytes)", outcome.error)
          is CoreStepOutcome.JsonString -> applyStepJson(outcome.raw)
          CoreStepOutcome.None -> Unit
        }
      }
    }
    if (!sent.isSuccess) {
      pendingCoreOps.update { current -> (current - 1).coerceAtLeast(0) }
    }
  }

  /** Test hook: runs a binary step producer + DGW2 decode on the serial core dispatcher and commits on main. */
  internal fun submitOffMainBinaryFrame(scheduleEffects: Boolean = true, produce: () -> ByteArray?) {
    if (offMainThread) {
      runCoreStepOffMain(scheduleEffects = scheduleEffects) {
        val bytes = produce() ?: return@runCoreStepOffMain CoreStepOutcome.None
        try {
          CoreStepOutcome.DecodedBinary(DengBinaryWire.decodeStep(bytes))
        } catch (t: Throwable) {
          CoreStepOutcome.BinaryDecodeFailure(bytes.size, t)
        }
      }
    } else {
      val bytes = produce() ?: return
      applyBinaryStep(bytes, scheduleEffects)
    }
  }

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
  @Volatile private var delivering: Map<String, Any?>? = null

  private val _lastDecodeError = MutableStateFlow<String?>(null)
  val lastDecodeError: StateFlow<String?> = _lastDecodeError.asStateFlow()
  /** Only for synthetic fixtures. View models and effects can include private data. */
  @Volatile var includeDecodePayloads: Boolean = false

  private val isDebugDiagnosticsEnabled: Boolean
    get() = debugDiagnostics || BuildConfig.DEBUG || effectRuntime.isAppDebuggable()

  private class SliceObserver<T>(
    typed: MutableStateFlow<T>,
    private val initial: T,
    private val key: String,
    private val decode: (JSONObject) -> T,
    private val onError: (String, Any?, Throwable) -> Unit,
  ) {
    private val typedRef = WeakReference(typed)

    val isAlive: Boolean
      get() = typedRef.get() != null

    fun onSlice(obj: JSONObject?): Boolean {
      val target = typedRef.get() ?: return false
      try {
        target.value = if (obj == null) initial else decode(obj)
      } catch (t: Throwable) {
        onError("slice observer '$key'", obj, t)
      }
      return true
    }
  }

  // A returned StateFlow (or a running collect) owns the mutable source.
  // A screen that goes away must not leave a permanent entry for its key.
  private class RawFlow(
    val key: String,
    flow: MutableStateFlow<Any?>,
    queue: ReferenceQueue<MutableStateFlow<Any?>>,
  ) : WeakReference<MutableStateFlow<Any?>>(flow, queue)

  private val releasedFlows = ReferenceQueue<MutableStateFlow<Any?>>()
  private val sliceFlows = ConcurrentHashMap<String, RawFlow>()
  private val typedSliceUpdaters = ConcurrentHashMap<String, CopyOnWriteArrayList<SliceObserver<*>>>()
  private val effectJobs = ConcurrentHashMap<Int, Job>()
  private val debugStarted = AtomicBoolean(false)

  private var started = false
  private var isDraining = false
  private val opQueue = ArrayDeque<() -> Unit>()

  init {
    effectRuntime.subscriptionRuntime = subscriptionRuntime
  }

  private fun recordDecodeError(
    contextLabel: String,
    payload: Any?,
    error: Throwable,
  ) {
    if (!isDebugDiagnosticsEnabled) return
    if (!includeDecodePayloads) {
      // Exception messages and causes may also contain source text.
      val category = error::class.java.simpleName
      val summary = "[DengCore] $contextLabel decode failed: $category"
      _lastDecodeError.value = summary
      logDecodeError(summary, IllegalArgumentException(category))
      return
    }
    val snippet = payload.toString().replace('\n', ' ').take(240)
    val detail = error.message ?: error::class.java.simpleName
    val formatted = "[DengCore] $contextLabel decode failed: $detail | snippet: $snippet"
    _lastDecodeError.value = formatted
    logDecodeError(formatted, error)
  }

  private fun pruneDeadObservers(list: CopyOnWriteArrayList<SliceObserver<*>>) {
    if (list.any { !it.isAlive }) {
      list.removeIf { !it.isAlive }
    }
  }

  internal fun activeTypedSliceObserverCount(key: String): Int {
    val list = typedSliceUpdaters[key] ?: return 0
    pruneDeadObservers(list)
    return list.size
  }

  private fun reapRawFlows() {
    while (true) {
      val ref = releasedFlows.poll() as? RawFlow ?: return
      // An old reference may be queued after the key has been reopened.
      sliceFlows.remove(ref.key, ref)
    }
  }

  internal fun rawSliceFlowCount(): Int {
    reapRawFlows()
    return sliceFlows.size
  }

  // An immediate collector can subscribe inside another collector's callback.
  // It may have missed this step's observer list, while the aggregate snapshot
  // is published only after delivery. An explicit null is a deletion.
  private fun currentSlice(key: String): Any? = (delivering ?: _slices.value)[key]

  override fun sliceFlow(key: String): StateFlow<Any?> {
    reapRawFlows()
    while (true) {
      val ref = sliceFlows[key]
      ref?.get()?.let { return it.asStateFlow() }
      val flow = MutableStateFlow(currentSlice(key))
      val next = RawFlow(key, flow, releasedFlows)
      val installed = if (ref == null) {
        sliceFlows.putIfAbsent(key, next) == null
      } else {
        sliceFlows.replace(key, ref, next)
      }
      if (installed) return flow.asStateFlow()
    }
  }

  fun <T> sliceFlow(
    key: String,
    initial: T,
    decode: (JSONObject) -> T,
  ): StateFlow<T> {
    val current = (currentSlice(key) as? JSONObject)?.let { obj ->
      try {
        decode(obj)
      } catch (t: Throwable) {
        recordDecodeError("slice '$key'", obj, t)
        null
      }
    } ?: initial
    val typed = MutableStateFlow(current)
    val observer = SliceObserver(
      typed = typed,
      initial = initial,
      key = key,
      decode = decode,
      onError = ::recordDecodeError,
    )
    val list = typedSliceUpdaters.computeIfAbsent(key) { CopyOnWriteArrayList() }
    pruneDeadObservers(list)
    list.add(observer)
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
        .put("font_scale", context.resources.configuration.fontScale.toDouble())
        .put("now_ms", System.currentTimeMillis().toDouble())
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

  private val useBinaryWire: Boolean by lazy {
    try {
      NativeBridge.nativeSupportsBinary()
    } catch (_: UnsatisfiedLinkError) {
      false
    }
  }

  fun start() {
    if (offMainThread) {
      if (started) return
      started = true
      runCoreStepOffMain {
        NativeBridge.nativeSetup()
        if (useBinaryWire) {
          NativeBridge.nativeSnapshotBin()?.let { frame ->
            return@runCoreStepOffMain try {
              CoreStepOutcome.DecodedBinary(DengBinaryWire.decodeStep(frame))
            } catch (t: Throwable) {
              CoreStepOutcome.BinaryDecodeFailure(frame.size, t)
            }
          }
        }
        CoreStepOutcome.JsonString(NativeBridge.nativeSnapshot())
      }
      return
    }
    postMain {
      if (started) return@postMain
      started = true
      NativeBridge.nativeSetup()
      if (useBinaryWire) {
        NativeBridge.nativeSnapshotBin()?.let { frame ->
          applyBinaryStep(frame)
          return@postMain
        }
      }
      applyStepJson(NativeBridge.nativeSnapshot())
    }
  }

  private var isFlushingCoalesced = false
  private val coalescer = DengFrameCoalescer<JSONObject>(
    scheduleFrame = { callback ->
      val cancelled = AtomicBoolean(false)
      val choreo = runCatching { Choreographer.getInstance() }.getOrNull()
      if (choreo != null) {
        val frameCallback = Choreographer.FrameCallback {
          if (!cancelled.get()) callback()
        }
        choreo.postFrameCallback(frameCallback)
        return@DengFrameCoalescer {
          cancelled.set(true)
          choreo.removeFrameCallback(frameCallback)
        }
      } else {
        val runnable = Runnable {
          if (!cancelled.get()) callback()
        }
        mainHandler.postDelayed(runnable, 16L)
        return@DengFrameCoalescer {
          cancelled.set(true)
          mainHandler.removeCallbacks(runnable)
        }
      }
    },
    onFlush = { batch ->
      isFlushingCoalesced = true
      try {
        if (batch.size == 1) {
          dispatch(batch[0])
        } else {
          val arr = JSONArray()
          batch.forEach { arr.put(it) }
          dispatchBatch(arr)
        }
      } finally {
        isFlushingCoalesced = false
      }
    },
  )

  fun dispatch(event: JSONObject) {
    if (!isFlushingCoalesced) coalescer.flush()
    val json = event.toString()
    if (offMainThread) {
      runCoreStepOffMain {
        if (useBinaryWire) {
          NativeBridge.nativeDispatchBin(json.toByteArray(Charsets.UTF_8))?.let { frame ->
            return@runCoreStepOffMain try {
              CoreStepOutcome.DecodedBinary(DengBinaryWire.decodeStep(frame))
            } catch (t: Throwable) {
              CoreStepOutcome.BinaryDecodeFailure(frame.size, t)
            }
          }
        }
        CoreStepOutcome.JsonString(NativeBridge.nativeDispatch(json))
      }
      return
    }
    postMain {
      if (useBinaryWire) {
        NativeBridge.nativeDispatchBin(json.toByteArray(Charsets.UTF_8))?.let { frame ->
          applyBinaryStep(frame)
          return@postMain
        }
      }
      applyStepJson(NativeBridge.nativeDispatch(json))
    }
  }

  fun dispatchCoalesced(event: JSONObject, key: String? = null) {
    if (event.has("\$dengui_row")) {
      flushCoalesced()
      dispatch(event)
      return
    }
    postMain {
      coalescer.enqueue(event, key)
    }
  }

  fun flushCoalesced() {
    postMain {
      coalescer.flush()
    }
  }

  fun dispatchBatch(events: JSONArray) {
    if (!isFlushingCoalesced) coalescer.flush()
    val json = events.toString()
    if (offMainThread) {
      runCoreStepOffMain {
        if (useBinaryWire) {
          NativeBridge.nativeDispatchBin(json.toByteArray(Charsets.UTF_8))?.let { frame ->
            return@runCoreStepOffMain try {
              CoreStepOutcome.DecodedBinary(DengBinaryWire.decodeStep(frame))
            } catch (t: Throwable) {
              CoreStepOutcome.BinaryDecodeFailure(frame.size, t)
            }
          }
        }
        CoreStepOutcome.JsonString(NativeBridge.nativeDispatch(json))
      }
      return
    }
    postMain {
      if (useBinaryWire) {
        NativeBridge.nativeDispatchBin(json.toByteArray(Charsets.UTF_8))?.let { frame ->
          applyBinaryStep(frame)
          return@postMain
        }
      }
      applyStepJson(NativeBridge.nativeDispatch(json))
    }
  }

  fun setEnvironment(env: JSONObject) {
    if (!isFlushingCoalesced) coalescer.flush()
    val json = env.toString()
    if (offMainThread) {
      runCoreStepOffMain {
        if (useBinaryWire) {
          NativeBridge.nativeSetEnvBin(json.toByteArray(Charsets.UTF_8))?.let { frame ->
            return@runCoreStepOffMain try {
              CoreStepOutcome.DecodedBinary(DengBinaryWire.decodeStep(frame))
            } catch (t: Throwable) {
              CoreStepOutcome.BinaryDecodeFailure(frame.size, t)
            }
          }
        }
        CoreStepOutcome.JsonString(NativeBridge.nativeSetEnv(json))
      }
      return
    }
    postMain {
      if (useBinaryWire) {
        NativeBridge.nativeSetEnvBin(json.toByteArray(Charsets.UTF_8))?.let { frame ->
          applyBinaryStep(frame)
          return@postMain
        }
      }
      applyStepJson(NativeBridge.nativeSetEnv(json))
    }
  }

  fun resolve(effectId: Int, result: JSONObject) {
    resolve(effectId, result as Any?)
  }

  fun resolve(effectId: Int, result: Any?) {
    val json = serializeJsonValue(result)
    if (offMainThread) {
      runCoreStepOffMain {
        if (useBinaryWire) {
          NativeBridge.nativeResolveBin(effectId, json.toByteArray(Charsets.UTF_8))?.let { frame ->
            return@runCoreStepOffMain try {
              CoreStepOutcome.DecodedBinary(DengBinaryWire.decodeStep(frame))
            } catch (t: Throwable) {
              CoreStepOutcome.BinaryDecodeFailure(frame.size, t)
            }
          }
        }
        CoreStepOutcome.JsonString(NativeBridge.nativeResolve(effectId, json))
      }
      return
    }
    postMain {
      if (useBinaryWire) {
        NativeBridge.nativeResolveBin(effectId, json.toByteArray(Charsets.UTF_8))?.let { frame ->
          applyBinaryStep(frame)
          return@postMain
        }
      }
      applyStepJson(NativeBridge.nativeResolve(effectId, json))
    }
  }

  // Read-only, synchronous query. Never drain the event queue during composition.
  override fun readRows(key: String, offset: Int, limit: Int, generation: Int): JSONObject {
    require(offset >= 0 && limit in 1..100 && generation > 0)
    val request = JSONObject().put("cmd", "slice_page").put("key", key)
      .put("generation", generation).put("offset", offset).put("limit", limit)
    if (BuildConfig.DEBUG && Log.isLoggable("DengRows", Log.DEBUG)) {
      Log.d("DengRows", "offset=$offset limit=$limit generation=$generation")
    }
    return JSONObject(NativeBridge.nativeDebug(request.toString()))
  }

  fun handleDebugCommand(line: String): String {
    drainQueue()
    val response = NativeBridge.nativeDebug(line)
    val parsed = try {
      JSONObject(response)
    } catch (t: Throwable) {
      recordDecodeError("debug_response", response, t)
      null
    }
    val stepObj = parsed?.optJSONObject("step")
    if (stepObj != null) {
      applyStep(stepObj)
    }
    return response
  }

  fun close() {
    coalescer.cancel()
    coreChannel?.close()
    effectJobs.values.forEach { it.cancel() }
    effectJobs.clear()
    sliceFlows.clear()
    reapRawFlows()
    typedSliceUpdaters.clear()
    subscriptionRuntime.stopAll()
    scope.cancel()
    ownedCoreExecutor?.shutdownNow()
  }

  internal fun applyStepJson(raw: String) {
    val step = try {
      JSONObject(raw)
    } catch (t: Throwable) {
      recordDecodeError("step", raw, t)
      return
    }
    applyStep(step)
  }

  private class BinaryScreenObserver(
    val onScreen: (DengUiScreen) -> Unit,
    val onPatch: (DengBinaryValuesPatch) -> Unit,
    val onClear: () -> Unit,
  )

  private val binaryScreenListeners = LinkedHashMap<String, MutableList<BinaryScreenObserver>>()
  private val lastBinaryScreens = LinkedHashMap<String, DengUiScreen>()

  internal fun observeScreenBinary(
    key: String,
    onScreen: (DengUiScreen) -> Unit,
    onPatch: (DengBinaryValuesPatch) -> Unit,
    onClear: () -> Unit,
  ): () -> Unit {
    val obs = BinaryScreenObserver(onScreen, onPatch, onClear)
    binaryScreenListeners.getOrPut(key) { mutableListOf() }.add(obs)
    lastBinaryScreens[key]?.let(onScreen)
    return {
      binaryScreenListeners[key]?.remove(obs)
      if (binaryScreenListeners[key]?.isEmpty() == true) {
        binaryScreenListeners.remove(key)
      }
    }
  }

  /** Zero-JSON `DGW2` binary step path (bypasses `JSONTokener` & `JSONObject`). */
  internal fun applyBinaryStep(frame: ByteArray, scheduleEffects: Boolean = true) {
    val decoded = try {
      DengBinaryWire.decodeStep(frame)
    } catch (t: Throwable) {
      recordDecodeError("dgw2_step", "DGW2(${frame.size} bytes)", t)
      return
    }
    applyDecodedBinaryStep(decoded, scheduleEffects)
  }

  /** Commits a pre-decoded `DengDgw2StepFrame` on the main thread. */
  internal fun applyDecodedBinaryStep(decoded: DengDgw2StepFrame, scheduleEffects: Boolean = true) {
    if (!decoded.ok) {
      recordDecodeError("dgw2_step", decoded.error ?: "unknown DGW2 error", IllegalStateException(decoded.error ?: "DGW2 error"))
      return
    }
    _rev.value = decoded.rev
    _pendingEffects.value = decoded.pendingEffects
    _activeSubscriptions.value = decoded.activeSubscriptions
    for (effId in decoded.cancelledEffects) {
      effectJobs.remove(effId)?.cancel()
    }
    for (entry in decoded.slices) {
      when (entry) {
        is DengDgw2SliceEntry.Screen -> {
          lastBinaryScreens[entry.key] = entry.screen
          binaryScreenListeners[entry.key]?.toList()?.forEach { it.onScreen(entry.screen) }
        }
        is DengDgw2SliceEntry.Patch -> {
          lastBinaryScreens[entry.key]?.let { prev ->
            lastBinaryScreens[entry.key] = prev.applyBinaryPatch(entry.patch)
          }
          binaryScreenListeners[entry.key]?.toList()?.forEach { it.onPatch(entry.patch) }
        }
        is DengDgw2SliceEntry.Value -> {
          val updated = _slices.value.toMutableMap()
          if (entry.value == null || entry.value === JSONObject.NULL) {
            updated.remove(entry.key)
            lastBinaryScreens.remove(entry.key)
            binaryScreenListeners[entry.key]?.toList()?.forEach { it.onClear() }
          } else {
            updated[entry.key] = entry.value
          }
          _slices.value = updated
          sliceFlows[entry.key]?.get()?.value = entry.value.takeUnless { it === JSONObject.NULL }
        }
      }
    }
    val vmObj = decoded.viewModel as? JSONObject
    if (vmObj != null && (decoded.changed || decoded.rev <= 1)) {
      try {
        _viewModel.value = decodeViewModel(vmObj)
      } catch (t: Throwable) {
        recordDecodeError("view_model", vmObj, t)
      }
    }
    if (decoded.subOps.isNotEmpty()) {
      val subOpsArr = JSONArray()
      decoded.subOps.forEach { subOpsArr.put(it) }
      subscriptionRuntime.apply(subOpsArr) { subId, payload ->
        resolve(subId, payload)
      }
    }
    if (scheduleEffects) {
      for (eff in decoded.effects) {
        if (eff is JSONObject) scheduleEffect(eff)
      }
    }
  }

  /**
   * Decode a `DGW2` `RowPageReply` (or `ErrorReply`) frame into
   * the `JSONObject` shape expected by `DengRowCache`.
   */
  internal fun decodeBinaryRowPage(frame: ByteArray): JSONObject =
    DengBinaryWire.rowPageToJson(DengBinaryWire.decodeRowPage(frame))

  private fun mergeSlices(stepSlices: JSONObject): Map<String, Any?> {
    val updated = _slices.value.toMutableMap()
    val keys = stepSlices.keys()
    while (keys.hasNext()) {
      val k = keys.next()
      val rawValue = if (stepSlices.isNull(k)) null else stepSlices.get(k)
      val rawObj = rawValue as? JSONObject
      if (rawValue == null) {
        updated.remove(k)
      } else if (rawObj != null && isValuesPatchJson(rawObj) && updated[k] is JSONObject) {
        updated[k] = applyValuesPatchJson(updated[k] as JSONObject, rawObj.getJSONObject("\$values"))
      } else {
        updated[k] = rawValue
      }
    }
    return updated
  }

  private fun publishSlices(stepSlices: JSONObject, updated: Map<String, Any?>) {
    if (sliceFlows.isNotEmpty()) reapRawFlows()
    for (k in stepSlices.keys()) {
      val storedValue = updated[k]
      sliceFlows[k]?.get()?.value = storedValue
      rawSliceListeners[k]?.toList()?.forEach { listener ->
        listener(stepSlices.optJSONObject(k))
      }
      if (storedValue == null || storedValue is JSONObject) {
        typedSliceUpdaters[k]?.let { list ->
          var hasDead = false
          for (observer in list) {
            if (!observer.onSlice(storedValue as? JSONObject)) hasDead = true
          }
          if (hasDead) pruneDeadObservers(list)
        }
      }
    }
    _slices.value = updated
  }

  private val rawSliceListeners = LinkedHashMap<String, MutableList<(JSONObject?) -> Unit>>()

  internal fun observeRawSlice(key: String, listener: (JSONObject?) -> Unit): () -> Unit {
    val list = rawSliceListeners.getOrPut(key) { mutableListOf() }
    list.add(listener)
    (currentSlice(key) as? JSONObject)?.let(listener)
    return {
      rawSliceListeners[key]?.remove(listener)
      if (rawSliceListeners[key]?.isEmpty() == true) {
        rawSliceListeners.remove(key)
      }
    }
  }

  private fun publishRevision(step: JSONObject, nextRev: Int) {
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
  }

  private fun applyStep(step: JSONObject) {
    if (!step.has("rev")) return
    val nextRev = step.optInt("rev", _rev.value)
    val stepSlices = step.optJSONObject("slices")?.takeIf { it.length() > 0 }
    val previous = delivering
    val updated = stepSlices?.let(::mergeSlices)
    delivering = updated
    try {
      publishRevision(step, nextRev)
      if (updated != null) publishSlices(stepSlices, updated)
    } finally {
      delivering = previous
    }

    val changed = step.optBoolean("changed", false)
    val vmObj = step.optJSONObject("view_model")
    if (vmObj != null && (changed || nextRev <= 1)) {
      try {
        _viewModel.value = decodeViewModel(vmObj)
      } catch (t: Throwable) {
        recordDecodeError("view_model", vmObj, t)
      }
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
        if (expectsResult) {
          resolve(id, result)
        }
      } catch (_: CancellationException) {
        // A cancelled request has no callback.
      } catch (t: Throwable) {
        if (expectsResult) {
          resolve(id, JSONObject().put("ok", false).put("error", t.message ?: t.toString()))
        }
      }
    }
    // Main.immediate may finish an effect before launch returns. Also cover
    // cancellation before the job body starts and reuse of an old request id.
    if (id >= 0 && !job.isCompleted) {
      effectJobs[id] = job
      job.invokeOnCompletion { effectJobs.remove(id, job) }
    }
  }
}

internal fun isValuesPatchJson(obj: JSONObject): Boolean =
  obj.length() == 1 && obj.optJSONObject("\$values") != null

internal fun applyValuesPatchJson(prev: JSONObject, values: JSONObject): JSONObject =
  DengSemanticProtocol.applyValuesPatchJson(prev, values)
