package ai.dengui.android

import android.content.ContextWrapper
import android.content.SharedPreferences
import android.content.pm.ApplicationInfo
import kotlinx.coroutines.CoroutineStart
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.launch
import kotlinx.coroutines.runBlocking
import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertSame
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File
import java.lang.ref.WeakReference
import java.util.concurrent.atomic.AtomicInteger

private class SliceFlowTestPrefs : SharedPreferences {
  override fun getAll(): MutableMap<String, *> = mutableMapOf<String, Any?>()
  override fun getString(key: String?, defValue: String?): String? = defValue
  override fun getStringSet(key: String?, defValues: MutableSet<String>?): MutableSet<String>? = defValues
  override fun getInt(key: String?, defValue: Int): Int = defValue
  override fun getLong(key: String?, defValue: Long): Long = defValue
  override fun getFloat(key: String?, defValue: Float): Float = defValue
  override fun getBoolean(key: String?, defValue: Boolean): Boolean = defValue
  override fun contains(key: String?): Boolean = false
  override fun registerOnSharedPreferenceChangeListener(listener: SharedPreferences.OnSharedPreferenceChangeListener?) {}
  override fun unregisterOnSharedPreferenceChangeListener(listener: SharedPreferences.OnSharedPreferenceChangeListener?) {}
  override fun edit(): SharedPreferences.Editor = object : SharedPreferences.Editor {
    override fun putString(key: String?, value: String?) = this
    override fun putStringSet(key: String?, values: MutableSet<String>?) = this
    override fun putInt(key: String?, value: Int) = this
    override fun putLong(key: String?, value: Long) = this
    override fun putFloat(key: String?, value: Float) = this
    override fun putBoolean(key: String?, value: Boolean) = this
    override fun remove(key: String?) = this
    override fun clear() = this
    override fun commit(): Boolean = true
    override fun apply() {}
  }
}

private class SliceFlowTestContext : ContextWrapper(null) {
  private val prefs = SliceFlowTestPrefs()
  val cookieReads = AtomicInteger()
  val storageReads = AtomicInteger()
  val dbPaths = AtomicInteger()
  val connectivityReads = AtomicInteger()
  override fun getSystemService(name: String): Any? {
    if (name == CONNECTIVITY_SERVICE) {
      connectivityReads.incrementAndGet()
      throw SecurityException("network permission absent")
    }
    return null
  }
  override fun getApplicationContext() = this
  override fun getSharedPreferences(name: String?, mode: Int): SharedPreferences {
    if (name?.endsWith("_cookies") == true) cookieReads.incrementAndGet()
    else storageReads.incrementAndGet()
    return prefs
  }
  override fun getDatabasePath(name: String?): File {
    dbPaths.incrementAndGet()
    return File(System.getProperty("java.io.tmpdir"), name ?: "slice.sqlite")
  }
  override fun getApplicationInfo(): ApplicationInfo = ApplicationInfo()
}

class DengCoreSliceFlowTest {
  @Test fun defaultNetworkSubscriptionUsesApplicationOnlyOnDemand() {
    val context = SliceFlowTestContext()
    val core = DengCore("initial", { "initial" }, EffectRuntime(context))
    val subs = core.subscriptionRuntime
    assertEquals(0, context.connectivityReads.get())
    val initial = mutableListOf<Boolean>()
    val start = JSONArray("""[{"op":"start","id":7,"key":"net","kind":"network"}]""")
    val stop = JSONArray("""[{"op":"stop","key":"net"}]""")
    subs.apply(start) { id, payload ->
      assertEquals(7, id)
      initial.add((payload as JSONObject).getBoolean("online"))
      subs.apply(stop) { _, _ -> error("unexpected event") }
    }
    assertEquals(listOf(false), initial)
    assertEquals(1, context.connectivityReads.get())
    assertTrue(subs.send("net", null).getString("error").contains("not active"))
    assertEquals(0, context.cookieReads.get())
    subs.stopAll()
  }

