import Foundation

enum DengBinaryWireError: Error, Equatable, Sendable {
  case tooShort
  case badMagic
  case unsupportedVersion(UInt8)
  case unexpectedKind(UInt8)
  case truncatedTLV
  case invalidLength(tag: UInt8, length: Int)
  case invalidUTF8
}

struct DengBinarySliceEntry: Sendable, Equatable {
  let key: String
  let payload: Data
}

struct DengBinaryStepFrame: Sendable, Equatable {
  let ok: Bool
  let error: String?
  let rev: Int32
  let changed: Bool
  let pendingEffects: Int32
  let activeSubscriptions: Int32
  let changedSlices: [String]
  let slices: [DengBinarySliceEntry]
  let effects: [Data]
  let subOps: [Data]
  let cancelledEffects: [Int32]
  let viewModel: Data?
}

struct DengBinaryRowPage: Sendable, Equatable {
  let ok: Bool
  let error: String?
  let rev: Int32
  let generation: Int32
  let offset: Int32
  let total: Int32
  let nextOffset: Int32?
  let items: [Data]
}

enum DengBinaryWire {
  private static let version: UInt8 = 1
  private static let kindStep: UInt8 = 1
  private static let kindRowPage: UInt8 = 2
  private static let kindError: UInt8 = 3

  private static let flagChanged: UInt16 = 1
  private static let flagOk: UInt16 = 2

  private static let tagRev: UInt8 = 0x01
  private static let tagPendingEffects: UInt8 = 0x02
  private static let tagActiveSubs: UInt8 = 0x03
  private static let tagChangedSlice: UInt8 = 0x04
  private static let tagSliceEntry: UInt8 = 0x05
  private static let tagEffectJSON: UInt8 = 0x06
  private static let tagSubOpJSON: UInt8 = 0x07
  private static let tagCancelledEffect: UInt8 = 0x08
  private static let tagViewModelJSON: UInt8 = 0x09

  private static let tagRowMeta: UInt8 = 0x10
  private static let tagRowItemJSON: UInt8 = 0x11
  private static let tagErrorUTF8: UInt8 = 0x1F

  private static func readU16LE(_ bytes: [UInt8], _ offset: Int) -> UInt16 {
    UInt16(bytes[offset]) | (UInt16(bytes[offset + 1]) << 8)
  }

  private static func readI32LE(_ bytes: [UInt8], _ offset: Int) -> Int32 {
    let raw = UInt32(bytes[offset])
      | (UInt32(bytes[offset + 1]) << 8)
      | (UInt32(bytes[offset + 2]) << 16)
      | (UInt32(bytes[offset + 3]) << 24)
    return Int32(bitPattern: raw)
  }

  private static func decodeHeader(_ data: Data) throws -> (kind: UInt8, flags: UInt16, bytes: [UInt8]) {
    guard data.count >= 8 else { throw DengBinaryWireError.tooShort }
    let bytes = [UInt8](data)
    guard bytes[0] == 0x44, bytes[1] == 0x47, bytes[2] == 0x57, bytes[3] == 0x31 else {
      throw DengBinaryWireError.badMagic
    }
    guard bytes[4] == version else {
      throw DengBinaryWireError.unsupportedVersion(bytes[4])
    }
    return (bytes[5], readU16LE(bytes, 6), bytes)
  }

  private static func decodeErrorMessage(_ bytes: [UInt8]) throws -> String {
    var message = ""
    var pos = 8
    while pos < bytes.count {
      guard pos + 5 <= bytes.count else { throw DengBinaryWireError.truncatedTLV }
      let tag = bytes[pos]
      let len = Int(readI32LE(bytes, pos + 1))
      let start = pos + 5
      guard len >= 0, start + len <= bytes.count else { throw DengBinaryWireError.truncatedTLV }
      if tag == tagErrorUTF8 {
        guard let text = String(bytes: bytes[start..<(start + len)], encoding: .utf8) else {
          throw DengBinaryWireError.invalidUTF8
        }
        message = text
      }
      pos = start + len
    }
    return message
  }

