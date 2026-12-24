import SwiftUI

@main
@MainActor
struct ReadingApp: App {
  private let app: DenguiApplication
  private var core: DengCore<JSONValue> { app.core }
  private let sample = ProcessInfo.processInfo.arguments.contains("--sample-history")
  #if DENGUI_READING_FRAMES
  private let frames = ReadingFrames()
  @ObservedObject private var journal: DengScreenBox
  #endif

  init() {
    let application = DenguiApplication(slice: "journal")
    app = application
    #if DENGUI_READING_FRAMES
    _journal = ObservedObject(wrappedValue: application.screenBox)
    #endif
    if sample {
      core.start()
      core.dispatchJSON(#"{"event":"LoadExample"}"#)
    }
  }

  var body: some Scene {
    #if os(macOS)
    // One bridge instance per process. Reopening this window keeps its journal.
    Window("Reading Journal", id: "journal") {
      content.frame(minWidth: 340, minHeight: 440)
    }
    .defaultSize(width: 940, height: 740)
    #else
    WindowGroup {
      #if DENGUI_READING_UI_TEST
      if ProcessInfo.processInfo.arguments.contains("--inventory-test") {
        InventoryTestView()
      } else {
        content
      }
      #else
      content
      #endif
    }
    #endif
  }

  private var content: some View {
    DenguiView(app, initialSheetID: sample ? "history" : nil)
    #if DENGUI_READING_WINDOW_TEST
    .task { await ReadingWindowTests.run(core, journal: app.screenBox) }
    #endif
    #if DENGUI_READING_FRAMES
    .onChange(of: journal.screen) { _, screen in frames.updated(screen) }
    .task { await frames.measure(core) }
    #endif
    #if DENGUI_READING_UI_TEST
    .task {
      guard ProcessInfo.processInfo.arguments.contains("--log-burst") else { return }
      for _ in 0..<40 {
        do { try await Task.sleep(for: .milliseconds(100)) }
        catch { return }
        core.dispatchJSON(#"{"event":"Log"}"#)
      }
    }
    #endif
  }
}
