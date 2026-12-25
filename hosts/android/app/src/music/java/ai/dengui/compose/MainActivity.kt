package ai.dengui.compose

import ai.dengui.android.DengV3BridgeHost
import ai.dengui.android.DengV3HostView
import ai.dengui.android.EffectRuntime
import ai.dengui.android.NativeBridge
import ai.dengui.android.SubscriptionRuntime
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.max
import kotlin.math.sin

class MainActivity : ComponentActivity() {
  private var bridgeHost: DengV3BridgeHost? = null

  override fun onCreate(savedInstanceState: Bundle?) {
    super.onCreate(savedInstanceState)

    NativeBridge.nativeSetup()
    val effects = EffectRuntime(applicationContext)
    val subs = SubscriptionRuntime(applicationContext, effects)
    val host = DengV3BridgeHost(
      snapshotFn = { NativeBridge.nativeSnapshot() },
      dispatchFn = { eventJson -> NativeBridge.nativeDispatch(eventJson) },
      resolveFn = { effectId, resultJson -> NativeBridge.nativeResolve(effectId, resultJson) },
      setEnvFn = { envJson -> NativeBridge.nativeSetEnv(envJson) },
      resetFn = { NativeBridge.nativeDebug("""{"cmd":"reset"}""") },
      effectRuntime = effects,
      subscriptionRuntime = subs,
    )
    bridgeHost = host
    host.start()

    setContent {
      MaterialTheme {
        Surface(
          modifier = Modifier
            .fillMaxSize()
            .background(Color.White)
            .safeDrawingPadding(),
          color = Color.White,
        ) {
          DengMusicAndroidScreen(host)
        }
      }
    }
  }

  override fun onDestroy() {
    bridgeHost?.shutdown()
    bridgeHost = null
    super.onDestroy()
  }
}

@Composable
private fun DengMusicAndroidScreen(host: DengV3BridgeHost) {
  var lastEnvKey by remember { mutableStateOf("") }
  val colorScheme = if (isSystemInDarkTheme()) "dark" else "light"
  val locale = remember { java.util.Locale.getDefault().toLanguageTag() }

  BoxWithConstraints(modifier = Modifier.fillMaxSize()) {
    val widthDp = max(1, maxWidth.value.toInt())
    val heightDp = max(1, maxHeight.value.toInt())
    val sizeClass = if (widthDp < 600) "compact" else "regular"
    val envKey = "${widthDp}x${heightDp}:$sizeClass:$colorScheme:$locale"

    LaunchedEffect(envKey) {
      if (envKey != lastEnvKey) {
        lastEnvKey = envKey
        host.setEnv(widthDp, heightDp, sizeClass, colorScheme = colorScheme, locale = locale)
      }
    }

    Box(
      modifier = Modifier
        .fillMaxSize()
        .verticalScroll(rememberScrollState()),
    ) {
      DengV3HostView(
        host = host,
        customSlot = { slotKind, _ ->
          if (slotKind == "audio_waveform") {
            DengMusicWaveformSlot()
          }
        },
      )
    }
  }
}

@Composable
private fun DengMusicWaveformSlot() {
  val transition = rememberInfiniteTransition(label = "musicWaveform")
  val phase by transition.animateFloat(
    initialValue = 0f,
    targetValue = (2.0 * PI).toFloat(),
    animationSpec = infiniteRepeatable(
      animation = tween(durationMillis = 1600, easing = LinearEasing),
      repeatMode = RepeatMode.Restart,
    ),
    label = "wavePhase",
  )

  Box(
    modifier = Modifier
      .fillMaxWidth()
      .height(64.dp)
      .clip(RoundedCornerShape(10.dp))
      .background(Color(0xFF111827)),
  ) {
    Canvas(modifier = Modifier.fillMaxSize().padding(horizontal = 12.dp, vertical = 8.dp)) {
      val barCount = 24
      val spacing = 4.dp.toPx()
      val barWidth = max(3f, (size.width - spacing * (barCount - 1)) / barCount)
      val brush = Brush.verticalGradient(
        colors = listOf(Color(0xFFFA233B), Color(0xFFFB7185)),
      )
      for (i in 0 until barCount) {
        val offset = i * 0.42f
        val wave = 0.5f + 0.5f * sin(phase * 2f + offset) * cos(phase - offset * 0.6f)
        val h = max(6f, size.height * (0.2f + 0.8f * wave))
        val x = i * (barWidth + spacing)
        val y = (size.height - h) / 2f
        drawRoundRect(
          brush = brush,
          topLeft = Offset(x, y),
          size = Size(barWidth, h),
          cornerRadius = CornerRadius(barWidth / 2f, barWidth / 2f),
        )
      }
    }
    Text(
      text = "Spatial Audio · Native Compose Slot",
      color = Color(0xFFFDA4AF),
      fontSize = 10.sp,
      fontWeight = FontWeight.SemiBold,
      modifier = Modifier
        .align(Alignment.TopEnd)
        .padding(horizontal = 8.dp, vertical = 4.dp),
    )
  }
}
