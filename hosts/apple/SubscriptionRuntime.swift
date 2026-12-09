import Foundation
import Network

struct SubOpModel: Decodable, Sendable {
  let op: String
  let id: Int32
  let key: String
  let kind: String?
  let payload: JSONValue?
}

private final class WebSocketTaskDelegate: NSObject, URLSessionWebSocketDelegate, @unchecked Sendable {
  private enum OpenState {
    case pending
    case opened
    case failed(Error)
    case cancelled
  }

  private let lock = NSLock()
  private var state: OpenState = .pending
  private var continuation: CheckedContinuation<Void, Error>?

  func waitForOpen() async throws {
    try await withCheckedThrowingContinuation { cont in
      lock.lock()
      switch state {
      case .pending:
        continuation = cont
        lock.unlock()
      case .opened:
        lock.unlock()
        cont.resume()
      case .failed(let error):
        lock.unlock()
        cont.resume(throwing: error)
      case .cancelled:
        lock.unlock()
        cont.resume(throwing: CancellationError())
      }
    }
  }

  func cancel() {
    lock.lock()
    let cont = continuation
    continuation = nil
    if case .pending = state {
      state = .cancelled
    }
    lock.unlock()
    cont?.resume(throwing: CancellationError())
  }

  func urlSession(
    _ session: URLSession,
    webSocketTask: URLSessionWebSocketTask,
    didOpenWithProtocol protocol: String?
  ) {
    lock.lock()
    let cont = continuation
    continuation = nil
    if case .pending = state {
      state = .opened
    }
    lock.unlock()
    cont?.resume()
  }

  func urlSession(
    _ session: URLSession,
    task: URLSessionTask,
    didCompleteWithError error: Error?
  ) {
    lock.lock()
    let cont = continuation
    continuation = nil
    if case .pending = state {
      let err = error ?? URLError(.cannotConnectToHost)
      state = .failed(err)
      lock.unlock()
      cont?.resume(throwing: err)
    } else {
      lock.unlock()
    }
  }
}

final class SubscriptionRuntime: @unchecked Sendable {
  typealias Emitter = @Sendable (Int32, JSONValue) -> Void

  private final class Entry {
    let id: Int32
    let key: String
    let cancel: () -> Void
    let send: (@Sendable (JSONValue) async -> JSONValue)?

    init(
      id: Int32,
      key: String,
      cancel: @escaping () -> Void,
      send: (@Sendable (JSONValue) async -> JSONValue)? = nil
    ) {
      self.id = id
      self.key = key
      self.cancel = cancel
      self.send = send
    }
  }

  private let lock = NSLock()
  private var entries: [String: Entry] = [:]
  let session: URLSession

  init(session: URLSession = EffectRuntime.makeSharedSession()) {
    self.session = session
  }

  func apply(_ ops: [SubOpModel], emit: @escaping Emitter) {
    for op in ops {
      switch op.op {
      case "stop":
        stop(key: op.key)
      case "start":
        stop(key: op.key)
        start(op, emit: emit)
      default:
        break
      }
    }
  }

  private func sender(for key: String) -> (@Sendable (JSONValue) async -> JSONValue)? {
    lock.lock()
    defer { lock.unlock() }
    return entries[key]?.send
  }

  func send(key: String, message: JSONValue) async -> JSONValue {
    guard let sender = sender(for: key) else {
      return .object(["ok": .bool(false), "error": .string("subscription not active: \(key)")])
    }
    return await sender(message)
  }

  private func stop(key: String) {
    lock.lock()
    let existing = entries.removeValue(forKey: key)
    lock.unlock()
    existing?.cancel()
  }

  private func start(_ op: SubOpModel, emit: @escaping Emitter) {
    let id = op.id
    let key = op.key
    let kind = op.kind ?? ""
    let payload = op.payload ?? .null

    let entry: Entry
    switch kind {
    case "interval":
      let ms = max(10, Int(payload["ms"]?.doubleValue ?? 1000))
      let task = Task {
        var tick = 0
        while !Task.isCancelled {
          try? await Task.sleep(nanoseconds: UInt64(ms) * 1_000_000)
          if Task.isCancelled { break }
          tick += 1
          emit(id, .object(["tick": .number(Double(tick))]))
        }
      }
      entry = Entry(id: id, key: key, cancel: { task.cancel() })

    case "network":
      let monitor = NWPathMonitor()
      let queue = DispatchQueue(label: "org.moonbit.dengui.net.\(key)")
      monitor.pathUpdateHandler = { path in
        emit(
          id,
          .object([
            "online": .bool(path.status == .satisfied),
            "expensive": .bool(path.isExpensive),
          ])
        )
      }
      monitor.start(queue: queue)
      entry = Entry(id: id, key: key, cancel: { monitor.cancel() })

    case "ws":
      guard let urlString = payload["url"]?.stringValue,
            let url = URL(string: urlString) else {
        emit(id, .object(["type": .string("error"), "error": .string("invalid ws url")]))
        return
      }
      var request = URLRequest(url: url)
      if let headers = payload["headers"]?.objectValue {
        for (k, v) in headers {
          if let s = v.stringValue { request.setValue(s, forHTTPHeaderField: k) }
        }
      }
      let delegate = WebSocketTaskDelegate()
      let socket = session.webSocketTask(with: request)
      socket.delegate = delegate
      socket.resume()
      let pumpTask = Task {
        do {
          try await delegate.waitForOpen()
        } catch {
          if !Task.isCancelled && !(error is CancellationError) {
            emit(id, .object(["type": .string("error"), "error": .string(error.localizedDescription)]))
          }
          return
        }
        guard !Task.isCancelled else { return }
        emit(id, .object(["type": .string("open")]))
        while !Task.isCancelled {
          do {
            let msg = try await socket.receive()
            switch msg {
            case .string(let text):
              if let data = text.data(using: .utf8),
                 let decoded = try? JSONDecoder().decode(JSONValue.self, from: data) {
                emit(id, decoded)
              } else {
                emit(id, .object(["type": .string("text"), "body": .string(text)]))
              }
            case .data(let data):
              let text = String(data: data, encoding: .utf8) ?? ""
              emit(id, .object(["type": .string("text"), "body": .string(text)]))
            @unknown default:
              break
            }
          } catch {
            if !Task.isCancelled {
              emit(id, .object(["type": .string("close"), "error": .string(error.localizedDescription)]))
            }
            break
          }
        }
      }
      entry = Entry(
        id: id,
        key: key,
        cancel: {
          delegate.cancel()
          pumpTask.cancel()
          socket.cancel(with: .normalClosure, reason: nil)
        },
        send: { message in
          let text: String
          if let s = message.stringValue {
            text = s
          } else if let data = try? JSONEncoder().encode(message),
                    let encoded = String(data: data, encoding: .utf8) {
            text = encoded
          } else {
            text = "{}"
          }
          do {
            try await socket.send(.string(text))
            return .object(["ok": .bool(true)])
          } catch {
            return .object(["ok": .bool(false), "error": .string(error.localizedDescription)])
          }
        }
      )

    default:
      entry = Entry(id: id, key: key, cancel: {})
    }

    lock.lock()
    entries[key] = entry
    lock.unlock()
  }
}
