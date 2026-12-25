import Foundation
#if os(macOS)
import AppKit
#else
import UIKit
#endif

enum JSONValue: Codable, Equatable, Sendable {
  case null
  case bool(Bool)
  case number(Double)
  case string(String)
  case array([JSONValue])
  case object([String: JSONValue])

  init(from decoder: Decoder) throws {
    let container = try decoder.singleValueContainer()
    if container.decodeNil() {
      self = .null
    } else if let s = try? container.decode(String.self) {
      self = .string(s)
    } else if let n = try? container.decode(Double.self) {
      self = .number(n)
    } else if let o = try? container.decode([String: JSONValue].self) {
      self = .object(o)
    } else if let b = try? container.decode(Bool.self) {
      self = .bool(b)
    } else if let a = try? container.decode([JSONValue].self) {
      self = .array(a)
    } else {
      throw DecodingError.dataCorruptedError(in: container, debugDescription: "Unsupported JSON value")
    }
  }

  func encode(to encoder: Encoder) throws {
    var container = encoder.singleValueContainer()
    switch self {
    case .null:
      try container.encodeNil()
    case .bool(let b):
      try container.encode(b)
    case .number(let n):
      try container.encode(n)
    case .string(let s):
      try container.encode(s)
    case .array(let a):
      try container.encode(a)
    case .object(let o):
      try container.encode(o)
    }
  }

  var stringValue: String? {
    if case .string(let s) = self { return s }
    return nil
  }

  var doubleValue: Double? {
    if case .number(let n) = self { return n }
    return nil
  }

  var boolValue: Bool? {
    if case .bool(let b) = self { return b }
    return nil
  }

  var arrayValue: [JSONValue]? {
    if case .array(let a) = self { return a }
    return nil
  }

  var objectValue: [String: JSONValue]? {
    if case .object(let o) = self { return o }
    return nil
  }

  subscript(key: String) -> JSONValue? {
    objectValue?[key]
  }
}

struct EffectRequestModel: Decodable, Equatable, Sendable {
  let id: Int32
  let kind: String
  let payload: JSONValue
  let expectsResult: Bool

  enum CodingKeys: String, CodingKey {
    case id
    case kind
    case payload
    case expectsResult = "expects_result"
  }
}

final class DengResource<Value: Sendable>: @unchecked Sendable {
  private let lock = NSLock()
  private let create: @Sendable () -> Value
  private var cached: Value?

  init(_ create: @escaping @Sendable () -> Value) {
    self.create = create
  }

  var initialized: Bool { lock.withLock { cached != nil } }

  var value: Value {
    lock.withLock {
      if let cached { return cached }
      let result = create()
      cached = result
      return result
    }
  }
}

final class EffectRuntime: @unchecked Sendable {
  typealias Handler = @Sendable (JSONValue) async -> JSONValue

  private let lock = NSLock()
  private var handlers: [String: Handler] = [:]
  private var supportedKinds: Set<String> = []
  let database: DengResource<SQLiteStore>
  let network: DengResource<URLSession>
  var sqlite: SQLiteStore { database.value }
  var session: URLSession { network.value }
  weak var subscriptionRuntime: SubscriptionRuntime?

  static func makeSharedSession() -> URLSession {
    let config = URLSessionConfiguration.default
    config.httpCookieStorage = HTTPCookieStorage.shared
    config.httpShouldSetCookies = true
    config.httpCookieAcceptPolicy = .always
    return URLSession(configuration: config)
  }

  convenience init(sqlite: SQLiteStore? = nil, session: URLSession? = nil) {
    self.init(sqlite: sqlite, network: DengResource { session ?? Self.makeSharedSession() })
  }

  init(sqlite: SQLiteStore? = nil, network: DengResource<URLSession>) {
    self.database = DengResource { sqlite ?? SQLiteStore() }
    self.network = network
    registerBuiltins()
  }

  func register(kind: String, supported: Bool = true, handler: @escaping Handler) {
    lock.lock()
    handlers[kind] = handler
    if supported {
      supportedKinds.insert(kind)
    } else {
      supportedKinds.remove(kind)
    }
    lock.unlock()
  }

  var supportedCapabilities: [String] {
    lock.lock()
    defer { lock.unlock() }
    return supportedKinds.sorted()
  }

  private func handler(for kind: String) -> Handler? {
    lock.lock()
    defer { lock.unlock() }
    return handlers[kind]
  }

  func run(_ effect: EffectRequestModel) async -> JSONValue {
    guard let handler = handler(for: effect.kind) else {
      return .object([
        "ok": .bool(false),
        "error": .string("unhandled effect kind: \(effect.kind)"),
      ])
    }
    return await handler(effect.payload)
  }

