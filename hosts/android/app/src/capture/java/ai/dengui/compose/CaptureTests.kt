package ai.dengui.compose

import ai.dengui.android.DengCore
import ai.dengui.android.DengUiScreen
import ai.dengui.android.debugActionRequests
import ai.dengui.android.debugPresentation
import ai.dengui.android.debugSetReducedMotion
import ai.dengui.android.debugViewPreferences
import android.app.Activity
import android.app.Instrumentation
import android.content.Context
import android.content.Intent
import android.content.res.Configuration
import android.graphics.Bitmap
import android.graphics.Rect
import android.os.Bundle
import android.os.SystemClock
import android.view.InputDevice
import android.view.MotionEvent
import android.view.accessibility.AccessibilityNodeInfo
import java.io.File
import java.util.Locale
import kotlin.math.roundToInt
import org.json.JSONArray
import org.json.JSONObject

private fun Context.request() = JSONObject(File(dataDir, "dengui-capture.json").readText())

class CaptureActivity : MainActivity() {
  @Volatile var screenID: String = ""
    private set

  override fun attachBaseContext(base: Context) {
    val request = base.request()
    val night = if (request.getBoolean("dark")) Configuration.UI_MODE_NIGHT_YES
      else Configuration.UI_MODE_NIGHT_NO
    val config = Configuration(base.resources.configuration)
    config.uiMode = (config.uiMode and Configuration.UI_MODE_NIGHT_MASK.inv()) or night
    if (!request.isNull("font_scale")) config.fontScale = request.getDouble("font_scale").toFloat()
    debugSetReducedMotion(request.getBoolean("reduce_motion"))
    val tag = request.getString("locale")
    if (tag.isNotEmpty()) config.setLocale(Locale.forLanguageTag(tag))
    val rtl = request.getBoolean("rtl")
    if (rtl || tag.isNotEmpty()) config.setLayoutDirection(if (rtl) Locale.forLanguageTag("ar") else Locale.ENGLISH)
    super.attachBaseContext(base.createConfigurationContext(config))
  }

  override fun observeScreen(core: DengCore<JSONObject>): (DengUiScreen) -> Unit =
    { screen -> screenID = screen.id }
}

class CaptureTests : Instrumentation() {
  private data class Control(val id: String, val rect: Rect, val enabled: Boolean, val tappable: Boolean)

  override fun onCreate(arguments: Bundle?) {
    super.onCreate(arguments)
    start()
  }

  override fun onStart() {
    try {
      capture()
      finish(Activity.RESULT_OK, Bundle())
    } catch (error: Throwable) {
      finish(Activity.RESULT_CANCELED, Bundle().apply {
        putString("failure", error.toString())
      })
    }
  }

  private fun controls(): List<Control> {
    val result = mutableListOf<Control>()
    val root = checkNotNull(uiAutomation.rootInActiveWindow) { "No foreground window" }
    check(root.packageName == targetContext.packageName) { "Capture lost foreground" }
    fun visit(node: AccessibilityNodeInfo) {
      val tag = node.viewIdResourceName
      val tagged = !tag.isNullOrEmpty() && "androidx.compose.ui.semantics.testTag" in node.availableExtraData
      val start = result.size
      for (i in 0 until node.childCount) node.getChild(i)?.let(::visit)
      if (!tagged || !node.isVisibleToUser) return
      val children = result.subList(start, result.size)
      val picker = children.isNotEmpty() && children.all { it.id.startsWith("$tag:") }
      if (!picker && !node.isClickable && !node.isEditable && !node.isCheckable && !node.isSelected) return
      val rect = Rect()
      node.getBoundsInScreen(rect)
      if (rect.isEmpty) return
      if (picker) children.clear()
      result.add(Control(tag, rect, node.isEnabled, !picker && !node.isEditable))
    }
    visit(root)
    return result
  }

  private fun settle() {
    waitForIdleSync()
    uiAutomation.waitForIdle(350L, 7000L)
    waitForIdleSync()
  }

