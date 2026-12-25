import Foundation
import Network

struct SubOpModel: Decodable, Equatable, Sendable {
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
  private let network: DengResource<URLSession>
  var session: URLSession { network.value }

  convenience init(session: URLSession? = nil) {
    self.init(network: DengResource { session ?? EffectRuntime.makeSharedSession() })
  }

  init(network: DengResource<URLSession>) {
    self.network = network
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

  func stopAll() {
    lock.lock()
    let all = Array(entries.values)
    entries.removeAll()
    lock.unlock()
    for entry in all {
      entry.cancel()
    }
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

    case DengCapabilityKinds.httpStream:
      guard let urlStr = op.payload?.objectValue?["url"]?.stringValue,
            let url = URL(string: urlStr) else {
        emit(id, HostCapabilities.error(code: "invalid_input", message: "invalid http.stream url", retryable: false))
        return
      }
      var request = URLRequest(url: url)
      let method = op.payload?.objectValue?["method"]?.stringValue?.uppercased() ?? "GET"
      request.httpMethod = method
      request.setValue("text/event-stream", forHTTPHeaderField: "Accept")
      if let headers = op.payload?.objectValue?["headers"]?.objectValue {
        for (k, v) in headers {
          if let s = v.stringValue {
            request.setValue(s, forHTTPHeaderField: k)
          }
        }
      }
      if let body = op.payload?.objectValue?["body"]?.stringValue, method != "GET" && method != "HEAD" {
        request.httpBody = body.data(using: .utf8)
      }
      let session = self.session
      let streamTask = Task {
        do {
          let (bytes, response) = try await session.bytes(for: request)
          if let httpResp = response as? HTTPURLResponse, !(200...299).contains(httpResp.statusCode) {
            let retryable = httpResp.statusCode >= 500 || httpResp.statusCode == 429
            emit(id, HostCapabilities.error(code: "io_error", message: "http.stream status \(httpResp.statusCode)", retryable: retryable))
            return
          }
          var currentEvent = "message"
          var currentId: String?
          var dataLines: [String] = []
          func flushEvent() {
            if dataLines.isEmpty { return }
            var value: [String: JSONValue] = [
              "event": .string(currentEvent),
              "data": .string(dataLines.joined(separator: "\n")),
            ]
            if let eid = currentId {
              value["id"] = .string(eid)
            }
            emit(id, HostCapabilities.ok(.object(value)))
            currentEvent = "message"
            currentId = nil
            dataLines.removeAll(keepingCapacity: true)
          }
          for try await line in bytes.lines {
            if Task.isCancelled { break }
            if line.isEmpty {
              flushEvent()
            } else if line.hasPrefix(":") {
              continue
            } else if line.hasPrefix("event:") {
              currentEvent = line.dropFirst(6).trimmingCharacters(in: .whitespaces)
            } else if line.hasPrefix("data:") {
              let raw = line.dropFirst(5)
              dataLines.append(raw.hasPrefix(" ") ? String(raw.dropFirst()) : String(raw))
            } else if line.hasPrefix("id:") {
              currentId = line.dropFirst(3).trimmingCharacters(in: .whitespaces)
            }
          }
          if !Task.isCancelled {
            flushEvent()
            emit(id, HostCapabilities.ok(.object(["done": .bool(true)])))
          }
        } catch is CancellationError {
          return
        } catch let urlErr as URLError where urlErr.code == .cancelled {
          return
        } catch let urlErr as URLError where urlErr.code == .timedOut {
          emit(id, HostCapabilities.error(code: "timeout", message: urlErr.localizedDescription, retryable: true))
        } catch {
          if !Task.isCancelled {
            emit(id, HostCapabilities.error(code: "io_error", message: error.localizedDescription, retryable: true))
          }
        }
      }
      entry = Entry(id: id, key: key, cancel: { streamTask.cancel() })

    default:
      entry = Entry(id: id, key: key, cancel: {})
    }

    lock.lock()
    entries[key] = entry
    lock.unlock()
  }
}
