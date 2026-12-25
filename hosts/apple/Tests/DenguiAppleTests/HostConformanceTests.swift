import Combine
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

  @MainActor
  func testLocalScreenLeavesServicesIdleAndConcurrentFirstUseSharesSession() async {
    let core = DengCore<JSONValue>(initial: .null)
    let effects = core.effectRuntime
    let subscriptions = core.subscriptionRuntime
    XCTAssertFalse(effects.database.initialized)
    XCTAssertFalse(effects.network.initialized)
    let sessions = await withTaskGroup(of: ObjectIdentifier.self) { group in
      for i in 0..<16 {
        group.addTask {
          ObjectIdentifier(i.isMultiple(of: 2) ? effects.session : subscriptions.session)
        }
      }
      var identities = Set<ObjectIdentifier>()
      for await identity in group { identities.insert(identity) }
      return identities
    }
    XCTAssertEqual(sessions.count, 1)
    XCTAssertTrue(effects.network.initialized)
    XCTAssertFalse(effects.database.initialized)
    let custom = URLSession(configuration: .ephemeral)
    defer { custom.invalidateAndCancel() }
    XCTAssertTrue(EffectRuntime(session: custom).session === custom)
    XCTAssertTrue(SubscriptionRuntime(session: custom).session === custom)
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
    XCTAssertFalse(runtime.network.initialized)
    XCTAssertFalse(runtime.database.initialized)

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
    XCTAssertTrue(runtime.database.initialized)
    XCTAssertFalse(runtime.network.initialized)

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

  @MainActor
  func testBridgeSnapshotsPreserveTypesAndLateSubscribers() throws {
    let core = DengCore<JSONValue>(initial: .null)
    let reference = DengCore<JSONValue>(initial: .null)
    let padding = String(repeating: "月🌗", count: 256)
    let flags = core.slice("flags", initial: [Bool]())
    let numbers = core.slice("numbers", initial: [Double]())
    for (index, literal) in ["0.125", "1.234567890123456789", "9007199254740993", "2.5e-30"].enumerated() {
      let step = #"{"rev":\#(index + 1),"changed":true,"slices":{"flags":[true,false],"numbers":[0,1,-5,\#(literal)],"a.b":{"empty":[],"inner":[{},null,"\#(padding)"]}},"effects":[],"pending_effects":0}"#
      XCTAssertGreaterThan(step.utf8.count, 1024)
      core.applyStepJSON(step)
      reference.applyStepJSON(step)
      XCTAssertEqual(core.slices, reference.slices)
      XCTAssertEqual(flags.value, [true, false])
      XCTAssertEqual(numbers.value, [0, 1, -5, try XCTUnwrap(Double(literal))])
      XCTAssertEqual(core.slices["numbers"], .array(numbers.value.map { .number($0) }))
      XCTAssertEqual(core.slice("a.b", initial: JSONValue.null).value, reference.slices["a.b"])
    }
    core.applyStepJSON(#"{"rev":5,"changed":true,"slices":{"flags":null,"padding":"\#(padding)"},"effects":[],"pending_effects":0}"#)
    XCTAssertNil(core.slices["flags"])
    XCTAssertEqual(flags.value, [])
    XCTAssertEqual(core.slices["numbers"], reference.slices["numbers"])
    XCTAssertNil(core.lastDecodeError)
  }

  @MainActor
  func testLargeBridgeStepIsAtomicAndObserverFailuresStayLocal() {
    let core = DengCore<JSONValue>(initial: .null)
    let padding = String(repeating: "x", count: 2048)
    let count = core.slice("count", initial: 0)
    let broken = core.slice("count", initial: "fallback")
    let payload = #""slices":{"count":42,"padding":"\#(padding)"}"#
    core.applyStepJSON(#"{"rev":1,"changed":true,\#(payload),"effects":false,"pending_effects":0}"#)
    XCTAssertEqual(core.rev, 0)
    XCTAssertEqual(count.value, 0)
    XCTAssertTrue(core.slices.isEmpty)
    var late: SliceBox<Int>?
    let revision = core.$rev.dropFirst().sink { _ in late = core.slice("count", initial: -1) }
    defer { revision.cancel() }
    core.applyStepJSON(#"{"rev":2,"changed":true,\#(payload),"effects":[],"pending_effects":0}"#)
    XCTAssertEqual(core.rev, 2)
    XCTAssertEqual(late?.value, 42)
    XCTAssertEqual(count.value, 42)
    XCTAssertEqual(broken.value, "fallback")
    XCTAssertEqual(core.slices["padding"], .string(padding))
  }

  @MainActor
  func testSliceSubscribedDuringRevisionDeliveryGetsIncomingValue() {
    let core = DengCore<JSONValue>(initial: .null)
    var box: SliceBox<String>?
    let subscription = core.$rev.dropFirst().sink { _ in
      box = core.slice("route", initial: "home")
    }
    defer { subscription.cancel() }
    core.applyStepJSON(#"{"rev":1,"changed":true,"slices":{"route":"chat"},"effects":[],"pending_effects":0}"#)
    XCTAssertEqual(box?.value, "chat")
    core.applyStepJSON(#"{"rev":2,"changed":true,"slices":{"route":null},"effects":[],"pending_effects":0}"#)
    XCTAssertEqual(box?.value, "home")
  }

  @MainActor
  func testTypedSlicesValidateBeforePublishingAndIsolateFailures() {
    let core = DengCore<JSONValue>(initial: .null)
    let numbers = core.slice("a.b", initial: [Int]())
    let strings = core.slice("a.b", initial: ["fallback"])
    let other = core.slice("flag", initial: false)
    core.applyStepJSON(#"{"rev":1,"changed":true,"slices":{"a.b":[1,2],"flag":true},"effects":"invalid","pending_effects":0}"#)
    XCTAssertEqual(core.rev, 0)
    XCTAssertTrue(core.slices.isEmpty)
    XCTAssertTrue(numbers.value.isEmpty)
    XCTAssertFalse(other.value)
    core.applyStepJSON(#"{"step":{"rev":2,"changed":false,"slices":{"a.b":[1,2],"flag":true},"effects":[],"pending_effects":0}}"#, debug: true)
    XCTAssertEqual(numbers.value, [1, 2])
    XCTAssertEqual(strings.value, ["fallback"])
    XCTAssertTrue(other.value)
    XCTAssertEqual(core.slices["a.b"], .array([.number(1), .number(2)]))
    core.applyStepJSON(#"{"step":null}"#, debug: true)
    core.applyStepJSON(#"{"ok":true}"#, debug: true)
    XCTAssertEqual(core.rev, 2)
    core.applyStepJSON(#"{"rev":3,"changed":false,"slices":{"a.b":["ok"]},"effects":[],"pending_effects":0}"#)
    XCTAssertEqual(numbers.value, [1, 2])
    XCTAssertEqual(strings.value, ["ok"])
  }

  @MainActor
  func testReleasedObserverDoesNotDecodeAnIncompatibleSlice() {
    let core = DengCore<JSONValue>(initial: .null)
    weak var released: SliceBox<Int>?
    do {
      let temporary = core.slice("route", initial: 0)
      released = temporary
      XCTAssertEqual(temporary.value, 0)
    }
    XCTAssertNil(released)
    let route = core.slice("route", initial: "")
    core.applyStepJSON(#"{"rev":1,"changed":true,"slices":{"route":"home"},"effects":[],"pending_effects":0}"#)
    XCTAssertEqual(route.value, "home")
    XCTAssertNil(core.lastDecodeError)
  }

  @MainActor
  func testDeletedSlicesResetEachObserverAndAllowReinsertion() {
    let core = DengCore<JSONValue>(initial: .null)
    let first = core.slice("route", initial: "home")
    core.applyStepJSON(#"{"rev":1,"changed":true,"slices":{"route":"settings"},"effects":[],"pending_effects":0}"#)
    let second = core.slice("route", initial: "inbox")
    XCTAssertEqual(first.value, "settings")
    XCTAssertEqual(second.value, "settings")
    core.applyStepJSON(#"{"rev":2,"changed":true,"slices":{"route":null},"effects":[],"pending_effects":0}"#)
    XCTAssertNil(core.slices["route"])
    XCTAssertEqual(first.value, "home")
    XCTAssertEqual(second.value, "inbox")
    XCTAssertNil(core.lastDecodeError)
    core.applyStepJSON(#"{"rev":3,"changed":true,"slices":{"route":"chat"},"effects":[],"pending_effects":0}"#)
    XCTAssertEqual(first.value, "chat")
    XCTAssertEqual(second.value, "chat")
  }

  @MainActor
  func testDecodeDiagnosticsOmitPrivateValuesAndDecoderMessagesByDefault() {
    struct Record: Decodable, Sendable {
      init() {}
      init(from decoder: Decoder) throws {
        throw DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: "private-error"))
      }
    }
    let core = DengCore(initial: Record())
    let line = #"{"rev":1,"changed":true,"view_model":{"note":"private-note"},"effects":[],"pending_effects":0}"#
    core.applyStepJSON(line)
    let error = core.lastDecodeError ?? ""
    XCTAssertTrue(error.contains("dataCorrupted"))
    XCTAssertFalse(error.contains("private-"))
    XCTAssertFalse(error.contains("snippet"))
    core.includeDecodePayloads = true
    core.applyStepJSON(line)
    XCTAssertTrue(core.lastDecodeError?.contains("private-note") == true)
  }

  @MainActor
  func testDengCoreExposesLastDecodeErrorOnStepAndSliceDrift() {
    struct TestVM: Decodable, Sendable {
      let title: String
    }
    struct RouteSlice: Decodable, Equatable, Sendable {
      let screen: String
    }

    let core = DengCore(initial: TestVM(title: "init"))
    XCTAssertNil(core.lastDecodeError)

    core.applyStepJSON(#"{"rev":1,"changed":true,"view_model":{"wrong":123},"effects":[],"pending_effects":0}"#)
    let vmErr = core.lastDecodeError
    XCTAssertNotNil(vmErr)
    XCTAssertTrue(vmErr?.contains("keyNotFound('title')") == true, "unexpected error: \(String(describing: vmErr))")
    XCTAssertTrue(vmErr?.contains("step") == true, "unexpected error: \(String(describing: vmErr))")
    XCTAssertEqual(core.viewModel.title, "init")

    let routeBox = core.slice("route", initial: RouteSlice(screen: "entry"))
    core.applyStepJSON(#"{"rev":2,"changed":false,"slices":{"route":{"screen":999}},"effects":[],"pending_effects":0}"#)
    let sliceErr = core.lastDecodeError
    XCTAssertNotNil(sliceErr)
    XCTAssertTrue(sliceErr?.contains("route") == true, "unexpected error: \(String(describing: sliceErr))")
    XCTAssertTrue(sliceErr?.contains("typeMismatch") == true, "unexpected error: \(String(describing: sliceErr))")
    XCTAssertEqual(routeBox.value.screen, "entry")
  }

  func testHostCapabilitiesEnvelopeAndUninjectedPluginsReturnUnsupported() async {
    let ok = HostCapabilities.ok(.object(["saved": .bool(true)]))
    guard case let .object(okObj) = ok else {
      XCTFail("expected ok JSONValue object")
      return
    }
    XCTAssertEqual(okObj["ok"], .bool(true))
    XCTAssertEqual(okObj["value"], .object(["saved": .bool(true)]))

    let err = HostCapabilities.unsupported("apple.test")
    guard case let .object(errObj) = err,
          case let .object(errBody)? = errObj["error"],
          case let .string(msg)? = errBody["message"] else {
      XCTFail("expected error JSONValue envelope")
      return
    }
    XCTAssertEqual(errObj["ok"], .bool(false))
    XCTAssertEqual(errBody["code"], .string("unsupported"))
    XCTAssertEqual(errBody["retryable"], .bool(false))
    XCTAssertTrue(msg.contains("apple.test"))

    let runtime = EffectRuntime()
    HostPlugins.register(on: runtime)
    for (idx, kind) in [
      "auth.apple_signin",
      "auth.google_signin",
      "photos.pick",
      "iap.purchase",
      "permission.check",
      "permission.request",
      "biometrics.authenticate",
      "share.sheet",
      "file_picker.pick",
      "notifications.schedule",
      "notifications.cancel",
    ].enumerated() {
      let req = EffectRequestModel(id: Int32(idx + 1), kind: kind, payload: .object([:]), expectsResult: true)
      let res = await runtime.run(req)
      guard case let .object(resObj) = res,
            case let .object(body)? = resObj["error"] else {
        XCTFail("\(kind) must return standard error envelope")
        continue
      }
      XCTAssertEqual(resObj["ok"], .bool(false), "\(kind) must fail when uninjected")
      XCTAssertEqual(body["code"], .string("unsupported"), "\(kind) must return unsupported")
      XCTAssertEqual(body["retryable"], .bool(false))
    }

    let sysPerm = AppleSystemPermissions()
    let unknownRes = await sysPerm.check(permission: "unknown_custom_perm")
    guard case let .object(uObj) = unknownRes,
          case let .object(uErr)? = uObj["error"] else {
      XCTFail("unknown system permission must return standard error envelope")
      return
    }
    XCTAssertEqual(uObj["ok"], .bool(false))
    XCTAssertEqual(uErr["code"], .string("unsupported"))
  }

  func testSupportedCapabilitiesAndSystemPluginGuards() async {
    let runtime = EffectRuntime()
    XCTAssertTrue(runtime.supportedCapabilities.contains("secure_storage.get"))
    XCTAssertTrue(runtime.supportedCapabilities.contains("permission.check"))
    XCTAssertTrue(runtime.supportedCapabilities.contains("clipboard.read"))
    XCTAssertTrue(runtime.supportedCapabilities.contains("url.open"))
    XCTAssertFalse(runtime.supportedCapabilities.contains("iap.purchase"))
    XCTAssertFalse(runtime.supportedCapabilities.contains("biometrics.authenticate"))

    HostPlugins.register(on: runtime)
    XCTAssertFalse(runtime.supportedCapabilities.contains("auth.apple_signin"))
    XCTAssertFalse(runtime.supportedCapabilities.contains("iap.purchase"))

    struct DummyStoreKit: StoreKitPlugin {
      func purchase(productId: String) async -> JSONValue {
        HostCapabilities.ok(.object(["product_id": .string(productId)]))
      }
    }
    DengCapabilityRegistrar.registerStoreKitPlugin(on: runtime, plugin: DummyStoreKit())
    XCTAssertTrue(runtime.supportedCapabilities.contains("iap.purchase"))
    let missingId = await runtime.run(
      EffectRequestModel(id: 99, kind: "iap.purchase", payload: .object([:]), expectsResult: true)
    )
    XCTAssertEqual(missingId["ok"], .bool(false))
    XCTAssertEqual(missingId["error"]?["code"], .string("invalid_input"))

    let purchased = await runtime.run(
      EffectRequestModel(
        id: 100,
        kind: "iap.purchase",
        payload: .object(["product_id": .string("pro.annual")]),
        expectsResult: true
      )
    )
    XCTAssertEqual(purchased["ok"], .bool(true))
    XCTAssertEqual(purchased["value"]?["product_id"], .string("pro.annual"))

    let opener = AppleUrlOpenerPlugin()
    let badUrl = await opener.open(url: "javascript:alert(1)")
    XCTAssertEqual(badUrl["ok"], .bool(false))
    XCTAssertEqual(badUrl["error"]?["code"], .string("invalid_input"))

    let notif = AppleNotificationsPlugin()
    let schedRes = await notif.schedule(id: "t1", title: "Hi", body: nil, delayMs: 1000)
    if Bundle.main.bundleURL.pathExtension != "app" {
      XCTAssertEqual(schedRes["ok"], .bool(false))
      XCTAssertEqual(schedRes["error"]?["code"], .string("unavailable"))
      let cancelRes = await notif.cancel(id: "t1")
      XCTAssertEqual(cancelRes["ok"], .bool(false))
      XCTAssertEqual(cancelRes["error"]?["code"], .string("unavailable"))
    }

    let clip = AppleClipboardReadPlugin()
    let clipRes = await clip.read()
    XCTAssertEqual(clipRes["ok"], .bool(true))
  }
}