  @Test fun networkSwitchIgnoresOldRouteAndInFlightEventsAfterStop() {
    val online = mutableListOf<Boolean>()
    val state = DefaultNetworkState<String> { online.add(it) }
    state.initial(null, false)
    state.available("wifi")
    state.capabilities("wifi", false)
    state.capabilities("wifi", true)
    state.available("cell")
    state.initial(null, false)
    state.lost("wifi")
    state.capabilities("wifi", false)
    state.capabilities("cell", true)
    assertEquals(listOf(false, true), online)
    state.capabilities("cell", false)
    state.capabilities("cell", true)
    state.lost("cell")
    state.close()
    state.available("wifi")
    state.capabilities("wifi", true)
    assertEquals(listOf(false, true, false, true, false), online)
  }

  @Test fun invalidSubscriptionDataDoesNotStartAnHttpClientOrBreakTheNextOperation() {
    val context = SliceFlowTestContext()
    val subs = SubscriptionRuntime(context, EffectRuntime(context))
    val errors = mutableListOf<String>()
    subs.apply(JSONArray("""
      [
        {"op":"start","id":3,"key":"chat","kind":"ws","payload":{"url":"not a url"}},
        {"op":"start","id":4,"key":"chat","kind":"ws","payload":{"url":"wss://example.invalid","headers":{"invalid name":"value"}}}
      ]
    """.trimIndent())) { id, payload ->
      errors.add("$id:" + (payload as JSONObject).getString("type"))
    }
    assertEquals(listOf("3:error", "4:error"), errors)
    assertEquals(0, context.cookieReads.get())
    subs.stopAll()
  }

  @Test fun localPagesDoNotInitializeStorageAndConcurrentFirstUseSharesAClient() = runBlocking {
    val context = SliceFlowTestContext()
    val effects = EffectRuntime(context)
    val subscriptions = SubscriptionRuntime(context, effects)
    val core = DengCore("initial", { "initial" }, effects, subscriptions)
    assertEquals("initial", core.viewModel.value)
    assertEquals(0, context.cookieReads.get())
    assertEquals(0, context.storageReads.get())
    assertEquals(0, context.dbPaths.get())
    repeat(2) {
      assertTrue(effects.run("storage.get", JSONObject().put("key", "theme")).getBoolean("ok"))
    }
    assertEquals(1, context.storageReads.get())
    assertEquals(0, context.cookieReads.get())
    val clients = List(16) { async(Dispatchers.Default) { effects.httpClient } }.awaitAll()
    clients.forEach { assertSame(effects.httpClient, it) }
    assertSame(effects.cookieJar, effects.httpClient.cookieJar)
    assertEquals(1, context.cookieReads.get())
    val injected = EffectRuntime(context, httpClient = effects.httpClient)
    assertSame(effects.httpClient, injected.httpClient)
    assertEquals(1, context.cookieReads.get())
    assertEquals(0, context.dbPaths.get())
    subscriptions.stopAll()
  }

  private fun newCore(): DengCore<String> = DengCore(
    initial = "init",
    decodeViewModel = { obj -> obj.optString("title", "init") },
    effectRuntime = EffectRuntime(SliceFlowTestContext()),
  )

  private fun awaitGcCleanup(condition: () -> Boolean) {
    repeat(30) {
      if (condition()) return
      System.gc()
      System.runFinalization()
      Thread.sleep(20)
    }
    assertTrue("expected dead sliceFlow observers to be reclaimed after GC", condition())
  }

  @Test
  fun transientRawKeysAreReleasedAndReopeningReadsTheCurrentSlice() {
    val core = newCore()
    val kept = core.sliceFlow("prices")
    repeat(100) { index -> assertEquals(null, core.sliceFlow("temp-$index").value) }
    core.applyStepJson("""{"rev":1,"slices":{"prices":12,"stock":1}}""")
    val old = WeakReference(core.sliceFlow("stock"))
    awaitGcCleanup { old.get() == null && core.rawSliceFlowCount() == 1 }
    assertEquals(12, kept.value)
    core.applyStepJson("""{"rev":2,"slices":{"stock":2}}""")
    val reopened = core.sliceFlow("stock")
    assertEquals(2, reopened.value)
    val duplicate = core.sliceFlow("stock")
    assertEquals(2, core.rawSliceFlowCount())
    core.applyStepJson("""{"rev":3,"slices":{"prices":13,"stock":null}}""")
    assertEquals(null, reopened.value)
    assertEquals(null, duplicate.value)
    assertEquals(13, kept.value)
    core.close()
    assertEquals(0, core.rawSliceFlowCount())
  }

