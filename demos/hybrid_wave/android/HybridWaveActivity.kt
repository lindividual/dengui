package org.dengui.hybridwave

import ai.dengui.android.DengCore
import ai.dengui.android.DenguiView
import ai.dengui.android.EffectRuntime
import ai.dengui.android.rememberDengSlice
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.detectHorizontalDragGestures
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.unit.dp
import org.json.JSONArray
import org.json.JSONObject
import kotlin.math.PI

private data class WaveSlice(
  val freq: Double,
  val amp: Double,
  val phase: Double,
  val kind: String,
  val samples: List<Double>,
) {
  companion object {
    val Empty = WaveSlice(2.5, 80.0, 0.0, "sine", emptyList())

    fun fromJson(obj: JSONObject): WaveSlice {
      val arr = obj.optJSONArray("samples")
      val samples = if (arr == null) emptyList() else List(arr.length()) { i -> arr.optDouble(i, 0.0) }
      return WaveSlice(
        freq = obj.optDouble("freq", 2.5),
        amp = obj.optDouble("amp", 80.0),
        phase = obj.optDouble("phase", 0.0),
        kind = obj.optString("kind", "sine"),
        samples = samples,
      )
    }
  }
}

class HybridWaveActivity : ComponentActivity() {
  override fun onCreate(savedInstanceState: Bundle?) {
    super.onCreate(savedInstanceState)
    enableEdgeToEdge()
    val core = DengCore(JSONObject(), { it }, EffectRuntime(applicationContext))
    setContent {
      MaterialTheme {
        Surface {
          DenguiView(core) { slot ->
            if (slot.id != "oscilloscope") return@DenguiView null
            {
              val wave by rememberDengSlice(core, slot.slice, WaveSlice.Empty, WaveSlice::fromJson)
              Box(
                modifier = Modifier
                  .fillMaxWidth()
                  .aspectRatio(slot.ratio)
                  .clip(RoundedCornerShape(14.dp))
                  .background(
                    Brush.linearGradient(listOf(Color(0xFF09111F), Color(0xFF172554))),
                  )
                  .pointerInput(Unit) {
                    detectHorizontalDragGestures { change, _ ->
                      change.consume()
                      val norm = (change.position.x / size.width.coerceAtLeast(1)).coerceIn(0f, 1f)
                      val event = JSONObject().put("event", JSONArray().put("SetPhase").put(norm * 2.0 * PI))
                      core.dispatch(event)
                    }
                  },
              ) {
                Canvas(Modifier.fillMaxSize()) {
                  if (wave.samples.size >= 2) {
                    val path = Path()
                    wave.samples.forEachIndexed { i, sample ->
                      val x = size.width * i / (wave.samples.size - 1).toFloat()
                      val y = size.height * 0.5f - sample.toFloat() * size.height * 0.38f
                      if (i == 0) path.moveTo(x, y) else path.lineTo(x, y)
                    }
                    drawPath(
                      path = path,
                      brush = Brush.horizontalGradient(
                        listOf(Color(0xFF22D3EE), Color(0xFF34D399), Color(0xFF60A5FA)),
                      ),
                      style = Stroke(width = 6f, cap = StrokeCap.Round, join = StrokeJoin.Round),
                    )
                  }
                  val phaseX = size.width * ((wave.phase % (2.0 * PI)) / (2.0 * PI)).toFloat()
                  drawLine(
                    color = Color(0xFFFACC15).copy(alpha = 0.75f),
                    start = Offset(phaseX, 0f),
                    end = Offset(phaseX, size.height),
                    strokeWidth = 3f,
                  )
                }
                Text(
                  text = "${wave.kind} · %.1f Hz · φ %.2f".format(wave.freq, wave.phase),
                  color = Color(0xFFA5F3FC),
                  style = MaterialTheme.typography.labelSmall,
                  modifier = Modifier.align(Alignment.TopStart).padding(10.dp),
                )
              }
            }
          }
        }
      }
    }
  }
}
