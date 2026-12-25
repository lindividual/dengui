package ai.dengui.android

import androidx.compose.runtime.Immutable
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.runtime.staticCompositionLocalOf
import org.json.JSONObject

val LocalDengMotionEnabled = compositionLocalOf { true }

@Immutable
class DengMotionTheme(values: JSONObject = JSONObject()) {
  private fun ms(value: Int) = value.coerceIn(80, 800)
  val route = ms(values.optInt("route_ms", 340))
  val tab = ms(values.optInt("tab_ms", 240))
  val card = ms(values.optInt("card_ms", 420))
  val fade = ms(values.optInt("fade_ms", 220))
  val press = values.optInt("press_ms", 75).coerceIn(30, 200)
  val release = ms(values.optInt("release_ms", 320))
  val pressScale = values.optInt("press_percent", 96).coerceIn(90, 100) / 100f
  val parallax = values.optInt("parallax_percent", 26).coerceIn(0, 50) / 100f
  val corner = values.optInt("corner", 22).coerceIn(0, 64)

  override fun equals(other: Any?): Boolean =
    this === other || (
      other is DengMotionTheme &&
        route == other.route &&
        tab == other.tab &&
        card == other.card &&
        fade == other.fade &&
        press == other.press &&
        release == other.release &&
        pressScale == other.pressScale &&
        parallax == other.parallax &&
        corner == other.corner
      )

  override fun hashCode(): Int {
    var result = route
    result = 31 * result + tab
    result = 31 * result + card
    result = 31 * result + fade
    result = 31 * result + press
    result = 31 * result + release
    result = 31 * result + pressScale.hashCode()
    result = 31 * result + parallax.hashCode()
    result = 31 * result + corner
    return result
  }
}

val LocalDengMotionTheme = staticCompositionLocalOf { DengMotionTheme() }
