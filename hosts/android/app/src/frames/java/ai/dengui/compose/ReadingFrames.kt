package ai.dengui.compose

import ai.dengui.android.DengCore
import ai.dengui.android.DengFrameTrace
import ai.dengui.android.DengUiItem
import ai.dengui.android.DengUiScreen
import ai.dengui.android.DengUiText
import android.os.Build
import android.content.pm.ApplicationInfo
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.view.Choreographer
import org.json.JSONObject
import java.io.File

// Only measurement builds have this entry point. Reader's normal Activity
// owns the core and the complete Compose UI in every build.
class ReadingFrames : MainActivity(), Choreographer.FrameCallback {
  private val handler = Handler(Looper.getMainLooper())
  private var origin = 0L
  private val ticks = mutableListOf<Double>()
  private val views = mutableListOf<List<Number>>()
  private val events = mutableListOf<List<Number>>()
  private lateinit var trace: DengFrameTrace

  private fun ms(t: Long) = (t - origin) / 1e6

  override fun doFrame(frameTimeNanos: Long) {
    if (origin == 0L) return
    if (frameTimeNanos >= origin) ticks.add(ms(frameTimeNanos))
    Choreographer.getInstance().postFrameCallback(this)
  }

  override fun observeScreen(core: DengCore<JSONObject>): ((DengUiScreen) -> Unit)? {
    val token = intent.getStringExtra("run") ?: return null
    handler.postDelayed({
      trace = DengFrameTrace.start(window)
      val start = SystemClock.uptimeMillis()
      origin = trace.originNanos
      Choreographer.getInstance().postFrameCallback(this)
      val log = JSONObject().put("event","Log")
      for (i in 1..40) {
        handler.postAtTime({
          val before = System.nanoTime()
          core.dispatch(log)
          val duration = (System.nanoTime() - before) / 1e6
          val model = core.viewModel.value
          events.add(listOf(ms(before), duration, model.optInt("entries",-1), model.optInt("pages",-1)))
          if (i == 40) handler.postDelayed({ finishRun(token, core) }, 400)
        }, start + i * 100L)
      }
    }, 1000)
    return ::updated
  }

  private fun updated(screen: DengUiScreen) {
    if (origin == 0L) return
    val t = ms(System.nanoTime())
    val items = screen.sections.firstOrNull()?.items ?: return
    val reading = items.firstOrNull { it is DengUiItem.Row && it.id == "reading" } as? DengUiItem.Row ?: return
    val label = (reading.title as? DengUiText.Literal)?.text ?: return
    val stat = items.firstOrNull { it is DengUiItem.Row && it.id == "stats-value-1" } as? DengUiItem.Row ?: return
    val count = (stat.title as? DengUiText.Literal)?.text?.toIntOrNull() ?: return
    if (count > 0 && views.lastOrNull()?.first() != count && label == "${count * 10} pages") {
      views.add(listOf(count, t))
    }
  }

  private fun stop() {
    handler.removeCallbacksAndMessages(null)
    if (origin == 0L) return
    origin = 0L
    Choreographer.getInstance().removeFrameCallback(this)
    trace.close()
  }

  override fun onDestroy() {
    stop()
    super.onDestroy()
  }

  private fun finishRun(token: String, core: DengCore<JSONObject>) {
    stop()
    val debuggable = applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE != 0
    check(debuggable == (BuildConfig.BUILD_TYPE == "frames"))
    val env = JSONObject(core.handleDebugCommand("""{"cmd":"env"}""")).getJSONObject("env")
    val report = trace.report()
      .put("platform", "android").put("run", token).put("os", Build.VERSION.RELEASE)
      .put("variant", BuildConfig.BUILD_TYPE).put("debuggable", debuggable)
      .put("device", Build.MODEL).put("env", env)
      .put("events", org.json.JSONArray(events)).put("ticks", org.json.JSONArray(ticks))
      .put("views", org.json.JSONArray(views))
      .put("reduceMotion", !android.animation.ValueAnimator.areAnimatorsEnabled())
    // The non-debuggable app writes only timing data and the synthetic
    // fixture counters to its own external directory, after timing stops.
    val dir = if (debuggable) filesDir else checkNotNull(getExternalFilesDir(null))
    val tmp = File(dir, "frames.tmp")
    tmp.writeText(report.toString())
    check(tmp.renameTo(File(dir, "frames.json")))
  }
}
