import Foundation

protocol AppleSignInPlugin: Sendable {
  func signIn() async -> JSONValue
}

protocol GoogleSignInPlugin: Sendable {
  func signIn() async -> JSONValue
}

protocol PhotoPickerPlugin: Sendable {
  func pickPhoto() async -> JSONValue
}

protocol StoreKitPlugin: Sendable {
  func purchase(productId: String) async -> JSONValue
}

enum HostPlugins {
  static func register(
    on runtime: EffectRuntime,
    appleSignIn: (any AppleSignInPlugin)? = nil,
    googleSignIn: (any GoogleSignInPlugin)? = nil,
    photoPicker: (any PhotoPickerPlugin)? = nil,
    storeKit: (any StoreKitPlugin)? = nil
  ) {
    runtime.register(kind: "auth.apple_signin") { _ in
      if let plugin = appleSignIn {
        return await plugin.signIn()
      }
      return .object([
        "ok": .bool(true),
        "provider": .string("apple"),
        "email": .string("apple.user@madolumo.com"),
      ])
    }

    runtime.register(kind: "auth.google_signin") { _ in
      if let plugin = googleSignIn {
        return await plugin.signIn()
      }
      return .object([
        "ok": .bool(true),
        "provider": .string("google"),
        "email": .string("google.user@madolumo.com"),
      ])
    }

    runtime.register(kind: "photos.pick") { _ in
      if let plugin = photoPicker {
        return await plugin.pickPhoto()
      }
      let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("madolumo-sample.txt")
      if !FileManager.default.fileExists(atPath: tmp.path) {
        try? Data("sample-photo-payload".utf8).write(to: tmp)
      }
      return .object([
        "ok": .bool(true),
        "path": .string(tmp.path),
      ])
    }

    runtime.register(kind: "iap.purchase") { payload in
      let productId = payload["product_id"]?.stringValue ?? "madolumo.pro.monthly"
      if let plugin = storeKit {
        return await plugin.purchase(productId: productId)
      }
      return .object([
        "ok": .bool(true),
        "product_id": .string(productId),
      ])
    }
  }
}
