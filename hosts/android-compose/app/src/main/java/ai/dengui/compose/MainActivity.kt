package ai.dengui.compose

import android.content.pm.ApplicationInfo
import android.content.res.Configuration
import android.graphics.Rect
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import androidx.activity.ComponentActivity
import androidx.activity.OnBackPressedCallback
import androidx.activity.compose.setContent
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.core.view.ViewCompat
import androidx.core.view.WindowInsetsCompat
import java.io.File
import java.util.Locale
import org.json.JSONObject

class MainActivity : ComponentActivity() {
    private lateinit var core: DengCore
    private lateinit var store: MirrorStore
    private var audio: DengAudioService? = null
    private var latestInsets: WindowInsetsCompat? = null
    private var fallbackKeyboardVisible = false
    private var fallbackKeyboardBottomPx = 0
    private var occludedBaselinePx = -1
    private var scenePhase = "inactive"

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        store = MirrorStore()
        core = DengCore(store)
        store.core = core
        setContent {
            DengAppShell(store)
        }
        val home = File(filesDir, "deng-home")
        if (!home.exists()) home.mkdirs()
        val debugPort = if ((applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE) != 0) 9879 else -1
        core.start(home.absolutePath, debugPort)
        // Host-owned audio service: same contract as the web and Apple
        // shells. It self-disables when the demo exports no audio intent.
        // Event posts nudge an immediate reconcile so a pause tap is not
        // only discovered on the next poll tick.
        val audioService = DengAudioService(core)
        core.onEventPosted = { audioService.nudge() }
        audioService.start()
        audio = audioService
        // Declare native-geometry tracking capability before the first
        // output pull: output_seq 0 closes the settle gate until the first
        // real layout flush arrives (same contract as the Apple hosts).
        core.postGeometryFlush(0, 0)
        if (debugPort >= 0) {
            DebugServer(
                debugPort,
                execute = { line -> core.debugCommand(line) },
                intercept = { line ->
                    Capture.intercept(
                        line,
                        window.decorView,
                        File(getExternalFilesDir(null), "dengui-capture.png").absolutePath,
                    ) ?: GeometryProbe.intercept(line, store, resources.displayMetrics.density)
                },
            ).start()
        }
        ViewCompat.setOnApplyWindowInsetsListener(window.decorView) { _, insets ->
            latestInsets = insets
            publishPlatformInfo()
            insets
        }
        window.decorView.post { ViewCompat.requestApplyInsets(window.decorView) }
        window.decorView.viewTreeObserver.addOnGlobalLayoutListener {
            val frame = Rect()
            window.decorView.getWindowVisibleDisplayFrame(frame)
            val rawOccludedBottom = (window.decorView.height - frame.bottom).coerceAtLeast(0)
            if (occludedBaselinePx < 0) occludedBaselinePx = rawOccludedBottom
            if (rawOccludedBottom < occludedBaselinePx) occludedBaselinePx = rawOccludedBottom
            val occludedBottom = (rawOccludedBottom - occludedBaselinePx).coerceAtLeast(0)
            val keyboardThreshold = (32 * resources.displayMetrics.density).toInt()
            val visible = occludedBottom > keyboardThreshold
            if (fallbackKeyboardBottomPx != occludedBottom || fallbackKeyboardVisible != visible) {
                fallbackKeyboardBottomPx = occludedBottom
                fallbackKeyboardVisible = visible
                publishPlatformInfo()
            }
        }
        onBackPressedDispatcher.addCallback(this, object : OnBackPressedCallback(true) {
            override fun handleOnBackPressed() {
                if (store.consumesBack()) {
                    core.postKey("escape")
                } else {
                    isEnabled = false
                    onBackPressedDispatcher.onBackPressed()
                }
            }
        })
    }

    override fun onDestroy() {
        audio?.stop()
        super.onDestroy()
    }

    override fun onResume() {
        super.onResume()
        scenePhase = "active"
        publishPlatformInfo()
    }

    override fun onPause() {
        scenePhase = "inactive"
        publishPlatformInfo()
        super.onPause()
    }

    override fun onStop() {
        scenePhase = "background"
        publishPlatformInfo()
        super.onStop()
    }

    override fun onConfigurationChanged(newConfig: Configuration) {
        super.onConfigurationChanged(newConfig)
        publishPlatformInfo()
    }

    private fun publishPlatformInfo() {
        if (!::core.isInitialized) return
        val metrics = resources.displayMetrics
        val density = metrics.density
        val fontScale = resources.configuration.fontScale
        val systemBarsType = WindowInsetsCompat.Type.systemBars()
        val imeType = WindowInsetsCompat.Type.ime()
        val systemBars = latestInsets?.getInsets(systemBarsType)
        val ime = latestInsets?.getInsets(imeType)
        val useInsetsKeyboard = Build.VERSION.SDK_INT >= 30
        val keyboardVisible = if (useInsetsKeyboard) {
            latestInsets?.isVisible(imeType) == true
        } else {
            fallbackKeyboardVisible
        }

        fun dp(px: Int): Double = px / density.toDouble()
        val screen = JSONObject()
            .put("width", dp(metrics.widthPixels))
            .put("height", dp(metrics.heightPixels))
            .put("scale", density.toDouble())
        val safeArea = JSONObject()
            .put("top", dp(systemBars?.top ?: 0))
            .put("right", dp(systemBars?.right ?: 0))
            .put("bottom", dp(systemBars?.bottom ?: 0))
            .put("left", dp(systemBars?.left ?: 0))
        val rawKeyboardBottom = if (useInsetsKeyboard) ime?.bottom ?: 0 else fallbackKeyboardBottomPx
        // keyboard_bottom_inset is additional obstruction beyond the system
        // bottom safe inset; subtracting it prevents double-counting nav bars.
        val keyboardBottomInset = if (keyboardVisible) {
            dp(maxOf(0, rawKeyboardBottom - (systemBars?.bottom ?: 0)))
        } else {
            0.0
        }
        val keyboard = JSONObject()
            .put("visible", keyboardVisible)
            .put("bottom_inset", keyboardBottomInset)
        val root = JSONObject()
            .put("version", 1)
            .put("os", "android")
            .put("backend", "semantic")
            .put("host", "android-compose")
            .put("scene_phase", scenePhase)
            .put("screen", screen)
            .put("safe_area", safeArea)
            .put("keyboard", keyboard)
            .put("font_scale", fontScale.toDouble())
            .put(
                "reduce_motion",
                Settings.Global.getFloat(contentResolver, Settings.Global.ANIMATOR_DURATION_SCALE, 1f) == 0f,
            )
            .put("horizontal_size_class", if (dp(metrics.widthPixels) < 600.0) "compact" else "regular")
            .put("vertical_size_class", if (dp(metrics.heightPixels) < 600.0) "compact" else "regular")
            .put(
                "content_size_category",
                "font-scale-" + String.format(Locale.US, "%.2f", fontScale),
            )
        core.postPlatformInfo(root.toString())
    }
}

@Composable
private fun DengAppShell(store: MirrorStore) {
    MaterialTheme {
        Surface(Modifier.fillMaxSize()) {
            Box(Modifier.fillMaxSize().safeDrawingPadding()) {
                SemanticRoot(store)
            }
        }
    }
}
