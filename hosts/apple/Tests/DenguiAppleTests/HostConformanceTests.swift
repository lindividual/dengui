import CryptoKit
import Darwin
import Foundation
import XCTest
@testable import DenguiApple

private final class EventCollector: @unchecked Sendable {
  private let lock = NSLock()
  private var events: [JSONValue] = []
  private var waiters: [CheckedContinuation<Void, Never>] = []

  func append(_ value: JSONValue) {
    lock.lock()
    events.append(value)
    let pending = waiters
    waiters.removeAll()
    lock.unlock()
    for w in pending {
      w.resume()
    }
  }

  func snapshot() -> [JSONValue] {
    lock.lock()
    defer { lock.unlock() }
    return events
  }

  func waitUntil(timeoutSeconds: TimeInterval = 3.0, predicate: ([JSONValue]) -> Bool) async -> [JSONValue] {
    let deadline = Date().addingTimeInterval(timeoutSeconds)
    while true {
      let current = snapshot()
      if predicate(current) || Date() >= deadline {
        return current
      }
      await withCheckedContinuation { cont in
        lock.lock()
        if predicate(events) || Date() >= deadline {
          lock.unlock()
          cont.resume()
        } else {
          waiters.append(cont)
          lock.unlock()
        }
      }
    }
  }
}

final class HostConformanceTests: XCTestCase {
  func testWebSocketDoesNotEmitOpenOnConnectionRefused() async throws {
    let sock = socket(AF_INET, SOCK_STREAM, 0)
    XCTAssertGreaterThanOrEqual(sock, 0)
    var addr = sockaddr_in()
    addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
    addr.sin_family = sa_family_t(AF_INET)
    addr.sin_port = 0
    addr.sin_addr = in_addr(s_addr: inet_addr("127.0.0.1"))
    let bindRc = withUnsafePointer(to: &addr) {
      $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
        Darwin.bind(sock, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
      }
    }
    XCTAssertEqual(bindRc, 0)
    var boundLen = socklen_t(MemoryLayout<sockaddr_in>.size)
    _ = withUnsafeMutablePointer(to: &addr) {
      $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
        getsockname(sock, $0, &boundLen)
      }
    }
    let port = UInt16(bigEndian: addr.sin_port)
    close(sock)

    let collector = EventCollector()
    let runtime = SubscriptionRuntime()
    runtime.apply([
      SubOpModel(
        op: "start",
        id: 1,
        key: "ws:refused",
        kind: "ws",
        payload: .object(["url": .string("ws://127.0.0.1:\(port)/ws")])
      ),
    ]) { _, payload in
      collector.append(payload)
    }

    let events = await collector.waitUntil(timeoutSeconds: 3.0) { !$0.isEmpty }
    runtime.apply([SubOpModel(op: "stop", id: 1, key: "ws:refused", kind: nil, payload: nil)]) { _, _ in }