  private func registerBuiltins() {
    register(kind: "storage.get") { payload in
      guard let key = payload["key"]?.stringValue else {
        return .object(["ok": .bool(false), "error": .string("missing key")])
      }
      if let value = UserDefaults.standard.string(forKey: key) {
        return .object(["ok": .bool(true), "found": .bool(true), "value": .string(value)])
      }
      return .object(["ok": .bool(true), "found": .bool(false), "value": .null])
    }

    register(kind: "storage.set") { payload in
      guard let key = payload["key"]?.stringValue,
            let value = payload["value"]?.stringValue else {
        return .object(["ok": .bool(false), "error": .string("missing key or value")])
      }
      UserDefaults.standard.set(value, forKey: key)
      return .object(["ok": .bool(true)])
    }

    register(kind: "storage.remove") { payload in
      guard let key = payload["key"]?.stringValue else {
        return .object(["ok": .bool(false), "error": .string("missing key")])
      }
      UserDefaults.standard.removeObject(forKey: key)
      return .object(["ok": .bool(true)])
    }

    HostPlugins.registerSecureStorage(on: self)
    HostPlugins.registerPermissions(on: self, plugin: AppleSystemPermissions())
    HostPlugins.registerExtendedCapabilities(on: self)
    DengCapabilityRegistrar.registerClipboardReadPlugin(on: self, plugin: AppleClipboardReadPlugin())
    DengCapabilityRegistrar.registerUrlOpenerPlugin(on: self, plugin: AppleUrlOpenerPlugin())

    register(kind: "timer.after") { payload in
      let ms = max(0, Int(payload["ms"]?.doubleValue ?? 0))
      try? await Task.sleep(nanoseconds: UInt64(ms) * 1_000_000)
      return .object(["ok": .bool(true)])
    }

    register(kind: "clipboard.write") { payload in
      guard let text = payload["text"]?.stringValue else {
        return .object(["ok": .bool(false), "error": .string("missing text")])
      }
      await MainActor.run {
        #if os(macOS)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        #else
        UIPasteboard.general.string = text
        #endif
      }
      return .object(["ok": .bool(true)])
    }

    register(kind: "http.request") { [network] payload in
      guard let urlText = payload["url"]?.stringValue,
            let url = URL(string: urlText) else {
        return .object(["ok": .bool(false), "error": .string("invalid url")])
      }
      var request = URLRequest(url: url)
      request.httpMethod = payload["method"]?.stringValue ?? "GET"
      if let headers = payload["headers"]?.objectValue {
        for (k, v) in headers {
          if let s = v.stringValue { request.setValue(s, forHTTPHeaderField: k) }
        }
      }
      if let body = payload["body"]?.stringValue {
        request.httpBody = body.data(using: .utf8)
      }
      do {
        let (data, response) = try await network.value.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        let text = String(data: data, encoding: .utf8) ?? ""
        return .object([
          "ok": .bool((200..<300).contains(status)),
          "status": .number(Double(status)),
          "body": .string(text),
        ])
      } catch {
        return .object(["ok": .bool(false), "error": .string(error.localizedDescription)])
      }
    }

    register(kind: "db.batch") { [database] payload in
      guard let rawStmts = payload["statements"]?.arrayValue else {
        return .object(["ok": .bool(false), "error": .string("missing statements")])
      }
      var stmts: [(String, [JSONValue])] = []
      for item in rawStmts {
        guard let sql = item["sql"]?.stringValue else {
          return .object(["ok": .bool(false), "error": .string("statement missing sql")])
        }
        stmts.append((sql, item["params"]?.arrayValue ?? []))
      }
      return await database.value.batch(statements: stmts)
    }

    register(kind: "db.migrate") { [database] payload in
      guard let rawMigs = payload["migrations"]?.arrayValue else {
        return .object(["ok": .bool(false), "error": .string("missing migrations")])
      }
      var migrations: [(Int32, [(String, [JSONValue])])] = []
      for mig in rawMigs {
        guard let verNum = mig["version"]?.doubleValue,
              let rawStmts = mig["statements"]?.arrayValue else {
          return .object(["ok": .bool(false), "error": .string("invalid migration entry")])
        }
        var stmts: [(String, [JSONValue])] = []
        for item in rawStmts {
          guard let sql = item["sql"]?.stringValue else {
            return .object(["ok": .bool(false), "error": .string("migration statement missing sql")])
          }
          stmts.append((sql, item["params"]?.arrayValue ?? []))
        }
        migrations.append((Int32(verNum), stmts))
      }
      return await database.value.migrate(migrations: migrations)
    }

    register(kind: "file.stat") { payload in
      guard let path = payload["path"]?.stringValue else {
        return .object(["ok": .bool(false), "error": .string("missing path")])
      }
      let url = URL(fileURLWithPath: path)
      var isDir: ObjCBool = false
      let exists = FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir)
      if !exists {
        return .object(["ok": .bool(true), "exists": .bool(false), "size": .number(0), "is_dir": .bool(false)])
      }
      let attrs = try? FileManager.default.attributesOfItem(atPath: url.path)
      let size = (attrs?[.size] as? NSNumber)?.doubleValue ?? 0
      return .object(["ok": .bool(true), "exists": .bool(true), "size": .number(size), "is_dir": .bool(isDir.boolValue)])
    }

