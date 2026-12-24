import AVFoundation
import Foundation
import Photos
import Security
import UserNotifications

typealias AppleSignInPlugin = DengAppleSignInPlugin
typealias GoogleSignInPlugin = DengGoogleSignInPlugin
typealias PhotoPickerPlugin = DengPhotoPickerPlugin
typealias StoreKitPlugin = DengStoreKitPlugin
typealias PermissionPlugin = DengPermissionPlugin
typealias BiometricsPlugin = DengBiometricsPlugin
typealias SharePlugin = DengSharePlugin
typealias FilePickerPlugin = DengFilePickerPlugin
typealias NotificationsPlugin = DengNotificationsPlugin

enum HostCapabilities {
  static func ok(_ value: JSONValue) -> JSONValue {
    .object(["ok": .bool(true), "value": value])
  }

  static func error(code: String, message: String, retryable: Bool = false) -> JSONValue {
    .object([
      "ok": .bool(false),
      "error": .object([
        "code": .string(code),
        "message": .string(message),
        "retryable": .bool(retryable),
      ]),
    ])
  }

  static func error(code: DengCapabilityErrorCode, message: String, retryable: Bool = false) -> JSONValue {
    error(code: code.rawValue, message: message, retryable: retryable)
  }

  static func unsupported(_ kind: String) -> JSONValue {
    error(code: .unsupported, message: "capability not registered: \(kind)", retryable: false)
  }
}

enum AppleKeychainStorage {
  private static let service = Bundle.main.bundleIdentifier ?? "ai.dengui.secure-storage"

  static func get(key: String) -> JSONValue {
    let query: [String: Any] = [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: service,
      kSecAttrAccount as String: key,
      kSecReturnData as String: true,
      kSecMatchLimit as String: kSecMatchLimitOne,
    ]
    var item: CFTypeRef?
    let status = SecItemCopyMatching(query as CFDictionary, &item)
    if status == errSecItemNotFound {
      return HostCapabilities.ok(.object(["found": .bool(false), "value": .null]))
    }
    guard status == errSecSuccess, let data = item as? Data,
          let value = String(data: data, encoding: .utf8) else {
      return HostCapabilities.error(code: "io_error", message: "keychain read failed (\(status))")
    }
    return HostCapabilities.ok(.object(["found": .bool(true), "value": .string(value)]))
  }

  static func set(key: String, value: String) -> JSONValue {
    let data = Data(value.utf8)
    let query: [String: Any] = [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: service,
      kSecAttrAccount as String: key,
    ]
    let attrs: [String: Any] = [
      kSecValueData as String: data,
      kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
    ]
    let updateStatus = SecItemUpdate(query as CFDictionary, attrs as CFDictionary)
    if updateStatus == errSecSuccess {
      return HostCapabilities.ok(.object(["saved": .bool(true)]))
    }
    var insertQuery = query
    for (k, v) in attrs { insertQuery[k] = v }
    let addStatus = SecItemAdd(insertQuery as CFDictionary, nil)
    guard addStatus == errSecSuccess else {
      return HostCapabilities.error(code: "io_error", message: "keychain write failed (\(addStatus))")
    }
    return HostCapabilities.ok(.object(["saved": .bool(true)]))
  }

  static func remove(key: String) -> JSONValue {
    let query: [String: Any] = [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: service,
      kSecAttrAccount as String: key,
    ]
    let status = SecItemDelete(query as CFDictionary)
    if status == errSecSuccess || status == errSecItemNotFound {
      return HostCapabilities.ok(.object(["removed": .bool(true)]))
    }
    return HostCapabilities.error(code: "io_error", message: "keychain delete failed (\(status))")
  }
}

enum HostPlugins {
  static func registerSecureStorage(on runtime: EffectRuntime) {
    runtime.register(kind: DengCapabilityKinds.secureStorageGet) { payload in
      guard let key = payload["key"]?.stringValue, !key.isEmpty else {
        return HostCapabilities.error(code: .invalidInput, message: "missing key")
      }
      return AppleKeychainStorage.get(key: key)
    }

    runtime.register(kind: DengCapabilityKinds.secureStorageSet) { payload in
      guard let key = payload["key"]?.stringValue, !key.isEmpty,
            let value = payload["value"]?.stringValue else {
        return HostCapabilities.error(code: .invalidInput, message: "missing key or value")
      }
      return AppleKeychainStorage.set(key: key, value: value)
    }

    runtime.register(kind: DengCapabilityKinds.secureStorageRemove) { payload in
      guard let key = payload["key"]?.stringValue, !key.isEmpty else {
        return HostCapabilities.error(code: .invalidInput, message: "missing key")
      }
      return AppleKeychainStorage.remove(key: key)
    }
  }

