package ai.dengui.android

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import org.json.JSONObject
import kotlin.math.cos
import kotlin.math.min
import kotlin.math.pow
import kotlin.math.sin

private data class Vec3(val x: Float, val y: Float, val z: Float)
private data class FaceDef(val indices: IntArray, val normal: Vec3)

private val CUBE_VERTS = arrayOf(
  Vec3(-1f, -1f, -1f), Vec3( 1f, -1f, -1f),
  Vec3( 1f,  1f, -1f), Vec3(-1f,  1f, -1f),
  Vec3(-1f, -1f,  1f), Vec3( 1f, -1f,  1f),
  Vec3( 1f,  1f,  1f), Vec3(-1f,  1f,  1f),
)

private val CUBE_FACES = arrayOf(
  FaceDef(intArrayOf(0, 3, 2, 1), Vec3( 0f,  0f, -1f)),
  FaceDef(intArrayOf(4, 5, 6, 7), Vec3( 0f,  0f,  1f)),
  FaceDef(intArrayOf(0, 1, 5, 4), Vec3( 0f, -1f,  0f)),
  FaceDef(intArrayOf(3, 7, 6, 2), Vec3( 0f,  1f,  0f)),
  FaceDef(intArrayOf(0, 4, 7, 3), Vec3(-1f,  0f,  0f)),
  FaceDef(intArrayOf(1, 2, 6, 5), Vec3( 1f,  0f,  0f)),
)

private fun rotateVec(p: Vec3, rx: Float, ry: Float): Vec3 {
  val cy = cos(ry)
  val sy = sin(ry)
  val x1 = p.x * cy + p.z * sy
  val z1 = -p.x * sy + p.z * cy
  val cx = cos(rx)
  val sx = sin(rx)
  val y2 = p.y * cx - z1 * sx
  val z2 = p.y * sx + z1 * cx
  return Vec3(x1, y2, z2)
}

private fun shadeFaceColor(shader: String, rn: Vec3, avgZ: Float): Color = when (shader) {
  "Normals" -> Color(
    red = (rn.x * 0.5f + 0.5f).coerceIn(0f, 1f),
    green = (rn.y * 0.5f + 0.5f).coerceIn(0f, 1f),
    blue = (rn.z * 0.5f + 0.5f).coerceIn(0f, 1f),
  )
  "Depth" -> {
    val d = ((avgZ + 1.5f) / 3.0f).coerceIn(0f, 1f)
    Color(red = d * 0.85f, green = d * 0.92f, blue = d)
  }
  else -> {
    val diff = (rn.x * 0.52f + rn.y * 0.66f + rn.z * 0.54f).coerceAtLeast(0f)
    val spec = rn.z.coerceAtLeast(0f).toDouble().pow(10.0).toFloat() * 0.45f
    Color(
      red = (0.10f + diff * 0.25f + spec).coerceIn(0f, 1f),
      green = (0.24f + diff * 0.48f + spec).coerceIn(0f, 1f),
      blue = (0.50f + diff * 0.48f + spec).coerceIn(0f, 1f),
    )
  }
}

/**
 * Native Compose 3D-projected viewport for DengUI V3 `custom_slot("wgl_viewport")`.
 * Driven live by the `wgl_scene` slice: `{ speed: 0..100, wireframe: Boolean, shader: "PBR" | "Normals" | "Depth" }`.
 */
@Composable
fun DengWglViewport(
  store: DengPrimitiveTreeStore,
  sliceKey: String = "wgl_scene",
  modifier: Modifier = Modifier,
) {
  DengWglViewport(slice = store.slice(sliceKey), modifier = modifier)
}

@Composable
fun DengWglViewport(
  slice: JSONObject?,
  modifier: Modifier = Modifier,
) {
  val speed = (slice?.optDouble("speed", 45.0) ?: 45.0).toFloat().coerceIn(0f, 100f)
  val wireframe = slice?.optBoolean("wireframe", false) ?: false
  val rawShader = slice?.optString("shader", "PBR") ?: "PBR"
  val shader = if (rawShader == "Normals" || rawShader == "Depth") rawShader else "PBR"

  var rx by remember { mutableFloatStateOf(0.45f) }
  var ry by remember { mutableFloatStateOf(0.72f) }

  LaunchedEffect(speed) {
    var lastNs = 0L
    while (true) {
      withFrameNanos { frameNs ->
        if (lastNs != 0L) {
          val dt = ((frameNs - lastNs) / 1_000_000_000f).coerceIn(0f, 0.05f)
          val omega = (speed / 100f) * 2.2f
          ry += omega * dt
          rx += omega * 0.62f * dt
        }
        lastNs = frameNs
      }
    }
  }

  val shape = RoundedCornerShape(12.dp)
  Box(
    modifier = modifier
      .clip(shape)
      .background(Color(0xFF0F172A)),
  ) {
    Canvas(modifier = Modifier.fillMaxSize()) {
      val w = size.width
      val h = size.height
      drawRect(color = Color(0xFF0F172A))

      val transformed = Array(CUBE_VERTS.size) { i -> rotateVec(CUBE_VERTS[i], rx, ry) }
      val scale = min(w, h) * 0.62f
      val dist = 4.2f
      val projX = FloatArray(CUBE_VERTS.size)
      val projY = FloatArray(CUBE_VERTS.size)
      for (i in transformed.indices) {
        val p = transformed[i]
        val f = scale / (dist - p.z).coerceAtLeast(0.5f)
        projX[i] = w * 0.5f + p.x * f
        projY[i] = h * 0.5f - p.y * f
      }

      val sorted = CUBE_FACES.map { face ->
        val rn = rotateVec(face.normal, rx, ry)
        var sumZ = 0f
        for (idx in face.indices) sumZ += transformed[idx].z
        Triple(face, rn, sumZ / face.indices.size)
      }.sortedBy { it.third }

      val path = Path()
      for ((face, rn, avgZ) in sorted) {
        if (!wireframe && rn.z <= 0f) continue
        path.reset()
        val first = face.indices[0]
        path.moveTo(projX[first], projY[first])
        for (k in 1 until face.indices.size) {
          val idx = face.indices[k]
          path.lineTo(projX[idx], projY[idx])
        }
        path.close()

        if (wireframe) {
          drawPath(
            path = path,
            color = Color(0xFF38BDF8),
            style = Stroke(width = (w * 0.003f).coerceAtLeast(1.5f)),
          )
        } else {
          drawPath(path = path, color = shadeFaceColor(shader, rn, avgZ))
          drawPath(
            path = path,
            color = Color.White.copy(alpha = 0.16f),
            style = Stroke(width = 1.2f),
          )
        }
      }
    }

    Text(
      text = "Compose 3D · $shader${if (wireframe) " · Wireframe" else ""} · ${speed.toInt()}%",
      color = Color(0xFFE2E8F0),
      fontSize = 11.sp,
      modifier = Modifier
        .align(Alignment.BottomStart)
        .padding(10.dp)
        .clip(RoundedCornerShape(6.dp))
        .background(Color(0xB80F172A))
        .border(1.dp, Color.White.copy(alpha = 0.22f), RoundedCornerShape(6.dp))
        .padding(horizontal = 8.dp, vertical = 4.dp),
    )
  }
}
