import Foundation
import SQLite3

private let sqliteTransient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

final class SQLiteStore: @unchecked Sendable {
  private let queue = DispatchQueue(label: "org.moonbit.dengui.sqlite")
  private var db: OpaquePointer?
  private let path: String

  init(path: String? = nil) {
    if let path {
      self.path = path
    } else {
      let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
        ?? FileManager.default.temporaryDirectory
      let dir = base.appendingPathComponent("dengui", isDirectory: true)
      try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
      self.path = dir.appendingPathComponent("dengui.sqlite").path
    }
  }

  deinit {
    if let db { sqlite3_close(db) }
  }

  func exec(sql: String, params: [JSONValue]) async -> JSONValue {
    await withCheckedContinuation { cont in
      queue.async {
        cont.resume(returning: self.execSync(sql: sql, params: params))
      }
    }
  }

  func query(sql: String, params: [JSONValue]) async -> JSONValue {
    await withCheckedContinuation { cont in
      queue.async {
        cont.resume(returning: self.querySync(sql: sql, params: params))
      }
    }
  }

  private func openIfNeeded() -> String? {
    if db != nil { return nil }
    var handle: OpaquePointer?
    let flags = SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_FULLMUTEX
    if sqlite3_open_v2(path, &handle, flags, nil) != SQLITE_OK {
      let msg = handle.flatMap { sqlite3_errmsg($0) }.map { String(cString: $0) } ?? "sqlite open failed"
      if let handle { sqlite3_close(handle) }
      return msg
    }
    db = handle
    sqlite3_busy_timeout(handle, 2000)
    return nil
  }

  private func bind(stmt: OpaquePointer?, params: [JSONValue]) -> String? {
    for (index, param) in params.enumerated() {
      let col = Int32(index + 1)
      let rc: Int32
      switch param {
      case .null:
        rc = sqlite3_bind_null(stmt, col)
      case .bool(let b):
        rc = sqlite3_bind_int(stmt, col, b ? 1 : 0)
      case .number(let n):
        if n.rounded(.towardZero) == n, n >= Double(Int64.min), n <= Double(Int64.max) {
          rc = sqlite3_bind_int64(stmt, col, Int64(n))
        } else {
          rc = sqlite3_bind_double(stmt, col, n)
        }
      case .string(let s):
        rc = sqlite3_bind_text(stmt, col, s, -1, sqliteTransient)
      case .array, .object:
        let json = (try? JSONEncoder().encode(param)).flatMap { String(data: $0, encoding: .utf8) } ?? "{}"
        rc = sqlite3_bind_text(stmt, col, json, -1, sqliteTransient)
      }
      if rc != SQLITE_OK {
        return db.flatMap { sqlite3_errmsg($0) }.map { String(cString: $0) } ?? "bind failed"
      }
    }
    return nil
  }

  private func execSync(sql: String, params: [JSONValue]) -> JSONValue {
    if let err = openIfNeeded() {
      return .object(["ok": .bool(false), "error": .string(err)])
    }
    guard let db else { return .object(["ok": .bool(false), "error": .string("db unavailable")]) }
    var stmt: OpaquePointer?
    guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else {
      let msg = String(cString: sqlite3_errmsg(db))
      return .object(["ok": .bool(false), "error": .string(msg)])
    }
    defer { sqlite3_finalize(stmt) }
    if let err = bind(stmt: stmt, params: params) {
      return .object(["ok": .bool(false), "error": .string(err)])
    }
    let rc = sqlite3_step(stmt)
    if rc != SQLITE_DONE && rc != SQLITE_ROW {
      let msg = String(cString: sqlite3_errmsg(db))
      return .object(["ok": .bool(false), "error": .string(msg)])
    }
    return .object([
      "ok": .bool(true),
      "changes": .number(Double(sqlite3_changes(db))),
      "last_insert_rowid": .number(Double(sqlite3_last_insert_rowid(db))),
    ])
  }

  private func querySync(sql: String, params: [JSONValue]) -> JSONValue {
    if let err = openIfNeeded() {
      return .object(["ok": .bool(false), "error": .string(err)])
    }
    guard let db else { return .object(["ok": .bool(false), "error": .string("db unavailable")]) }
    var stmt: OpaquePointer?
    guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else {
      let msg = String(cString: sqlite3_errmsg(db))
      return .object(["ok": .bool(false), "error": .string(msg)])
    }
    defer { sqlite3_finalize(stmt) }
    if let err = bind(stmt: stmt, params: params) {
      return .object(["ok": .bool(false), "error": .string(err)])
    }
    var rows: [JSONValue] = []
    let colCount = sqlite3_column_count(stmt)
    while true {
      let rc = sqlite3_step(stmt)
      if rc == SQLITE_ROW {
        var row: [String: JSONValue] = [:]
        for col in 0..<colCount {
          let name = sqlite3_column_name(stmt, col).map { String(cString: $0) } ?? "col\(col)"
          let val: JSONValue
          switch sqlite3_column_type(stmt, col) {
          case SQLITE_INTEGER:
            val = .number(Double(sqlite3_column_int64(stmt, col)))
          case SQLITE_FLOAT:
            val = .number(sqlite3_column_double(stmt, col))
          case SQLITE_TEXT:
            let text = sqlite3_column_text(stmt, col).map { String(cString: $0) } ?? ""
            val = .string(text)
          case SQLITE_NULL:
            val = .null
          default:
            val = .null
          }
          row[name] = val
        }
        rows.pushIfValid(row)
      } else if rc == SQLITE_DONE {
        break
      } else {
        let msg = String(cString: sqlite3_errmsg(db))
        return .object(["ok": .bool(false), "error": .string(msg)])
      }
    }
    return .object(["ok": .bool(true), "rows": .array(rows)])
  }