  static func registerPermissions(
    on runtime: EffectRuntime,
    plugin: (any PermissionPlugin)? = nil
  ) {
    runtime.register(kind: DengCapabilityKinds.permissionCheck) { payload in
      guard let plugin else {
        return HostCapabilities.unsupported(DengCapabilityKinds.permissionCheck)
      }
      guard let permission = payload["permission"]?.stringValue, !permission.isEmpty else {
        return HostCapabilities.error(code: .invalidInput, message: "missing permission")
      }
      return await plugin.check(permission: permission)
    }

    runtime.register(kind: DengCapabilityKinds.permissionRequest) { payload in
      guard let plugin else {
        return HostCapabilities.unsupported(DengCapabilityKinds.permissionRequest)
      }
      guard let permission = payload["permission"]?.stringValue, !permission.isEmpty else {
        return HostCapabilities.error(code: .invalidInput, message: "missing permission")
      }
      return await plugin.request(permission: permission)
    }
  }

  static func registerExtendedCapabilities(
    on runtime: EffectRuntime,
    biometrics: (any BiometricsPlugin)? = nil,
    share: (any SharePlugin)? = nil,
    filePicker: (any FilePickerPlugin)? = nil,
    notifications: (any NotificationsPlugin)? = nil
  ) {
    runtime.register(kind: DengCapabilityKinds.biometricsAuthenticate) { payload in
      guard let plugin = biometrics else {
        return HostCapabilities.unsupported(DengCapabilityKinds.biometricsAuthenticate)
      }
      guard let reason = payload["reason"]?.stringValue, !reason.isEmpty else {
        return HostCapabilities.error(code: .invalidInput, message: "missing reason")
      }
      let allowFallback = payload["allow_fallback"]?.boolValue
      return await plugin.authenticate(reason: reason, allowFallback: allowFallback)
    }

    runtime.register(kind: DengCapabilityKinds.shareSheet) { payload in
      guard let plugin = share else {
        return HostCapabilities.unsupported(DengCapabilityKinds.shareSheet)
      }
      return await plugin.share(
        text: payload["text"]?.stringValue,
        url: payload["url"]?.stringValue,
        title: payload["title"]?.stringValue
      )
    }

    runtime.register(kind: DengCapabilityKinds.filePickerPick) { payload in
      guard let plugin = filePicker else {
        return HostCapabilities.unsupported(DengCapabilityKinds.filePickerPick)
      }
      return await plugin.pick(
        mimeTypes: payload["mime_types"]?.stringValue,
        multiple: payload["multiple"]?.boolValue
      )
    }

    runtime.register(kind: DengCapabilityKinds.notificationsSchedule) { payload in
      guard let plugin = notifications else {
        return HostCapabilities.unsupported(DengCapabilityKinds.notificationsSchedule)
      }
      guard let id = payload["id"]?.stringValue, !id.isEmpty,
            let title = payload["title"]?.stringValue, !title.isEmpty else {
        return HostCapabilities.error(code: .invalidInput, message: "missing id or title")
      }
      let delayMs = payload["delay_ms"]?.doubleValue.map { Int($0) }
      return await plugin.schedule(
        id: id,
        title: title,
        body: payload["body"]?.stringValue,
        delayMs: delayMs
      )
    }

    runtime.register(kind: DengCapabilityKinds.notificationsCancel) { payload in
      guard let plugin = notifications else {
        return HostCapabilities.unsupported(DengCapabilityKinds.notificationsCancel)
      }
      guard let id = payload["id"]?.stringValue, !id.isEmpty else {
        return HostCapabilities.error(code: .invalidInput, message: "missing id")
      }
      return await plugin.cancel(id: id)
    }
  }