    XCTAssertFalse(events.isEmpty, "expected error event on connection refused")
    let types = events.compactMap { $0["type"]?.stringValue }
    XCTAssertFalse(types.contains("open"), "must never emit open before handshake succeeds: \(types)")
    XCTAssertTrue(types.contains("error"), "expected error event: \(types)")
  }

  func testWebSocketEmitsOpenOnlyAfterRealHandshake() async throws {
    let server = socket(AF_INET, SOCK_STREAM, 0)
    XCTAssertGreaterThanOrEqual(server, 0)
    var yes: Int32 = 1
    setsockopt(server, SOL_SOCKET, SO_REUSEADDR, &yes, socklen_t(MemoryLayout<Int32>.size))

    var addr = sockaddr_in()
    addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
    addr.sin_family = sa_family_t(AF_INET)
    addr.sin_port = 0
    addr.sin_addr = in_addr(s_addr: inet_addr("127.0.0.1"))
    let bindRc = withUnsafePointer(to: &addr) {
      $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
        Darwin.bind(server, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
      }
    }
    XCTAssertEqual(bindRc, 0)
    XCTAssertEqual(listen(server, 4), 0)
    var boundLen = socklen_t(MemoryLayout<sockaddr_in>.size)
    _ = withUnsafeMutablePointer(to: &addr) {
      $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
        getsockname(server, $0, &boundLen)
      }
    }
    let port = UInt16(bigEndian: addr.sin_port)

    let collector = EventCollector()
    let sawOpenBefore101 = EventCollector()

    let serverTask = Task.detached {
      defer { close(server) }
      let client = accept(server, nil, nil)
      guard client >= 0 else { return }
      defer { close(client) }

      var reqData = Data()
      var buf = [UInt8](repeating: 0, count: 4096)
      while !reqData.contains(Data("\r\n\r\n".utf8)) {
        let n = read(client, &buf, buf.count)
        if n <= 0 { break }
        reqData.append(contentsOf: buf[0..<n])
      }
      let reqStr = String(data: reqData, encoding: .utf8) ?? ""
      var wsKey = ""
      for line in reqStr.split(separator: "\r\n") {
        let parts = line.split(separator: ":", maxSplits: 1)
        if parts.count == 2 && parts[0].trimmingCharacters(in: .whitespaces).lowercased() == "sec-websocket-key" {
          wsKey = parts[1].trimmingCharacters(in: .whitespaces)
        }
      }

      // Delay 80ms before sending 101 Switching Protocols; open must not fire yet.
      try? await Task.sleep(nanoseconds: 80_000_000)
      if collector.snapshot().contains(where: { $0["type"]?.stringValue == "open" }) {
        sawOpenBefore101.append(.bool(true))
      }

      let acceptInput = Data((wsKey + "258EAFA5-E914-47DA-95CA-C5AB0DC85B11").utf8)
      let acceptHash = Data(Insecure.SHA1.hash(data: acceptInput)).base64EncodedString()
      let response = "HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Accept: \(acceptHash)\r\n\r\n"
      _ = response.withCString { ptr in
        write(client, ptr, strlen(ptr))
      }
      try? await Task.sleep(nanoseconds: 250_000_000)
    }

    let runtime = SubscriptionRuntime()
    runtime.apply([
      SubOpModel(
        op: "start",
        id: 2,
        key: "ws:handshake",
        kind: "ws",
        payload: .object(["url": .string("ws://127.0.0.1:\(port)/ws")])
      ),
    ]) { _, payload in
      collector.append(payload)
    }

    let events = await collector.waitUntil(timeoutSeconds: 3.0) { list in
      list.contains(where: { $0["type"]?.stringValue == "open" })
    }
    runtime.apply([SubOpModel(op: "stop", id: 2, key: "ws:handshake", kind: nil, payload: nil)]) { _, _ in }
    await serverTask.value

    XCTAssertTrue(sawOpenBefore101.snapshot().isEmpty, "open must not fire before HTTP 101 handshake completes")
    let types = events.compactMap { $0["type"]?.stringValue }
    XCTAssertTrue(types.contains("open"), "expected open event after handshake: \(types)")
  }

  func testEffectRuntimeUnhandledKindAndSQLiteMigrateQuery() async {
    let dbURL = FileManager.default.temporaryDirectory
      .appendingPathComponent("dengui-conformance-\(UUID().uuidString).sqlite")
    defer { try? FileManager.default.removeItem(at: dbURL) }

    let runtime = EffectRuntime(sqlite: SQLiteStore(path: dbURL.path))
    let unhandled = await runtime.run(
      EffectRequestModel(id: 1, kind: "no.such.effect", payload: .object([:]), expectsResult: true)
    )
    XCTAssertEqual(unhandled["ok"], .bool(false))

    let migrated = await runtime.run(
      EffectRequestModel(
        id: 2,
        kind: "db.migrate",
        payload: .object([
          "migrations": .array([
            .object([
              "version": .number(1),
              "statements": .array([
                .object(["sql": .string("CREATE TABLE items (id INTEGER PRIMARY KEY, name TEXT)")]),
                .object(["sql": .string("INSERT INTO items (id, name) VALUES (1, 'ok')")]),
              ]),
            ]),
          ]),
        ]),
        expectsResult: true
      )
    )
    XCTAssertEqual(migrated["ok"], .bool(true))

    let queried = await runtime.run(
      EffectRequestModel(
        id: 3,
        kind: "db.query",
        payload: .object(["sql": .string("SELECT id, name FROM items")]),
        expectsResult: true
      )
    )
    XCTAssertEqual(queried["ok"], .bool(true))
    XCTAssertEqual(queried["rows"]?.arrayValue?.count, 1)
  }
}