  @Test
  fun rawCollectorKeepsSourceAliveUntilCancellation() = runBlocking {
    val core = newCore()
    val seen = mutableListOf<Any?>()
    val job = launch(Dispatchers.Unconfined, start = CoroutineStart.UNDISPATCHED) {
      core.sliceFlow("sensor").collect { seen.add(it) }
    }
    System.gc()
    core.applyStepJson("""{"rev":1,"slices":{"sensor":7}}""")
    core.applyStepJson("""{"rev":2,"slices":{"sensor":8}}""")
    assertEquals(listOf(null, 7, 8), seen)
    job.cancel()
    job.join()
    awaitGcCleanup { core.rawSliceFlowCount() == 0 }
  }

  @Test
  fun subscribingDuringDeliverySeesIncomingValuesAndRemoval() = runBlocking {
    val core = newCore()
    var typed: kotlinx.coroutines.flow.StateFlow<Int>? = null
    var raw: kotlinx.coroutines.flow.StateFlow<Any?>? = null
    val job = launch(Dispatchers.Unconfined, start = CoroutineStart.UNDISPATCHED) {
      core.sliceFlow("stock", 0) { it.getInt("n") }.collect { value ->
        if (value != 0 || typed != null) {
          typed = core.sliceFlow("stock", -1) { it.getInt("n") }
          raw = core.sliceFlow("stock")
        }
      }
    }
    try {
      core.applyStepJson("""{"rev":1,"slices":{"stock":{"n":7}}}""")
      assertEquals(7, typed?.value)
      assertEquals(7, (raw?.value as? JSONObject)?.getInt("n"))
      core.applyStepJson("""{"rev":2,"slices":{"stock":null}}""")
      assertEquals(-1, typed?.value)
      assertEquals(null, raw?.value)
    } finally {
      job.cancel()
    }
  }

  @Test
  fun deletedSliceResetsEachTypedFlowAndCanBeReinserted() {
    val core = newCore()
    val first = core.sliceFlow("route", "home") { it.getString("screen") }
    core.applyStepJson("""{"rev":1,"changed":true,"slices":{"route":{"screen":"settings"}}}""")
    val second = core.sliceFlow("route", "inbox") { it.getString("screen") }
    assertEquals("settings", first.value)
    assertEquals("settings", second.value)
    core.applyStepJson("""{"rev":2,"changed":true,"slices":{"route":null}}""")
    assertEquals(null, core.sliceFlow("route").value)
    assertEquals("home", first.value)
    assertEquals("inbox", second.value)
    assertEquals(null, core.lastDecodeError.value)
    core.applyStepJson("""{"rev":3,"changed":true,"slices":{"route":{"screen":"chat"}}}""")
    assertEquals("chat", first.value)
    assertEquals("chat", second.value)
  }

  @Test
  fun retainedSliceFlowReceivesUpdatesAndDetachesAfterReferenceDropped() {
    val core = newCore()
    var retained: kotlinx.coroutines.flow.StateFlow<String>? =
      core.sliceFlow("route", "home") { obj -> obj.getString("screen") }
    val weakFlow = WeakReference(retained)

    assertEquals(1, core.activeTypedSliceObserverCount("route"))
    assertEquals("home", retained!!.value)

    core.applyStepJson("""{"rev":1,"changed":false,"slices":{"route":{"screen":"inbox"}},"effects":[]}""")
    assertEquals("inbox", retained.value)
    assertEquals(1, core.activeTypedSliceObserverCount("route"))

    retained = null
    awaitGcCleanup {
      weakFlow.get() == null && core.activeTypedSliceObserverCount("route") == 0
    }
  }

  @Test
  fun repeatedSliceFlowCallsDoNotLeakObserversAcrossScreens() {
    val core = newCore()
    val kept = core.sliceFlow("inbox", 0) { obj -> obj.getInt("unread") }

    // Simulate 50 screen recreations / unremembered recompositions creating transient flows.
    repeat(50) { idx ->
      val transient = core.sliceFlow("inbox", 0) { obj -> obj.getInt("unread") + idx }
      assertEquals(0, transient.value)
    }

    // Trigger GC and apply a step update so dead WeakReferences are pruned during dispatch too.
    awaitGcCleanup {
      core.applyStepJson("""{"rev":1,"changed":false,"slices":{"inbox":{"unread":7}},"effects":[]}""")
      core.activeTypedSliceObserverCount("inbox") == 1
    }
    assertEquals(7, kept.value)
  }