  private fun stableControls(): List<Control> {
    var prior = controls()
    repeat(6) {
      SystemClock.sleep(120)
      val next = controls()
      if (next == prior) return next
      prior = next
    }
    error("Control frames are still moving")
  }

  private fun settledImage(): Bitmap {
    var image = checkNotNull(uiAutomation.takeScreenshot())
    repeat(10) {
      SystemClock.sleep(100)
      val next = checkNotNull(uiAutomation.takeScreenshot())
      val stable = image.sameAs(next)
      image.recycle()
      image = next
      if (stable) return image
    }
    return image
  }

  private fun tap(id: String) {
    val target = stableControls().singleOrNull { it.id == id }
    check(target != null && target.enabled && target.tappable) { "Expected one visible, enabled control with ID $id" }
    val down = SystemClock.uptimeMillis()
    for (action in listOf(MotionEvent.ACTION_DOWN, MotionEvent.ACTION_UP)) {
      val event = MotionEvent.obtain(down, SystemClock.uptimeMillis(), action,
        target.rect.exactCenterX(), target.rect.exactCenterY(), 0)
      event.source = InputDevice.SOURCE_TOUCHSCREEN
      try { sendPointerSync(event) } finally { event.recycle() }
      if (action == MotionEvent.ACTION_DOWN) SystemClock.sleep(32)
    }
    settle()
  }

  private fun capture() {
    val automation = uiAutomation
    automation.serviceInfo = automation.serviceInfo.apply {
      flags = flags or android.accessibilityservice.AccessibilityServiceInfo.FLAG_REPORT_VIEW_IDS
    }
    val taps = targetContext.request().getJSONArray("taps")
    val intent = Intent(targetContext, CaptureActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
    val activity = startActivitySync(intent) as CaptureActivity
    check(!activity.isInMultiWindowMode) { "Capture needs a full-screen emulator" }
    val deadline = SystemClock.uptimeMillis() + 10000L
    while (activity.screenID.isEmpty() && SystemClock.uptimeMillis() < deadline) SystemClock.sleep(32)
    check(activity.screenID.isNotEmpty()) { "No screen committed" }
    settle()
    val initial = debugActionRequests
    for (i in 0 until taps.length()) {
      val id = taps.getString(i)
      tap(id)
      check(debugActionRequests == initial + i + 1) { "Expected one activation of $id" }
    }
    val density = activity.resources.displayMetrics.density
    val frames = JSONArray()
    val visible = stableControls()
    for (control in visible) {
      val r = control.rect
      frames.put(JSONObject().put("id", control.id).put("enabled", control.enabled)
        .put("x", r.left / density).put("y", r.top / density)
        .put("width", r.width() / density).put("height", r.height() / density))
    }
    check(!activity.isInMultiWindowMode && !activity.isInPictureInPictureMode)
    val image = settledImage()
    check(visible == controls()) { "Controls changed while capturing the window" }
    check(uiAutomation.rootInActiveWindow?.packageName == targetContext.packageName)
    val config = activity.resources.configuration
    val dark = (config.uiMode and Configuration.UI_MODE_NIGHT_MASK) ==
      Configuration.UI_MODE_NIGHT_YES
    val (sheet, split) = checkNotNull(debugPresentation)
    val report = JSONObject(debugViewPreferences).put("ok", true).put("kind", "emulator")
      .put("sheet", sheet ?: JSONObject.NULL).put("split", split)
      .put("width", (image.width / density).roundToInt())
      .put("height", (image.height / density).roundToInt())
      .put("dark", dark).put("screen", activity.screenID).put("scale", density)
      .put("controls", frames).put("activations", debugActionRequests - initial)
    File(targetContext.filesDir, "dengui-window.png").outputStream().use {
      check(image.compress(Bitmap.CompressFormat.PNG, 100, it))
    }
    image.recycle()
    File(targetContext.filesDir, "dengui-report.json").writeText(report.toString())
    runOnMainSync { activity.finish() }
  }
}
