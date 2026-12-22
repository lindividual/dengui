package ai.dengui.android

import android.content.Context
import android.content.res.Configuration
import android.os.Handler
import android.os.Looper
import android.util.Log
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
import java.lang.ref.ReferenceQueue
import java.lang.ref.WeakReference
import java.util.Locale
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.CopyOnWriteArrayList
import java.util.concurrent.CountDownLatch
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
) : DengRowProvider {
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
    resolve(effectId, result as Any?)
  }

  fun resolve(effectId: Int, result: Any?) {
    val json = serializeJsonValue(result)
    postMain {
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
    effectJobs.values.forEach { it.cancel() }
    effectJobs.clear()
    sliceFlows.clear()
    reapRawFlows()
    typedSliceUpdaters.clear()
    subscriptionRuntime.stopAll()
    scope.cancel()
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

private fun compactTextToJsonValue(raw: Any?): Any? = when (raw) {
  is String -> JSONObject().put("kind", "literal").put("text", raw)
  else -> raw
}

private fun compactOptTextToJsonValue(raw: Any?): Any =
  if (raw == null || raw === JSONObject.NULL) JSONObject.NULL else compactTextToJsonValue(raw)!!

private fun shallowCopyJsonObject(obj: JSONObject): JSONObject {
  val copy = JSONObject()
  val keys = obj.keys()
  while (keys.hasNext()) {
    val k = keys.next()
    copy.put(k, obj.get(k))
  }
  return copy
}

private fun itemMatchesValuesPatch(item: JSONObject, values: JSONObject): Boolean {
  val id = item.optString("id", "")
  if (id.isEmpty()) return false
  return when (item.optString("kind", "")) {
    "row" -> values.has(id) || values.has("$id.\$subtitle") || values.has("$id.\$value")
    "slider" -> values.has(id) || values.has("$id.\$label")
    "text_field", "text_area" -> values.has(id) || values.has("$id.\$error")
    "search_picker", "date_picker", "toggle" -> values.has(id)
    "progress" -> values.optJSONObject(id) != null
    else -> false
  }
}

private fun patchSingleItemCow(item: JSONObject, values: JSONObject): JSONObject {
  val id = item.optString("id", "")
  val copy = shallowCopyJsonObject(item)
  when (copy.optString("kind", "")) {
    "row" -> {
      if (values.has(id)) copy.put("title", compactTextToJsonValue(values.get(id)))
      if (values.has("$id.\$subtitle")) copy.put("subtitle", compactOptTextToJsonValue(values.get("$id.\$subtitle")))
      if (values.has("$id.\$value")) copy.put("value", compactOptTextToJsonValue(values.get("$id.\$value")))
    }
    "slider" -> {
      if (values.has(id)) copy.put("value", values.get(id))
      if (values.has("$id.\$label")) copy.put("label", compactOptTextToJsonValue(values.get("$id.\$label")))
    }
    "text_field", "text_area" -> {
      if (values.has(id)) copy.put("value", values.get(id))
      if (values.has("$id.\$error")) copy.put("error", compactOptTextToJsonValue(values.get("$id.\$error")))
    }
    "search_picker" -> {
      if (values.has(id)) copy.put("selected", values.get(id))
    }
    "date_picker" -> {
      if (values.has(id)) copy.put("value", values.get(id))
    }
    "toggle" -> {
      if (values.has(id)) copy.put("checked", values.get(id))
    }
    "progress" -> {
      val p = values.optJSONObject(id)
      if (p != null) {
        if (p.has("completed")) copy.put("completed", p.get("completed"))
        if (p.has("label")) copy.put("label", compactTextToJsonValue(p.get("label")))
      }
    }
  }
  return copy
}

// Structural copy-on-write: only clone sections and items touched by `values`,
// avoiding full-screen JSONObject.toString() re-serialization and re-parsing.
private fun patchJsonSectionArrayCow(sections: JSONArray?, values: JSONObject): JSONArray? {
  if (sections == null) return null
  var copiedSections: JSONArray? = null
  for (sIdx in 0 until sections.length()) {
    val sec = sections.getJSONObject(sIdx)
    val items = sec.optJSONArray("items")
    if (items == null) {
      copiedSections?.put(sec)
      continue
    }
    var copiedItems: JSONArray? = null
    for (iIdx in 0 until items.length()) {
      val item = items.getJSONObject(iIdx)
      if (itemMatchesValuesPatch(item, values)) {
        if (copiedItems == null) {
          copiedItems = JSONArray()
          for (j in 0 until iIdx) copiedItems.put(items.get(j))
        }
        copiedItems.put(patchSingleItemCow(item, values))
      } else if (copiedItems != null) {
        copiedItems.put(item)
      }
    }
    if (copiedItems != null) {
      if (copiedSections == null) {
        copiedSections = JSONArray()
        for (j in 0 until sIdx) copiedSections.put(sections.get(j))
      }
      val secCopy = shallowCopyJsonObject(sec)
      secCopy.put("items", copiedItems)
      copiedSections.put(secCopy)
    } else if (copiedSections != null) {
      copiedSections.put(sec)
    }
  }
  return copiedSections
}

internal fun applyValuesPatchJson(prev: JSONObject, values: JSONObject): JSONObject {
  val next = shallowCopyJsonObject(prev)
  if (values.has("\$title")) {
    next.put("title", compactTextToJsonValue(values.get("\$title")))
  }
  patchJsonSectionArrayCow(next.optJSONArray("sections"), values)?.let {
    next.put("sections", it)
  }
  val sheets = next.optJSONArray("sheets")
  if (sheets != null) {
    var copiedSheets: JSONArray? = null
    for (i in 0 until sheets.length()) {
      val sheet = sheets.getJSONObject(i)
      val patchedSheetSections = patchJsonSectionArrayCow(sheet.optJSONArray("sections"), values)
      if (patchedSheetSections != null) {
        if (copiedSheets == null) {
          copiedSheets = JSONArray()
          for (j in 0 until i) copiedSheets.put(sheets.get(j))
        }
        val sheetCopy = shallowCopyJsonObject(sheet)
        sheetCopy.put("sections", patchedSheetSections)
        copiedSheets.put(sheetCopy)
      } else if (copiedSheets != null) {
        copiedSheets.put(sheet)
      }
    }
    if (copiedSheets != null) {
      next.put("sheets", copiedSheets)
    }
  }
  return next
}