  @Test
  fun activeCollectionKeepsObserverAliveUntilJobCancelled() = runBlocking {
    val core = newCore()
    val seen = mutableListOf<String>()

    // Note: caller does not store the returned StateFlow in a local variable;
    // only the active collect coroutine holds it until cancellation.
    var job: Job? = launch(Dispatchers.Unconfined, start = CoroutineStart.UNDISPATCHED) {
      core.sliceFlow("chat", "empty") { obj -> obj.getString("draft") }
        .collect { seen.add(it) }
    }

    System.gc()
    core.applyStepJson("""{"rev":1,"changed":false,"slices":{"chat":{"draft":"hello"}},"effects":[]}""")
    assertEquals(listOf("empty", "hello"), seen)
    assertEquals(1, core.activeTypedSliceObserverCount("chat"))

    job?.cancel()
    job = null
    awaitGcCleanup { core.activeTypedSliceObserverCount("chat") == 0 }
  }

  @Test
  fun closeClearsTypedSliceObservers() {
    val core = newCore()
    val kept = core.sliceFlow("me", "a") { obj -> obj.optString("name", "a") }
    assertEquals(1, core.activeTypedSliceObserverCount("me"))
    core.close()
    assertEquals(0, core.activeTypedSliceObserverCount("me"))
    assertEquals("a", kept.value)
  }

  @Test
  fun valuesPatchMergesStoredMainSliceAndKeepsTelemetrySliceIndependent() = runBlocking {
    val core = newCore()
    val rawEvents = mutableListOf<JSONObject?>()
    val unsub = core.observeRawSlice("main") { rawEvents.add(it) }
    val telemetry = core.sliceFlow("telemetry", 0) { obj -> obj.optInt("fps", 0) }
    val mainFlow = core.sliceFlow("main")

    core.applyStepJson("""
      {
        "rev": 1,
        "changed_slices": ["main", "telemetry"],
        "slices": {
          "main": {
            "id": "home",
            "title": {"kind":"literal","text":"Home"},
            "title_mode": "large",
            "sections": [],
            "sheets": []
          },
          "telemetry": {"fps": 60}
        }
      }
    """.trimIndent())
    assertEquals(1, rawEvents.size)
    assertEquals(60, telemetry.value)

    // Telemetry-only update does not touch "main" raw listeners
    core.applyStepJson("""{"rev":2,"changed_slices":["telemetry"],"slices":{"telemetry":{"fps":120}}}""")
    assertEquals(1, rawEvents.size)
    assertEquals(120, telemetry.value)

    // $values step emits raw patch to observeRawSlice while keeping sliceFlow("main") & late subscribers merged
    var during: String? = null
    var atRevision: String? = null
    val revision = launch(Dispatchers.Unconfined, start = CoroutineStart.UNDISPATCHED) {
      core.rev.collect { rev ->
        if (rev == 3) atRevision = core.sliceFlow("main", "missing") {
          it.getJSONObject("title").getString("text")
        }.value
      }
    }
    val stop = core.observeRawSlice("main") { raw ->
      if (raw != null && isValuesPatchJson(raw)) {
        during = core.sliceFlow("main", "missing") {
          it.getJSONObject("title").getString("text")
        }.value
      }
    }
    core.applyStepJson("""{"rev":3,"changed_slices":["main"],"slices":{"main":{"${'$'}values":{"${'$'}title":"Home *"}}}}""")
    stop()
    revision.cancel()
    assertEquals("Home *", atRevision)
    assertEquals("Home *", during)
    assertEquals(2, rawEvents.size)
    assertTrue(isValuesPatchJson(rawEvents[1]!!))
    val storedMain = mainFlow.value as JSONObject
    assertEquals("Home *", storedMain.getJSONObject("title").getString("text"))

    val lateMain = core.sliceFlow("main", DengUiScreen.Empty, DengUiScreen::fromJson)
    assertEquals(DengUiText.Literal("Home *"), lateMain.value.title)

    unsub()
    core.close()
  }
}
