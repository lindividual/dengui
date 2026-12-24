package ai.dengui.android

import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.Process
import android.view.FrameMetrics
import android.view.Window
import org.json.JSONArray
import org.json.JSONObject

class DengFrameTrace private constructor(window: Window, capacity: Int) : AutoCloseable {
  private val buffer = DengFrameBuffer(capacity)
  @Volatile private var attached: Window? = window
  private val cpuStart = Process.getElapsedCpuTime()
  val originNanos = System.nanoTime()
  private var elapsedNanos = 0L
  private var cpuMs = 0L
  private val listener = Window.OnFrameMetricsAvailableListener { _, metrics, lost ->
    if (attached != null) {
      val start = metrics.getMetric(FrameMetrics.INTENDED_VSYNC_TIMESTAMP)
      if (start >= originNanos) {
        buffer.record(start - originNanos, lost) { field ->
          if (Build.VERSION.SDK_INT < 31 &&
            (field == FrameMetrics.GPU_DURATION || field == FrameMetrics.DEADLINE)) -1L
          else metrics.getMetric(field)
        }
      }
    }
  }

  companion object {
    fun start(window: Window, capacity: Int = 1024): DengFrameTrace {
      check(Looper.myLooper() == Looper.getMainLooper()) { "Start on the main thread" }
      val trace = DengFrameTrace(window, capacity)
      window.addOnFrameMetricsAvailableListener(trace.listener, Handler(Looper.getMainLooper()))
      return trace
    }
  }

  override fun close() {
    check(Looper.myLooper() == Looper.getMainLooper()) { "Close on the main thread" }
    val window = attached ?: return
    elapsedNanos = System.nanoTime() - originNanos
    cpuMs = Process.getElapsedCpuTime() - cpuStart
    attached = null
    window.removeOnFrameMetricsAvailableListener(listener)
  }

  fun report(): JSONObject {
    check(attached == null) { "Close the trace before exporting it" }
    return buffer.report().put("elapsedMs", elapsedNanos / 1e6).put("processCpuMs", cpuMs)
  }
}

internal class DengFrameBuffer(capacity: Int) {
  private val fields = intArrayOf(
    FrameMetrics.TOTAL_DURATION, FrameMetrics.LAYOUT_MEASURE_DURATION,
    FrameMetrics.DRAW_DURATION, FrameMetrics.DEADLINE,
    FrameMetrics.UNKNOWN_DELAY_DURATION, FrameMetrics.INPUT_HANDLING_DURATION,
    FrameMetrics.ANIMATION_DURATION, FrameMetrics.SYNC_DURATION,
    FrameMetrics.COMMAND_ISSUE_DURATION, FrameMetrics.SWAP_BUFFERS_DURATION,
    FrameMetrics.GPU_DURATION,
  )
  private val stride = fields.size + 1
  private val data: LongArray
  private var used = 0
  private var overflow = 0
  private var dropped = 0L

  init {
    require(capacity in 1..65536) { "Expected 1 to 65536 frames" }
    data = LongArray(capacity * stride)
  }

  inline fun record(start: Long, lost: Int, metric: (Int) -> Long) {
    dropped += lost
    if (used == data.size) {
      overflow++
      return
    }
    data[used] = start
    for (i in fields.indices) data[used + 1 + i] = metric(fields[i])
    used += stride
  }

  fun report(): JSONObject {
    val frames = JSONArray()
    val phases = JSONObject()
    val names = arrayOf("delay", "input", "animation", "sync", "issue", "swap", "gpu")
    val columns = Array(names.size) { JSONArray() }
    for (offset in 0 until used step stride) {
      val frame = JSONArray()
      for (i in 0..4) {
        val ns = data[offset + i]
        frame.put(if (i == 4 && ns == -1L) -1.0 else ns / 1e6)
      }
      frames.put(frame)
      for (i in names.indices) {
        val ns = data[offset + 5 + i]
        if (ns == -1L) columns[i].put(JSONObject.NULL) else columns[i].put(ns / 1e6)
      }
    }
    for (i in names.indices) phases.put(names[i], columns[i])
    return JSONObject().put("frames", frames).put("phases", phases)
      .put("dropped", dropped).put("overflow", overflow)
  }
}
