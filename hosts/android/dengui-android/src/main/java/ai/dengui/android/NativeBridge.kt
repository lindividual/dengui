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
  @JvmStatic external fun nativeSupportsBinary(): Boolean
  @JvmStatic external fun nativeSnapshotBin(): ByteArray?
  @JvmStatic external fun nativeDispatchBin(eventUtf8: ByteArray): ByteArray?
  @JvmStatic external fun nativeResolveBin(effectId: Int, resultUtf8: ByteArray): ByteArray?
  @JvmStatic external fun nativeSetEnvBin(envUtf8: ByteArray): ByteArray?
}
