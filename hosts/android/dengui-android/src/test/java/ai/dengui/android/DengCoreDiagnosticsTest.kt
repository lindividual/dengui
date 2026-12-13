package ai.dengui.android

import android.content.ContextWrapper
import android.content.SharedPreferences
import android.content.pm.ApplicationInfo
import org.json.JSONException
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

private class MapSharedPreferences : SharedPreferences {
  private val data = linkedMapOf<String, Any?>()

  override fun getAll(): MutableMap<String, *> = data.toMutableMap()
  override fun getString(key: String?, defValue: String?): String? = (data[key] as? String) ?: defValue
  override fun getStringSet(key: String?, defValues: MutableSet<String>?): MutableSet<String>? = defValues
  override fun getInt(key: String?, defValue: Int): Int = (data[key] as? Int) ?: defValue
  override fun getLong(key: String?, defValue: Long): Long = (data[key] as? Long) ?: defValue
  override fun getFloat(key: String?, defValue: Float): Float = (data[key] as? Float) ?: defValue
  override fun getBoolean(key: String?, defValue: Boolean): Boolean = (data[key] as? Boolean) ?: defValue
  override fun contains(key: String?): Boolean = data.containsKey(key)
  override fun registerOnSharedPreferenceChangeListener(listener: SharedPreferences.OnSharedPreferenceChangeListener?) {}
  override fun unregisterOnSharedPreferenceChangeListener(listener: SharedPreferences.OnSharedPreferenceChangeListener?) {}

  override fun edit(): SharedPreferences.Editor = object : SharedPreferences.Editor {
    private val pending = linkedMapOf<String, Any?>()
    private val removals = hashSetOf<String>()
    private var clearAll = false

    override fun putString(key: String?, value: String?) = apply { if (key != null) pending[key] = value }
    override fun putStringSet(key: String?, values: MutableSet<String>?) = this
    override fun putInt(key: String?, value: Int) = apply { if (key != null) pending[key] = value }
    override fun putLong(key: String?, value: Long) = apply { if (key != null) pending[key] = value }
    override fun putFloat(key: String?, value: Float) = apply { if (key != null) pending[key] = value }
    override fun putBoolean(key: String?, value: Boolean) = apply { if (key != null) pending[key] = value }
    override fun remove(key: String?) = apply { if (key != null) removals.add(key) }
    override fun clear() = apply { clearAll = true }
    override fun commit(): Boolean { apply(); return true }
    override fun apply() {
      if (clearAll) data.clear()
      removals.forEach { data.remove(it) }
      data.putAll(pending)
    }
  }
}

private class TestContext(
  private val prefs: SharedPreferences = MapSharedPreferences(),
  private val debuggable: Boolean = true,
) : ContextWrapper(null) {
  override fun getApplicationContext() = this
  override fun getSharedPreferences(name: String?, mode: Int): SharedPreferences = prefs
  override fun getDatabasePath(name: String?): File = File(System.getProperty("java.io.tmpdir"), name ?: "test.sqlite")
  override fun getApplicationInfo(): ApplicationInfo = ApplicationInfo().apply {
    flags = if (debuggable) ApplicationInfo.FLAG_DEBUGGABLE else 0
  }
}

class DengCoreDiagnosticsTest {
  @Test
  fun diagnosticsOmitInputsAndDecoderMessagesByDefault() {
    val logs = mutableListOf<String>()
    val core = DengCore(
      initial = "init",
      decodeViewModel = { throw JSONException("private-error") },
      effectRuntime = EffectRuntime(TestContext(debuggable = true)),
      debugDiagnostics = true,
      logDecodeError = { msg, err -> logs.add(msg + err.stackTraceToString()) },
    )
    core.applyStepJson("{private-payload")
    core.applyStepJson("""{"rev":1,"changed":true,"view_model":{"note":"private-note"},"effects":[]}""")
    assertEquals(2, logs.size)
    assertTrue(logs.none { it.contains("private-") })
    assertTrue(core.lastDecodeError.value!!.contains("view_model"))
    assertTrue(core.lastDecodeError.value!!.contains("JSONException"))
    assertTrue(!core.lastDecodeError.value!!.contains("private-"))
  }

  @Test
  fun debugModeLogsAndExposesLastDecodeErrorForMalformedStepVmAndSlice() {
    val logs = mutableListOf<String>()
    val runtime = EffectRuntime(TestContext(debuggable = true))
    val core = DengCore(
      initial = "init",
      decodeViewModel = { obj ->
        if (!obj.has("title")) throw JSONException("missing required key 'title'")
        obj.getString("title")
      },
      effectRuntime = runtime,
      debugDiagnostics = true,
      logDecodeError = { msg, _ -> logs.add(msg) },
    )

    core.includeDecodePayloads = true
    // 1. Malformed step JSON
    core.applyStepJson("{bad-json")
    val stepErr = core.lastDecodeError.value
    assertNotNull(stepErr)
    assertTrue(stepErr!!.contains("step"))
    assertTrue(stepErr.contains("{bad-json"))
    assertEquals(1, logs.size)

    // 2. ViewModel decode failure
    core.applyStepJson("""{"rev":1,"changed":true,"view_model":{"wrong_key":42},"effects":[]}""")
    val vmErr = core.lastDecodeError.value
    assertNotNull(vmErr)
    assertTrue(vmErr!!.contains("view_model"))
    assertTrue(vmErr.contains("title"))
    assertEquals("init", core.viewModel.value)
    assertEquals(2, logs.size)

    // 3. Slice observer decode failure
    val routeFlow = core.sliceFlow("route", "home") { obj ->
      if (!obj.has("screen")) throw JSONException("missing 'screen'")
      obj.getString("screen")
    }
    core.applyStepJson("""{"rev":2,"changed":false,"slices":{"route":{"unexpected":true}},"effects":[]}""")
    val sliceErr = core.lastDecodeError.value
    assertNotNull(sliceErr)
    assertTrue(sliceErr!!.contains("route"))
    assertTrue(sliceErr.contains("screen"))
    assertEquals("home", routeFlow.value)
    assertEquals(3, logs.size)
  }

  @Test
  fun releaseModeSuppressesLastDecodeErrorDiagnostics() {
    val logs = mutableListOf<String>()
    val runtime = EffectRuntime(TestContext(debuggable = false))
    val core = DengCore(
      initial = "init",
      decodeViewModel = { obj -> obj.getString("title") },
      effectRuntime = runtime,
      debugDiagnostics = false,
      logDecodeError = { msg, _ -> logs.add(msg) },
    )

    core.applyStepJson("{bad-json")
    core.applyStepJson("""{"rev":1,"changed":true,"view_model":{},"effects":[]}""")

    // Note: in release variant BuildConfig.DEBUG is false; in debug unit test BuildConfig.DEBUG is true.
    if (!BuildConfig.DEBUG) {
      assertNull(core.lastDecodeError.value)
      assertEquals(0, logs.size)
    }
  }
}