  static func register(
    on runtime: EffectRuntime,
    appleSignIn: (any AppleSignInPlugin)? = nil,
    googleSignIn: (any GoogleSignInPlugin)? = nil,
    photoPicker: (any PhotoPickerPlugin)? = nil,
    storeKit: (any StoreKitPlugin)? = nil,
    permissions: (any PermissionPlugin)? = nil,
    biometrics: (any BiometricsPlugin)? = nil,
    share: (any SharePlugin)? = nil,
    filePicker: (any FilePickerPlugin)? = nil,
    notifications: (any NotificationsPlugin)? = nil
  ) {
    registerPermissions(on: runtime, plugin: permissions)
    registerExtendedCapabilities(
      on: runtime,
      biometrics: biometrics,
      share: share,
      filePicker: filePicker,
      notifications: notifications
    )

    runtime.register(kind: DengCapabilityKinds.authAppleSignin) { _ in
      guard let plugin = appleSignIn else {
        return HostCapabilities.unsupported(DengCapabilityKinds.authAppleSignin)
      }
      return await plugin.signIn()
    }

    runtime.register(kind: DengCapabilityKinds.authGoogleSignin) { _ in
      guard let plugin = googleSignIn else {
        return HostCapabilities.unsupported(DengCapabilityKinds.authGoogleSignin)
      }
      return await plugin.signIn()
    }

    runtime.register(kind: DengCapabilityKinds.photosPick) { _ in
      guard let plugin = photoPicker else {
        return HostCapabilities.unsupported(DengCapabilityKinds.photosPick)
      }
      return await plugin.pickPhoto()
    }

    runtime.register(kind: DengCapabilityKinds.iapPurchase) { payload in
      guard let plugin = storeKit else {
        return HostCapabilities.unsupported(DengCapabilityKinds.iapPurchase)
      }
      guard let productId = payload["product_id"]?.stringValue, !productId.isEmpty else {
        return HostCapabilities.error(code: .invalidInput, message: "missing product_id")
      }
      return await plugin.purchase(productId: productId)
    }
  }
}

struct AppleSystemPermissions: PermissionPlugin {
  private static func mapAVStatus(_ status: AVAuthorizationStatus) -> String {
    switch status {
    case .authorized: return "granted"
    case .denied: return "denied"
    case .restricted: return "restricted"
    case .notDetermined: return "undetermined"
    @unknown default: return "undetermined"
    }
  }

  private static func mapPhotoStatus(_ status: PHAuthorizationStatus) -> String {
    switch status {
    case .authorized, .limited: return "granted"
    case .denied: return "denied"
    case .restricted: return "restricted"
    case .notDetermined: return "undetermined"
    @unknown default: return "undetermined"
    }
  }

  func check(permission: String) async -> JSONValue {
    switch permission {
    case "camera":
      let status = Self.mapAVStatus(AVCaptureDevice.authorizationStatus(for: .video))
      return HostCapabilities.ok(.object(["status": .string(status)]))
    case "microphone":
      let status = Self.mapAVStatus(AVCaptureDevice.authorizationStatus(for: .audio))
      return HostCapabilities.ok(.object(["status": .string(status)]))
    case "photos":
      let status = Self.mapPhotoStatus(PHPhotoLibrary.authorizationStatus(for: .readWrite))
      return HostCapabilities.ok(.object(["status": .string(status)]))
    case "notifications":
      guard Bundle.main.bundleURL.pathExtension == "app" else {
        return HostCapabilities.error(code: .unavailable, message: "UNUserNotificationCenter requires an app bundle")
      }
      let settings = await UNUserNotificationCenter.current().notificationSettings()
      let status: String
      switch settings.authorizationStatus {
      case .authorized, .provisional, .ephemeral: status = "granted"
      case .denied: status = "denied"
      case .notDetermined: status = "undetermined"
      @unknown default: status = "undetermined"
      }
      return HostCapabilities.ok(.object(["status": .string(status)]))
    default:
      return HostCapabilities.unsupported("permission.\(permission)")
    }
  }

  func request(permission: String) async -> JSONValue {
    switch permission {
    case "camera":
      let granted = await AVCaptureDevice.requestAccess(for: .video)
      return HostCapabilities.ok(.object(["status": .string(granted ? "granted" : "denied")]))
    case "microphone":
      let granted = await AVCaptureDevice.requestAccess(for: .audio)
      return HostCapabilities.ok(.object(["status": .string(granted ? "granted" : "denied")]))
    case "photos":
      let raw = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
      return HostCapabilities.ok(.object(["status": .string(Self.mapPhotoStatus(raw))]))
    case "notifications":
      guard Bundle.main.bundleURL.pathExtension == "app" else {
        return HostCapabilities.error(code: .unavailable, message: "UNUserNotificationCenter requires an app bundle")
      }
      do {
        let granted = try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .badge, .sound])
        return HostCapabilities.ok(.object(["status": .string(granted ? "granted" : "denied")]))
      } catch {
        return HostCapabilities.error(code: .ioError, message: error.localizedDescription)
      }
    default:
      return HostCapabilities.unsupported("permission.\(permission)")
    }
  }
}
