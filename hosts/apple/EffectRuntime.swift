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
    } else if let b = try? container.decode(Bool.self) {
      self = .bool(b)
    } else if let n = try? container.decode(Double.self) {
      self = .number(n)
    } else if let s = try? container.decode(String.self) {
      self = .string(s)
    } else if let a = try? container.decode([JSONValue].self) {
      self = .array(a)
    } else if let o = try? container.decode([String: JSONValue].self) {
      self = .object(o)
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

struct EffectRequestModel: Decodable, Sendable {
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

final class EffectRuntime: @unchecked Sendable {
  typealias Handler = @Sendable (JSONValue) async -> JSONValue

  private let lock = NSLock()
  private var handlers: [String: Handler] = [:]
  let sqlite: SQLiteStore
  weak var subscriptionRuntime: SubscriptionRuntime?

  init(sqlite: SQLiteStore = SQLiteStore()) {
    self.sqlite = sqlite
    registerBuiltins()
  }

  func register(kind: String, handler: @escaping Handler) {
    lock.lock()
    handlers[kind] = handler
    lock.unlock()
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

    register(kind: "http.request") { payload in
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
        let (data, response) = try await URLSession.shared.data(for: request)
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

    register(kind: "db.exec") { [sqlite] payload in
      guard let sql = payload["sql"]?.stringValue else {
        return .object(["ok": .bool(false), "error": .string("missing sql")])
      }
      let params = payload["params"]?.arrayValue ?? []
      return await sqlite.exec(sql: sql, params: params)
    }

    register(kind: "db.query") { [sqlite] payload in
      guard let sql = payload["sql"]?.stringValue else {
        return .object(["ok": .bool(false), "error": .string("missing sql")])
      }
      let params = payload["params"]?.arrayValue ?? []
      return await sqlite.query(sql: sql, params: params)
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
