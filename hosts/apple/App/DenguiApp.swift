import SwiftUI
#if DENGUI_IOS_CAPTURE && targetEnvironment(simulator)
import Combine
import UIKit
#endif

@main
@MainActor
struct DenguiApp: App {
  private let app = DenguiApplication(
    slice: Bundle.main.object(forInfoDictionaryKey: "DenguiSlice") as? String ?? "main"
  )

  init() {
    app.start()
  }

  var body: some Scene {
    #if os(macOS)
    let title = Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String ?? ""
    Window(title, id: "main") {
      DenguiView(app).frame(minWidth: 320, minHeight: 320)
    }.defaultSize(width: 940, height: 740)
    #elseif DENGUI_IOS_CAPTURE && targetEnvironment(simulator)
    WindowGroup {
      let env = ProcessInfo.processInfo.environment
      let size = env["DENGUI_CAPTURE_FONT_SCALE"].flatMap(Double.init).flatMap(closestTextSize)
      CaptureScene(app: app, requestedSize: size)
        .transformEnvironment(\.dynamicTypeSize) { if let size { $0 = size } }
        .dengCapturePreferences(
          env["DENGUI_CAPTURE_LOCALE"] ?? "", rtl: env["DENGUI_CAPTURE_RTL"] == "1",
          reduceMotion: env["DENGUI_CAPTURE_REDUCE_MOTION"] == "1"
        )
    }
    #else
    WindowGroup { DenguiView(app) }
    #endif
  }
}

#if DENGUI_IOS_CAPTURE && targetEnvironment(simulator)
// Dynamic Type has discrete steps. Choose by the system's real body metrics
// and verify the applied category inside the SwiftUI tree.
@MainActor private func closestTextSize(_ requested: Double) -> DynamicTypeSize? {
  DynamicTypeSize.allCases.min {
    abs(DengFontScale.ratio(for: $0) - requested) < abs(DengFontScale.ratio(for: $1) - requested)
  }
}

// Report what SwiftUI actually applied, including an appearance override.
private struct CaptureScene: View {
  let app: DenguiApplication
  let requestedSize: DynamicTypeSize?
  @Environment(\.dynamicTypeSize) private var size
  @Environment(\.colorScheme) private var scheme

  var body: some View {
    DenguiView(app).onReceive(app.screenBox.$screen.combineLatest(dengCapturedActions, dengCapturePresentation)) {
      screen, count, presentation in
      guard !screen.id.isEmpty, !presentation.locale.isEmpty,
            requestedSize == nil || size == requestedSize else { return }
      let data: [String: Any] = [
        "screen": screen.id, "dark": scheme == .dark, "activations": count,
        "locale": presentation.locale, "rtl": presentation.rtl,
        "font_scale": presentation.fontScale, "reduce_motion": presentation.reduceMotion,
        "dynamic_type": UIContentSizeCategory(size).rawValue,
        "sheet": presentation.sheet as Any? ?? NSNull(), "split": presentation.split
      ]
      let file = URL.documentsDirectory.appending(path: "dengui-screen.json")
      try? JSONSerialization.data(withJSONObject: data).write(to: file, options: .atomic)
    }
  }
}
#endif
