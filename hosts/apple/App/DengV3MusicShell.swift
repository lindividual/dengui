import Foundation
import SwiftUI

private func takeV3MoonbitString(_ ptr: UnsafePointer<UInt16>?) -> String {
  guard let ptr else { return "" }
  let count = Int(deng_moonbit_string_len(ptr))
  let str = String(utf16CodeUnits: ptr, count: count)
  moonbit_decref(UnsafeMutablePointer(mutating: ptr))
  return str
}

private func makeV3MoonbitString(_ str: String) -> moonbit_string_t? {
  let units = Array(str.utf16)
  guard let ptr = moonbit_make_string_raw(Int32(units.count)) else { return nil }
  for (i, u) in units.enumerated() {
    ptr[i] = u
  }
  return ptr
}

@MainActor
private var dengV3NativeInitialized = false

@MainActor
public func makeNativeMusicHost() -> DengV3BridgeHost {
  if !dengV3NativeInitialized {
    dengV3NativeInitialized = true
    moonbit_init()
    deng_setup()
  }
  return DengV3BridgeHost(
    snapshot: {
      takeV3MoonbitString(deng_snapshot())
    },
    dispatch: { eventJson in
      guard let ptr = makeV3MoonbitString(eventJson) else {
        return "{\"error\":\"string allocation failed\"}"
      }
      defer { moonbit_decref(ptr) }
      return takeV3MoonbitString(deng_dispatch(ptr))
    },
    resolve: { effectId, resultJson in
      guard let ptr = makeV3MoonbitString(resultJson) else {
        return "{\"error\":\"string allocation failed\"}"
      }
      defer { moonbit_decref(ptr) }
      return takeV3MoonbitString(deng_resolve(effectId, ptr))
    },
    setEnv: { envJson in
      guard let ptr = makeV3MoonbitString(envJson) else {
        return "{\"error\":\"string allocation failed\"}"
      }
      defer { moonbit_decref(ptr) }
      return takeV3MoonbitString(deng_set_env(ptr))
    },
    reset: {
      guard let ptr = makeV3MoonbitString("{\"cmd\":\"reset\"}") else {
        return "{\"error\":\"string allocation failed\"}"
      }
      defer { moonbit_decref(ptr) }
      return takeV3MoonbitString(deng_debug(ptr))
    }
  )
}

/// Native 60fps SwiftUI Canvas equalizer mounted into MoonBit's `CustomSlot("audio_waveform")`.
public struct DengMusicWaveformView: View {
  private let barCount = 28

  public init() {}

  public var body: some View {
    TimelineView(.animation(minimumInterval: 1.0 / 60.0)) { timeline in
      let t = timeline.date.timeIntervalSinceReferenceDate
      ZStack(alignment: .topTrailing) {
        Canvas { context, size in
          let spacing: CGFloat = 4
          let totalSpacing = spacing * CGFloat(barCount - 1)
          let barWidth = max(3, (size.width - 24 - totalSpacing) / CGFloat(barCount))
          let startX: CGFloat = 12
          let maxHeight = max(8, size.height - 16)

          for i in 0..<barCount {
            let phase = Double(i) * 0.42
            let wave = 0.5 + 0.5 * sin(t * 4.4 + phase) * cos(t * 2.1 - phase * 0.6)
            let h = max(6, maxHeight * CGFloat(0.2 + 0.8 * wave))
            let x = startX + CGFloat(i) * (barWidth + spacing)
            let y = (size.height - h) / 2.0
            let rect = CGRect(x: x, y: y, width: barWidth, height: h)
            let path = Path(roundedRect: rect, cornerRadius: barWidth / 2.0)
            context.fill(
              path,
              with: .linearGradient(
                Gradient(colors: [
                  Color(red: 0.98, green: 0.14, blue: 0.23),
                  Color(red: 0.99, green: 0.55, blue: 0.62),
                ]),
                startPoint: CGPoint(x: rect.midX, y: rect.minY),
                endPoint: CGPoint(x: rect.midX, y: rect.maxY)
              )
            )
          }
        }
        Text("Spatial Audio · Native SwiftUI Slot")
          .font(.system(size: 10, weight: .semibold))
          .foregroundStyle(Color(red: 0.99, green: 0.64, blue: 0.68))
          .padding(.horizontal, 8)
          .padding(.vertical, 4)
      }
      .frame(maxWidth: .infinity, minHeight: 64, maxHeight: 64)
      .background(Color(red: 0.07, green: 0.09, blue: 0.15))
      .clipShape(RoundedRectangle(cornerRadius: 10))
    }
  }
}

public struct DengMusicRootView: View {
  @ObservedObject private var host: DengV3BridgeHost
  @Environment(\.colorScheme) private var colorScheme
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var lastEnvKey = ""

  public init(host: DengV3BridgeHost) {
    self.host = host
  }

  private func syncEnv(_ size: CGSize) {
    let w = max(1, Int(size.width.rounded()))
    let h = max(1, Int(size.height.rounded()))
    let sizeClass = w < 600 ? "compact" : "regular"
    let scheme = colorScheme == .dark ? "dark" : "light"
    let locale = Locale.current.identifier
    let key = "\(w)x\(h):\(sizeClass):\(scheme):\(reduceMotion):\(locale)"
    guard key != lastEnvKey else { return }
    lastEnvKey = key
    try? host.setEnv(
      viewportWidth: w,
      viewportHeight: h,
      horizontalSizeClass: sizeClass,
      colorScheme: scheme,
      reduceMotion: reduceMotion,
      locale: locale
    )
  }

  public var body: some View {
    GeometryReader { proxy in
      ScrollView(.vertical) {
        DengV3HostView(host: host) { slotKind, _ in
          if slotKind == "audio_waveform" {
            return AnyView(DengMusicWaveformView())
          }
          return AnyView(EmptyView())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
      }
      .background(Color.white)
      .onAppear {
        if host.store.rev == 0 {
          try? host.start()
        }
        syncEnv(proxy.size)
      }
      .onChange(of: proxy.size) { _, newSize in
        syncEnv(newSize)
      }
      .onChange(of: colorScheme) { _, _ in
        syncEnv(proxy.size)
      }
      .onChange(of: reduceMotion) { _, _ in
        syncEnv(proxy.size)
      }
    }
  }
}
