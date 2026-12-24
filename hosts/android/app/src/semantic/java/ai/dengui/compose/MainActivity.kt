package ai.dengui.compose

import ai.dengui.android.DengCore
import ai.dengui.android.DenguiView
import ai.dengui.android.DengUiScreen
import ai.dengui.android.EffectRuntime
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.enableEdgeToEdge
import androidx.activity.compose.setContent
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import org.json.JSONObject

open class MainActivity : ComponentActivity() {
  protected open fun observeScreen(core: DengCore<JSONObject>): ((DengUiScreen) -> Unit)? = null
  companion object {
    private lateinit var core: DengCore<JSONObject>

    private fun start(application: android.content.Context) {
      if (::core.isInitialized) return
      core = DengCore(JSONObject(), { it }, EffectRuntime(application))
      core.start()
    }
  }

  override fun onCreate(savedInstanceState: Bundle?) {
    super.onCreate(savedInstanceState)
    enableEdgeToEdge()
    start(applicationContext)
    val observe = observeScreen(core)
    setContent {
      MaterialTheme {
        Surface {
          DenguiView(core, slice = BuildConfig.DENGUI_SLICE, onScreenCommitted = observe)
        }
      }
    }
  }
}