    register(kind: "file.delete") { payload in
      guard let path = payload["path"]?.stringValue else {
        return .object(["ok": .bool(false), "error": .string("missing path")])
      }
      do {
        if FileManager.default.fileExists(atPath: path) {
          try FileManager.default.removeItem(atPath: path)
        }
        return .object(["ok": .bool(true)])
      } catch {
        return .object(["ok": .bool(false), "error": .string(error.localizedDescription)])
      }
    }

    register(kind: "file.copy") { payload in
      guard let src = payload["src"]?.stringValue,
            let dst = payload["dst"]?.stringValue else {
        return .object(["ok": .bool(false), "error": .string("missing src or dst")])
      }
      do {
        let dstURL = URL(fileURLWithPath: dst)
        try FileManager.default.createDirectory(at: dstURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        if FileManager.default.fileExists(atPath: dstURL.path) {
          try FileManager.default.removeItem(at: dstURL)
        }
        try FileManager.default.copyItem(at: URL(fileURLWithPath: src), to: dstURL)
        return .object(["ok": .bool(true)])
      } catch {
        return .object(["ok": .bool(false), "error": .string(error.localizedDescription)])
      }
    }

    register(kind: "http.upload") { [network] payload in
      guard let urlText = payload["url"]?.stringValue,
            let url = URL(string: urlText),
            let filePath = payload["file_path"]?.stringValue else {
        return .object(["ok": .bool(false), "error": .string("missing url or file_path")])
      }
      var request = URLRequest(url: url)
      request.httpMethod = payload["method"]?.stringValue ?? "POST"
      if let headers = payload["headers"]?.objectValue {
        for (k, v) in headers {
          if let s = v.stringValue { request.setValue(s, forHTTPHeaderField: k) }
        }
      }
      do {
        let (data, response) = try await network.value.upload(for: request, fromFile: URL(fileURLWithPath: filePath))
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        let text = String(data: data, encoding: .utf8) ?? ""
        return .object([
          "ok": .bool((200..<300).contains(status)),
          "status": .number(Double(status)),
          "body": .string(text),
        ])
      } catch {
        return .object(["ok": .bool(false), "error": .string(error.localizedDescription)])
      }
    }

    register(kind: "http.download") { [network] payload in
      guard let urlText = payload["url"]?.stringValue,
            let url = URL(string: urlText),
            let destPath = payload["dest_path"]?.stringValue else {
        return .object(["ok": .bool(false), "error": .string("missing url or dest_path")])
      }
      var request = URLRequest(url: url)
      if let headers = payload["headers"]?.objectValue {
        for (k, v) in headers {
          if let s = v.stringValue { request.setValue(s, forHTTPHeaderField: k) }
        }
      }
      do {
        let (tmpURL, response) = try await network.value.download(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else {
          return .object(["ok": .bool(false), "status": .number(Double(status)), "error": .string("http error \(status)")])
        }
        let destURL = URL(fileURLWithPath: destPath)
        try FileManager.default.createDirectory(at: destURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        if FileManager.default.fileExists(atPath: destURL.path) {
          try FileManager.default.removeItem(at: destURL)
        }
        try FileManager.default.moveItem(at: tmpURL, to: destURL)
        return .object(["ok": .bool(true), "status": .number(Double(status)), "dest_path": .string(destURL.path)])
      } catch {
        return .object(["ok": .bool(false), "error": .string(error.localizedDescription)])
      }
    }

    register(kind: "db.exec") { [database] payload in
      guard let sql = payload["sql"]?.stringValue else {
        return .object(["ok": .bool(false), "error": .string("missing sql")])
      }
      let params = payload["params"]?.arrayValue ?? []
      return await database.value.exec(sql: sql, params: params)
    }

    register(kind: "db.query") { [database] payload in
      guard let sql = payload["sql"]?.stringValue else {
        return .object(["ok": .bool(false), "error": .string("missing sql")])
      }
      let params = payload["params"]?.arrayValue ?? []
      return await database.value.query(sql: sql, params: params)
    }

    register(kind: "ws.send") { [weak self] payload in
      guard let key = payload["key"]?.stringValue,
            let subs = self?.subscriptionRuntime else {
        return .object(["ok": .bool(false), "error": .string("missing ws subscription key")])
      }
      return await subs.send(key: key, message: payload["message"] ?? .null)
    }

    register(kind: "haptic.impact") { payload in
      #if os(iOS)
      let styleName = payload["style"]?.stringValue ?? "medium"
      await MainActor.run {
        let style: UIImpactFeedbackGenerator.FeedbackStyle
        switch styleName {
        case "light": style = .light
        case "heavy": style = .heavy
        default: style = .medium
        }
        UIImpactFeedbackGenerator(style: style).impactOccurred()
      }
      #else
      _ = payload
      #endif
      return .object(["ok": .bool(true)])
    }
  }
}