  func batch(statements: [(String, [JSONValue])]) async -> JSONValue {
    await withCheckedContinuation { cont in
      queue.async {
        cont.resume(returning: self.batchSync(statements: statements))
      }
    }
  }

  func migrate(migrations: [(Int32, [(String, [JSONValue])])]) async -> JSONValue {
    await withCheckedContinuation { cont in
      queue.async {
        cont.resume(returning: self.migrateSync(migrations: migrations))
      }
    }
  }

  private func runSimpleSQL(_ sql: String) -> String? {
    guard let db else { return "db unavailable" }
    var errPtr: UnsafeMutablePointer<CChar>?
    if sqlite3_exec(db, sql, nil, nil, &errPtr) != SQLITE_OK {
      let msg = errPtr.map { String(cString: $0) } ?? String(cString: sqlite3_errmsg(db))
      if let errPtr { sqlite3_free(errPtr) }
      return msg
    }
    return nil
  }

  private func batchSync(statements: [(String, [JSONValue])]) -> JSONValue {
    if let err = openIfNeeded() {
      return .object(["ok": .bool(false), "error": .string(err)])
    }
    if let err = runSimpleSQL("BEGIN IMMEDIATE") {
      return .object(["ok": .bool(false), "error": .string(err)])
    }
    var applied = 0
    for (sql, params) in statements {
      let res = execSync(sql: sql, params: params)
      if case .bool(true) = res["ok"] {
        applied += 1
      } else {
        _ = runSimpleSQL("ROLLBACK")
        return res
      }
    }
    if let err = runSimpleSQL("COMMIT") {
      _ = runSimpleSQL("ROLLBACK")
      return .object(["ok": .bool(false), "error": .string(err)])
    }
    return .object(["ok": .bool(true), "applied": .number(Double(applied))])
  }

  private func currentUserVersion() -> (Int32, String?) {
    guard let db else { return (0, "db unavailable") }
    var stmt: OpaquePointer?
    guard sqlite3_prepare_v2(db, "PRAGMA user_version", -1, &stmt, nil) == SQLITE_OK else {
      return (0, String(cString: sqlite3_errmsg(db)))
    }
    defer { sqlite3_finalize(stmt) }
    if sqlite3_step(stmt) == SQLITE_ROW {
      return (Int32(sqlite3_column_int(stmt, 0)), nil)
    }
    return (0, nil)
  }

  private func migrateSync(migrations: [(Int32, [(String, [JSONValue])])]) -> JSONValue {
    if let err = openIfNeeded() {
      return .object(["ok": .bool(false), "error": .string(err)])
    }
    let (fromVersion, verErr) = currentUserVersion()
    if let verErr {
      return .object(["ok": .bool(false), "error": .string(verErr)])
    }
    let pending = migrations
      .filter { $0.0 > fromVersion }
      .sorted { $0.0 < $1.0 }
    if pending.isEmpty {
      return .object([
        "ok": .bool(true),
        "from_version": .number(Double(fromVersion)),
        "to_version": .number(Double(fromVersion)),
        "applied": .number(0),
      ])
    }
    if let err = runSimpleSQL("BEGIN IMMEDIATE") {
      return .object(["ok": .bool(false), "error": .string(err)])
    }
    var current = fromVersion
    var applied = 0
    for (version, stmts) in pending {
      for (sql, params) in stmts {
        let res = execSync(sql: sql, params: params)
        guard case .bool(true) = res["ok"] else {
          _ = runSimpleSQL("ROLLBACK")
          return res
        }
      }
      if let err = runSimpleSQL("PRAGMA user_version = \(version)") {
        _ = runSimpleSQL("ROLLBACK")
        return .object(["ok": .bool(false), "error": .string(err)])
      }
      current = version
      applied += 1
    }
    if let err = runSimpleSQL("COMMIT") {
      _ = runSimpleSQL("ROLLBACK")
      return .object(["ok": .bool(false), "error": .string(err)])
    }
    return .object([
      "ok": .bool(true),
      "from_version": .number(Double(fromVersion)),
      "to_version": .number(Double(current)),
      "applied": .number(Double(applied)),
    ])
  }
}

private extension Array where Element == JSONValue {
  mutating func pushIfValid(_ row: [String: JSONValue]) {
    append(.object(row))
  }
}
