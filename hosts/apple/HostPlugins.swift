import AVFoundation
import Foundation
import LocalAuthentication
import Photos
import Security
import UserNotifications
#if os(macOS)
import AppKit
#else
import UIKit
#endif

typealias AppleSignInPlugin = DengAppleSignInPlugin
typealias GoogleSignInPlugin = DengGoogleSignInPlugin
typealias PhotoPickerPlugin = DengPhotoPickerPlugin
typealias StoreKitPlugin = DengStoreKitPlugin
typealias PermissionPlugin = DengPermissionPlugin
typealias BiometricsPlugin = DengBiometricsPlugin
typealias SharePlugin = DengSharePlugin
typealias FilePickerPlugin = DengFilePickerPlugin
typealias NotificationsPlugin = DengNotificationsPlugin
typealias ClipboardReadPlugin = DengClipboardReadPlugin
typealias UrlOpenerPlugin = DengUrlOpenerPlugin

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
    DengCapabilityRegistrar.registerPermissionPlugin(on: runtime, plugin: plugin)
  }

  static func registerExtendedCapabilities(
    on runtime: EffectRuntime,
    biometrics: (any BiometricsPlugin)? = nil,
    share: (any SharePlugin)? = nil,
    filePicker: (any FilePickerPlugin)? = nil,
    notifications: (any NotificationsPlugin)? = nil
  ) {
    DengCapabilityRegistrar.registerBiometricsPlugin(on: runtime, plugin: biometrics)
    DengCapabilityRegistrar.registerSharePlugin(on: runtime, plugin: share)
    DengCapabilityRegistrar.registerFilePickerPlugin(on: runtime, plugin: filePicker)
    DengCapabilityRegistrar.registerNotificationsPlugin(on: runtime, plugin: notifications)
  }

  static func registerSystemDefaults(on runtime: EffectRuntime) {
    registerSecureStorage(on: runtime)
    registerPermissions(on: runtime, plugin: AppleSystemPermissions())
    DengCapabilityRegistrar.registerBiometricsPlugin(on: runtime, plugin: AppleBiometricsPlugin())
    DengCapabilityRegistrar.registerNotificationsPlugin(on: runtime, plugin: AppleNotificationsPlugin())
    DengCapabilityRegistrar.registerClipboardReadPlugin(on: runtime, plugin: AppleClipboardReadPlugin())
    DengCapabilityRegistrar.registerUrlOpenerPlugin(on: runtime, plugin: AppleUrlOpenerPlugin())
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
    notifications: (any NotificationsPlugin)? = nil,
    clipboardRead: (any ClipboardReadPlugin)? = nil,
    urlOpener: (any UrlOpenerPlugin)? = nil
  ) {
    registerPermissions(on: runtime, plugin: permissions)
    registerExtendedCapabilities(
      on: runtime,
      biometrics: biometrics,
      share: share,
      filePicker: filePicker,
      notifications: notifications
    )
    DengCapabilityRegistrar.registerAppleSignInPlugin(on: runtime, plugin: appleSignIn)
    DengCapabilityRegistrar.registerGoogleSignInPlugin(on: runtime, plugin: googleSignIn)
    DengCapabilityRegistrar.registerPhotoPickerPlugin(on: runtime, plugin: photoPicker)
    DengCapabilityRegistrar.registerStoreKitPlugin(on: runtime, plugin: storeKit)
    if let clipboardRead {
      DengCapabilityRegistrar.registerClipboardReadPlugin(on: runtime, plugin: clipboardRead)
    }
    if let urlOpener {
      DengCapabilityRegistrar.registerUrlOpenerPlugin(on: runtime, plugin: urlOpener)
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

struct AppleBiometricsPlugin: BiometricsPlugin {
  func authenticate(reason: String, allowFallback: Bool?) async -> JSONValue {
    let context = LAContext()
    let policy: LAPolicy = (allowFallback ?? true)
      ? .deviceOwnerAuthentication
      : .deviceOwnerAuthenticationWithBiometrics
    var authError: NSError?
    guard context.canEvaluatePolicy(policy, error: &authError) else {
      let msg = authError?.localizedDescription ?? "biometrics unavailable"
      return HostCapabilities.error(code: .unavailable, message: msg, retryable: false)
    }
    do {
      let success = try await context.evaluatePolicy(policy, localizedReason: reason)
      return HostCapabilities.ok(.object(["authenticated": .bool(success)]))
    } catch let error as LAError {
      switch error.code {
      case .userCancel, .appCancel, .systemCancel:
        return HostCapabilities.error(code: .cancelled, message: error.localizedDescription, retryable: false)
      case .biometryNotAvailable, .biometryNotEnrolled, .passcodeNotSet:
        return HostCapabilities.error(code: .unavailable, message: error.localizedDescription, retryable: false)
      default:
        return HostCapabilities.error(code: .permissionDenied, message: error.localizedDescription, retryable: false)
      }
    } catch {
      return HostCapabilities.error(code: .ioError, message: error.localizedDescription, retryable: false)
    }
  }
}

struct AppleNotificationsPlugin: NotificationsPlugin {
  func schedule(id: String, title: String, body: String?, delayMs: Int?) async -> JSONValue {
    guard Bundle.main.bundleURL.pathExtension == "app" else {
      return HostCapabilities.error(code: .unavailable, message: "UNUserNotificationCenter requires an app bundle")
    }
    let content = UNMutableNotificationContent()
    content.title = title
    if let body { content.body = body }
    let delaySeconds = max(0.0, Double(delayMs ?? 0) / 1000.0)
    let trigger: UNNotificationTrigger? = delaySeconds > 0
      ? UNTimeIntervalNotificationTrigger(timeInterval: max(1.0, delaySeconds), repeats: false)
      : nil
    let request = UNNotificationRequest(identifier: id, content: content, trigger: trigger)
    do {
      try await UNUserNotificationCenter.current().add(request)
      return HostCapabilities.ok(.object(["scheduled": .bool(true)]))
    } catch {
      return HostCapabilities.error(code: .ioError, message: error.localizedDescription)
    }
  }

  func cancel(id: String) async -> JSONValue {
    guard Bundle.main.bundleURL.pathExtension == "app" else {
      return HostCapabilities.error(code: .unavailable, message: "UNUserNotificationCenter requires an app bundle")
    }
    UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [id])
    return HostCapabilities.ok(.object(["cancelled": .bool(true)]))
  }
}

struct AppleClipboardReadPlugin: ClipboardReadPlugin {
  func read() async -> JSONValue {
    let text: String? = await MainActor.run {
      #if os(macOS)
      NSPasteboard.general.string(forType: .string)
      #else
      UIPasteboard.general.string
      #endif
    }
    if let text {
      return HostCapabilities.ok(.object(["found": .bool(true), "text": .string(text)]))
    }
    return HostCapabilities.ok(.object(["found": .bool(false), "text": .null]))
  }
}

struct AppleUrlOpenerPlugin: UrlOpenerPlugin {
  private static let allowedSchemes: Set<String> = ["http", "https", "mailto", "tel"]

  func open(url: String) async -> JSONValue {
    guard let parsed = URL(string: url),
          let scheme = parsed.scheme?.lowercased(),
          Self.allowedSchemes.contains(scheme) else {
      return HostCapabilities.error(code: .invalidInput, message: "unsupported or invalid url scheme")
    }
    let opened: Bool = await MainActor.run {
      #if os(macOS)
      NSWorkspace.shared.open(parsed)
      #else
      guard UIApplication.shared.canOpenURL(parsed) else { return false }
      UIApplication.shared.open(parsed)
      return true
      #endif
    }
    return HostCapabilities.ok(.object(["opened": .bool(opened)]))
  }
}
