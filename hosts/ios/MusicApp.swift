import SwiftUI

@main
struct MusicIOSApp: App {
  @StateObject private var host: DengV3BridgeHost = makeNativeMusicHost()

  var body: some Scene {
    WindowGroup {
      DengMusicRootView(host: host)
        .onAppear {
          if host.store.rev == 0 {
            try? host.start()
          }
        }
    }
  }
}
