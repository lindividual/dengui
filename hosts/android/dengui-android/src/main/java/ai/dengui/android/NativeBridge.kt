package ai.dengui.android

object NativeBridge {
  init {
    System.loadLibrary("deng_core")
  }

  @JvmStatic external fun nativeSetup()
  @JvmStatic external fun nativeSnapshot(): String
  @JvmStatic external fun nativeDispatch(eventJson: String): String
  @JvmStatic external fun nativeResolve(effectId: Int, resultJson: String): String
  @JvmStatic external fun nativeSetEnv(envJson: String): String
  @JvmStatic external fun nativeDebug(commandJson: String): String
}