  static func decodeStep(_ data: Data) throws -> DengBinaryStepFrame {
    let (kind, flags, bytes) = try decodeHeader(data)
    if kind == kindError {
      return DengBinaryStepFrame(
        ok: false,
        error: try decodeErrorMessage(bytes),
        rev: 0,
        changed: false,
        pendingEffects: 0,
        activeSubscriptions: 0,
        changedSlices: [],
        slices: [],
        effects: [],
        subOps: [],
        cancelledEffects: [],
        viewModel: nil
      )
    }
    guard kind == kindStep else { throw DengBinaryWireError.unexpectedKind(kind) }
    let ok = (flags & flagOk) != 0
    let changed = (flags & flagChanged) != 0
    var rev: Int32 = 0
    var pendingEffects: Int32 = 0
    var activeSubscriptions: Int32 = 0
    var changedSlices: [String] = []
    var slices: [DengBinarySliceEntry] = []
    var effects: [Data] = []
    var subOps: [Data] = []
    var cancelledEffects: [Int32] = []
    var viewModel: Data?

    let base = data.startIndex
    var pos = 8
    while pos < bytes.count {
      guard pos + 5 <= bytes.count else { throw DengBinaryWireError.truncatedTLV }
      let tag = bytes[pos]
      let len = Int(readI32LE(bytes, pos + 1))
      let start = pos + 5
      guard len >= 0, start + len <= bytes.count else { throw DengBinaryWireError.truncatedTLV }
      switch tag {
      case tagRev:
        guard len == 4 else { throw DengBinaryWireError.invalidLength(tag: tag, length: len) }
        rev = readI32LE(bytes, start)
      case tagPendingEffects:
        guard len == 4 else { throw DengBinaryWireError.invalidLength(tag: tag, length: len) }
        pendingEffects = readI32LE(bytes, start)
      case tagActiveSubs:
        guard len == 4 else { throw DengBinaryWireError.invalidLength(tag: tag, length: len) }
        activeSubscriptions = readI32LE(bytes, start)
      case tagChangedSlice:
        guard let name = String(bytes: bytes[start..<(start + len)], encoding: .utf8) else {
          throw DengBinaryWireError.invalidUTF8
        }
        changedSlices.append(name)
      case tagSliceEntry:
        guard len >= 2 else { throw DengBinaryWireError.invalidLength(tag: tag, length: len) }
        let keyLen = Int(readU16LE(bytes, start))
        guard 2 + keyLen <= len else { throw DengBinaryWireError.invalidLength(tag: tag, length: len) }
        let keyStart = start + 2
        guard let key = String(bytes: bytes[keyStart..<(keyStart + keyLen)], encoding: .utf8) else {
          throw DengBinaryWireError.invalidUTF8
        }
        let valStart = keyStart + keyLen
        let valEnd = start + len
        slices.append(DengBinarySliceEntry(key: key, payload: data[(base + valStart)..<(base + valEnd)]))
      case tagEffectJSON:
        effects.append(data[(base + start)..<(base + start + len)])
      case tagSubOpJSON:
        subOps.append(data[(base + start)..<(base + start + len)])
      case tagCancelledEffect:
        guard len == 4 else { throw DengBinaryWireError.invalidLength(tag: tag, length: len) }
        cancelledEffects.append(readI32LE(bytes, start))
      case tagViewModelJSON:
        viewModel = data[(base + start)..<(base + start + len)]
      default:
        break
      }
      pos = start + len
    }

    return DengBinaryStepFrame(
      ok: ok,
      error: nil,
      rev: rev,
      changed: changed,
      pendingEffects: pendingEffects,
      activeSubscriptions: activeSubscriptions,
      changedSlices: changedSlices,
      slices: slices,
      effects: effects,
      subOps: subOps,
      cancelledEffects: cancelledEffects,
      viewModel: viewModel
    )
  }

  static func decodeRowPage(_ data: Data) throws -> DengBinaryRowPage {
    let (kind, flags, bytes) = try decodeHeader(data)
    if kind == kindError {
      return DengBinaryRowPage(
        ok: false,
        error: try decodeErrorMessage(bytes),
        rev: 0,
        generation: 0,
        offset: 0,
        total: 0,
        nextOffset: nil,
        items: []
      )
    }
    guard kind == kindRowPage else { throw DengBinaryWireError.unexpectedKind(kind) }
    let ok = (flags & flagOk) != 0
    var rev: Int32 = 0
    var generation: Int32 = 0
    var offset: Int32 = 0
    var total: Int32 = 0
    var nextOffset: Int32?
    var items: [Data] = []

    let base = data.startIndex
    var pos = 8
    while pos < bytes.count {
      guard pos + 5 <= bytes.count else { throw DengBinaryWireError.truncatedTLV }
      let tag = bytes[pos]
      let len = Int(readI32LE(bytes, pos + 1))
      let start = pos + 5
      guard len >= 0, start + len <= bytes.count else { throw DengBinaryWireError.truncatedTLV }
      switch tag {
      case tagRowMeta:
        guard len == 20 else { throw DengBinaryWireError.invalidLength(tag: tag, length: len) }
        rev = readI32LE(bytes, start)
        generation = readI32LE(bytes, start + 4)
        offset = readI32LE(bytes, start + 8)
        total = readI32LE(bytes, start + 12)
        let next = readI32LE(bytes, start + 16)
        nextOffset = next >= 0 ? next : nil
      case tagRowItemJSON:
        items.append(data[(base + start)..<(base + start + len)])
      default:
        break
      }
      pos = start + len
    }

    return DengBinaryRowPage(
      ok: ok,
      error: nil,
      rev: rev,
      generation: generation,
      offset: offset,
      total: total,
      nextOffset: nextOffset,
      items: items
    )
  }
}
