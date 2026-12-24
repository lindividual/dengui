package ai.dengui.android

val debugActionRequests: Int get() = dengActionRequests

val debugPresentation: Pair<String?, Boolean>? get() = dengPresentation

fun debugSetReducedMotion(reduced: Boolean) { dengCaptureReduceMotion = reduced }

val debugViewPreferences: Map<String, Any>
  get() = checkNotNull(dengCaptureViewport).let {
    mapOf("font_scale" to it.fontScale, "reduce_motion" to it.reduceMotion, "locale" to it.locale, "rtl" to it.rtl)
  }
