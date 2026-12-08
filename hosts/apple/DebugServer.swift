import Foundation

// Shared loopback debug transport. The socket layer is deliberately dumb:
// it owns byte framing and bounded waiting, while the host-supplied handler
// marshals each synchronous command onto the correct owner thread.
//
// Security contract: loopback only, explicit opt-in through DENGUI_DEBUG_PORT.
// Anyone who can reach the port can drive the app, so production hosts should
// leave the variable unset.

final class DebugServer {
  typealias Handler = @Sendable (String) -> String

  static func startIfRequested(handler: @escaping Handler) {
#if DEBUG || DENGUI_ENABLE_DEBUG_SERVER
    guard let text = ProcessInfo.processInfo.environment["DENGUI_DEBUG_PORT"],
          let port = Int(text), port > 0, port < 65536 else { return }
    DispatchQueue.global(qos: .userInitiated).async {
      serve(port: port, handler: handler)
    }
#else
    _ = handler
#endif
  }

#if DEBUG || DENGUI_ENABLE_DEBUG_SERVER
  private static func serve(port: Int, handler: @escaping Handler) {
    let server = socket(AF_INET, SOCK_STREAM, 0)
    guard server >= 0 else { return }
    defer { close(server) }

    var yes: Int32 = 1
    setsockopt(server, SOL_SOCKET, SO_REUSEADDR, &yes, socklen_t(MemoryLayout<Int32>.size))

    var address = sockaddr_in()
    address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
    address.sin_family = sa_family_t(AF_INET)
    address.sin_port = in_port_t(port).bigEndian
    address.sin_addr = in_addr(s_addr: INADDR_LOOPBACK.bigEndian)
    let bound = withUnsafePointer(to: &address) { ptr in
      ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sa in
        bind(server, sa, socklen_t(MemoryLayout<sockaddr_in>.size))
      }
    }
    guard bound == 0, listen(server, 16) == 0 else { return }

    while true {
      let client = accept(server, nil, nil)
      guard client >= 0 else { continue }
      DispatchQueue.global(qos: .userInitiated).async {
        handleConnection(client, handler: handler)
      }
    }
  }

  private static func handleConnection(_ client: Int32, handler: Handler) {
    defer { close(client) }
    var yes: Int32 = 1
    setsockopt(client, SOL_SOCKET, SO_NOSIGPIPE, &yes, socklen_t(MemoryLayout<Int32>.size))

    while let line = readLine(client) {
      let response = execute(line, handler: handler)
      guard writeAll(client, response + "\n") else { return }
    }
  }

  private static func execute(_ line: String, handler: Handler) -> String {
    guard let request = jsonObject(line),
          let cmd = request["cmd"] as? String,
          cmd == "wait_for" || cmd == "wait_settle" else {
      return handler(line)
    }

    let timeoutMs = min(120_000, max(0, (request["timeout_ms"] as? NSNumber)?.doubleValue ?? 5000))
    let intervalMs = min(1000, max(1, (request["interval_ms"] as? NSNumber)?.doubleValue ?? 20))
    let started = Date()
    var lastResponse = ""
    var lastObject: [String: Any]?

    while true {
      lastResponse = handler(line)
      lastObject = jsonObject(lastResponse)
      if let object = lastObject {
        if (object["ok"] as? NSNumber)?.boolValue == false {
          return lastResponse
        }
        let matched = (object["matched"] as? NSNumber)?.boolValue ?? false
        let settled = (object["settled"] as? NSNumber)?.boolValue ?? false
        if (cmd == "wait_for" && matched) || (cmd == "wait_settle" && settled) {
          return lastResponse
        }
      }

      let elapsed = Date().timeIntervalSince(started) * 1000
      if elapsed >= timeoutMs {
        guard var object = lastObject else { return lastResponse }
        object["timeout"] = true
        object["elapsed_ms"] = elapsed
        return jsonString(object) ?? lastResponse
      }
      usleep(UInt32(intervalMs * 1000))
    }
  }

  private static func jsonObject(_ text: String) -> [String: Any]? {
    guard let data = text.data(using: .utf8),
          let object = try? JSONSerialization.jsonObject(with: data),
          let dictionary = object as? [String: Any] else { return nil }
    return dictionary
  }

  private static func jsonString(_ object: [String: Any]) -> String? {
    guard let data = try? JSONSerialization.data(withJSONObject: object) else { return nil }
    return String(data: data, encoding: .utf8)
  }

  private static func readLine(_ fd: Int32) -> String? {
    var bytes: [UInt8] = []
    var byte: UInt8 = 0
    while true {
      let count = recv(fd, &byte, 1, 0)
      if count == 0 {
        return bytes.isEmpty ? nil : String(decoding: bytes, as: UTF8.self)
      }
      if count < 0 {
        if errno == EINTR { continue }
        return nil
      }
      if byte == 10 {
        return String(decoding: bytes, as: UTF8.self)
      }
      if byte != 13 { bytes.append(byte) }
      if bytes.count > 1_000_000 { return nil }
    }
  }

  private static func writeAll(_ fd: Int32, _ text: String) -> Bool {
    let bytes = Array(text.utf8)
    return bytes.withUnsafeBytes { buffer in
      guard let base = buffer.baseAddress else { return true }
      var offset = 0
      while offset < bytes.count {
        let written = send(fd, base.advanced(by: offset), bytes.count - offset, 0)
        if written < 0 {
          if errno == EINTR { continue }
          return false
        }
        if written == 0 { return false }
        offset += written
      }
      return true
    }
  }
#endif
}
