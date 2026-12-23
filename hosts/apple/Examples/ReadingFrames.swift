import Foundation
#if os(macOS)
import AppKit
import QuartzCore
#else
import UIKit
#endif

// Only linked into dedicated benchmark apps. All times are
// monotonic milliseconds relative to the beginning of the sampling window.
@MainActor
final class ReadingFrames: NSObject {
  private var origin: CFTimeInterval?
  private var ticks = [Double]()
  private var callbacks = [Double]()
  private var views = [[Double]]()

  @objc private func tick(_ link: CADisplayLink) {
    guard let origin, link.timestamp >= origin else { return }
    callbacks.append((CACurrentMediaTime() - origin) * 1000)
    ticks.append((link.timestamp - origin) * 1000)
  }

  func updated(_ screen: DengUiScreen) {
    guard let origin else { return }
    let time = (CACurrentMediaTime() - origin) * 1000
    guard let items = screen.sections.first?.items,
          let reading = items.first(where: { if case .row("reading", _, _, _, _, _, _, _, _, _, _) = $0 { true } else { false } }),
          case .row(_, .literal(let label), _, _, _, _, _, _, _, _, _) = reading,
          let stat = items.first(where: { if case .row("stats-value-1", _, _, _, _, _, _, _, _, _, _) = $0 { true } else { false } }),
          case .row(_, .literal(let count), _, _, _, _, _, _, _, _, _) = stat,
          let entries = Double(count), label == "\(Int(entries) * 10) pages" else { return }
    if entries > 0 && views.last?.first != entries { views.append([entries, time]) }
  }

  func measure(_ core: DengCore<JSONValue>) async {
    #if os(macOS)
    defer { NSApp.terminate(nil) }
    #endif
    guard let token = ProcessInfo.processInfo.environment["DENGUI_FRAME_RUN"] else { return }
    let clock = ContinuousClock()
    do {
      try await clock.sleep(for: .seconds(1))
      #if os(macOS)
      guard let window = NSApp.windows.first(where: { $0.isVisible && $0.canBecomeMain }) else { return }
      let display = window.displayLink(target: self, selector: #selector(tick))
      let platform = "macos"
      let os = ProcessInfo.processInfo.operatingSystemVersionString
      let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
      let url = Bundle.main.bundleURL.deletingLastPathComponent().appending(path: "frames.json")
      #else
      let display = CADisplayLink(target: self, selector: #selector(tick))
      let platform = "ios"
      let os = UIDevice.current.systemVersion
      let reduceMotion = UIAccessibility.isReduceMotionEnabled
      let url = URL.documentsDirectory.appending(path: "frames.json")
      #endif
      defer { display.invalidate(); origin = nil }
      var events = [[Double]]()
      // Sample the same window and display link with no events first. Link
      // timestamps and main-thread callback arrivals are separate observations.
      let idleStart = CACurrentMediaTime()
      origin = idleStart
      let idleCPU = clock_gettime_nsec_np(CLOCK_PROCESS_CPUTIME_ID)
      display.add(to: .main, forMode: .common)
      try await clock.sleep(for: .milliseconds(4400))
      let idle: [String: Any] = [
        "ticks": ticks, "callbacks": callbacks, "wallMs": (CACurrentMediaTime() - idleStart) * 1000,
        "cpuMs": Double(clock_gettime_nsec_np(CLOCK_PROCESS_CPUTIME_ID) - idleCPU) / 1e6,
      ]
      ticks = []
      callbacks = []
      let begin = clock.now
      let start = CACurrentMediaTime()
      origin = start
      let liveCPU = clock_gettime_nsec_np(CLOCK_PROCESS_CPUTIME_ID)
      for i in 1...40 {
        try await clock.sleep(until: begin + .milliseconds(i * 100))
        let before = CACurrentMediaTime()
        core.dispatchJSON(#"{"event":"Log"}"#)
        let after = CACurrentMediaTime()
        events.append([(before - start) * 1000, (after - before) * 1000,
                       core.viewModel["entries"]?.doubleValue ?? -1,
                       core.viewModel["pages"]?.doubleValue ?? -1])
      }
      try await clock.sleep(for: .milliseconds(400))
      let wallMs = (CACurrentMediaTime() - start) * 1000
      let cpuMs = Double(clock_gettime_nsec_np(CLOCK_PROCESS_CPUTIME_ID) - liveCPU) / 1e6
      let environment = core.handleDebugCommand(#"{"cmd":"env"}"#)
      let state = try JSONSerialization.jsonObject(with: Data(environment.utf8)) as? [String: Any]
      let result: [String: Any] = [
        "platform": platform, "run": token, "events": events, "ticks": ticks, "views": views,
        "idle": idle, "callbacks": callbacks, "cpuMs": cpuMs, "wallMs": wallMs,
        "os": os, "reduceMotion": reduceMotion, "env": state?["env"] ?? NSNull(),
      ]
      try JSONSerialization.data(withJSONObject: result).write(to: url, options: .atomic)
    } catch {
      print("Reader frame probe interrupted", error)
    }
  }
}
