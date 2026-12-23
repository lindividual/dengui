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
  private static let version: UInt8 = 2
  private static let kindStep: UInt8 = 1
  private static let kindRowPage: UInt8 = 2
  private static let kindError: UInt8 = 3

  private static let flagChanged: UInt16 = 1
  private static let flagOk: UInt16 = 2

  private static let tagRev: UInt8 = 0x01
  private static let tagPendingEffects: UInt8 = 0x02
  private static let tagActiveSubs: UInt8 = 0x03
  private static let tagChangedSlice: UInt8 = 0x04
  private static let tagCancelledEffect: UInt8 = 0x08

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
    guard bytes[0] == 0x44, bytes[1] == 0x47, bytes[2] == 0x57, bytes[3] == 0x32 else {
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

  static func decodeStep(_ data: Data) throws -> DengDgw2StepFrame {
    let (kind, flags, bytes) = try decodeHeader(data)
    if kind == kindError {
      return DengDgw2StepFrame(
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
    var strings: [String] = []
    var slices: [DengDgw2SliceEntry] = []
    var effects: [JSONValue] = []
    var subOps: [JSONValue] = []
    var cancelledEffects: [Int32] = []
    var viewModel: JSONValue?

    var pos = 8
    while pos < bytes.count {
      guard pos + 5 <= bytes.count else { throw DengBinaryWireError.truncatedTLV }
      let tag = bytes[pos]
      let len = Int(readI32LE(bytes, pos + 1))
      let start = pos + 5
      guard len >= 0, start + len <= bytes.count else { throw DengBinaryWireError.truncatedTLV }
      let end = start + len
      switch tag {
      case 0x0A: // TAG_STRING_TABLE
        var r = DengDgw2Reader(bytes: bytes, pos: start, end: end, strings: [])
        strings = try r.readStringTable()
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
        guard let name = String(bytes: bytes[start..<end], encoding: .utf8) else {
          throw DengBinaryWireError.invalidUTF8
        }
        changedSlices.append(name)
      case tagCancelledEffect:
        guard len == 4 else { throw DengBinaryWireError.invalidLength(tag: tag, length: len) }
        cancelledEffects.append(readI32LE(bytes, start))
      case 0x0B: // TAG_SLICE_BIN_VALUE
        var r = DengDgw2Reader(bytes: bytes, pos: start, end: end, strings: strings)
        let key = try r.readStrRef()
        let val = try r.readBval()
        slices.append(.value(key: key, value: val))
      case 0x0C: // TAG_SLICE_SCREEN_BIN
        var r = DengDgw2Reader(bytes: bytes, pos: start, end: end, strings: strings)
        let key = try r.readStrRef()
        let screen = try r.readScreen()
        slices.append(.screen(key: key, screen: screen))
      case 0x0D: // TAG_SLICE_PATCH_BIN
        var r = DengDgw2Reader(bytes: bytes, pos: start, end: end, strings: strings)
        let key = try r.readStrRef()
        let patch = try r.readPatch()
        slices.append(.patch(key: key, patch: patch))
      case 0x16: // TAG_EFFECT_BVAL
        var r = DengDgw2Reader(bytes: bytes, pos: start, end: end, strings: strings)
        effects.append(try r.readBval())
      case 0x17: // TAG_SUB_OP_BVAL
        var r = DengDgw2Reader(bytes: bytes, pos: start, end: end, strings: strings)
        subOps.append(try r.readBval())
      case 0x19: // TAG_VIEW_MODEL_BVAL
        var r = DengDgw2Reader(bytes: bytes, pos: start, end: end, strings: strings)
        viewModel = try r.readBval()
      default:
        break
      }
      pos = end
    }

    return DengDgw2StepFrame(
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
}

// MARK: - DGW2 Zero-JSON Types & Reader

enum DengBinaryListOp: Sendable, Equatable {
  case remove(id: String)
  case move(id: String, index: Int)
  case insert(index: Int, item: DengUiItem)
}

struct DengBinaryListSectionPatch: Sendable, Equatable {
  let sheetID: String?
  let sectionID: String
  let ops: [DengBinaryListOp]
}

enum DengBinaryPatchOp: Sendable, Equatable {
  case screenTitle(DengUiText)
  case selectedRow(String?)
  case toast(DengUiToast?)
  case focus(DengUiFocus?)
  case scrollTo(DengUiScrollTarget?)
  case slotTitle(id: String, DengUiText)
  case slotSubtitle(id: String, DengUiText?)
  case slotValueText(id: String, DengUiText?)
  case slotNumber(id: String, Double)
  case slotLabelText(id: String, DengUiText?)
  case slotString(id: String, String)
  case slotErrorText(id: String, DengUiText?)
  case slotChoice(id: String, String?)
  case slotBool(id: String, Bool)
  case slotProgress(id: String, completed: Int32?, label: DengUiText)
  case listOps(DengBinaryListSectionPatch)
}

struct DengBinaryValuesPatch: Sendable, Equatable {
  let ops: [DengBinaryPatchOp]
  var hasListOps: Bool {
    ops.contains {
      if case .listOps = $0 { return true }
      return false
    }
  }
}

enum DengDgw2SliceEntry: Sendable, Equatable {
  case value(key: String, value: JSONValue)
  case screen(key: String, screen: DengUiScreen)
  case patch(key: String, patch: DengBinaryValuesPatch)
}

struct DengDgw2StepFrame: Sendable, Equatable {
  let ok: Bool
  let error: String?
  let rev: Int32
  let changed: Bool
  let pendingEffects: Int32
  let activeSubscriptions: Int32
  let changedSlices: [String]
  let slices: [DengDgw2SliceEntry]
  let effects: [JSONValue]
  let subOps: [JSONValue]
  let cancelledEffects: [Int32]
  let viewModel: JSONValue?
}

struct DengDgw2Reader {
  let bytes: [UInt8]
  var pos: Int
  let end: Int
  let strings: [String]

  mutating func readU8() throws -> UInt8 {
    guard pos < end else { throw DengBinaryWireError.truncatedTLV }
    let b = bytes[pos]
    pos += 1
    return b
  }

  mutating func readU16LE() throws -> UInt16 {
    guard pos + 2 <= end else { throw DengBinaryWireError.truncatedTLV }
    let v = UInt16(bytes[pos]) | (UInt16(bytes[pos + 1]) << 8)
    pos += 2
    return v
  }

  mutating func readI32LE() throws -> Int32 {
    guard pos + 4 <= end else { throw DengBinaryWireError.truncatedTLV }
    let raw = UInt32(bytes[pos])
      | (UInt32(bytes[pos + 1]) << 8)
      | (UInt32(bytes[pos + 2]) << 16)
      | (UInt32(bytes[pos + 3]) << 24)
    pos += 4
    return Int32(bitPattern: raw)
  }

  mutating func readF64LE() throws -> Double {
    guard pos + 8 <= end else { throw DengBinaryWireError.truncatedTLV }
    var raw: UInt64 = 0
    for i in 0..<8 {
      raw |= UInt64(bytes[pos + i]) << (i * 8)
    }
    pos += 8
    return Double(bitPattern: raw)
  }

  mutating func readUVarint() throws -> Int {
    var result: UInt32 = 0
    var shift: UInt32 = 0
    while shift < 35 {
      let b = UInt32(try readU8())
      result |= (b & 0x7F) << shift
      if (b & 0x80) == 0 {
        return Int(Int32(bitPattern: result))
      }
      shift += 7
    }
    throw DengBinaryWireError.truncatedTLV
  }

  mutating func readStringTable() throws -> [String] {
    let count = try readUVarint()
    var out: [String] = []
    out.reserveCapacity(count)
    for _ in 0..<count {
      let len = try readUVarint()
      guard len >= 0, pos + len <= end else { throw DengBinaryWireError.truncatedTLV }
      guard let s = String(bytes: bytes[pos..<(pos + len)], encoding: .utf8) else {
        throw DengBinaryWireError.invalidUTF8
      }
      pos += len
      out.append(s)
    }
    return out
  }

  mutating func readStrRef() throws -> String {
    let idx = try readUVarint()
    guard idx >= 0 && idx < strings.count else { throw DengBinaryWireError.truncatedTLV }
    return strings[idx]
  }

  mutating func readBval() throws -> JSONValue {
    let tag = try readU8()
    switch tag {
    case 0x00: return .null
    case 0x01: return .bool(false)
    case 0x02: return .bool(true)
    case 0x03: return .number(Double(try readI32LE()))
    case 0x04: return .number(try readF64LE())
    case 0x05: return .string(try readStrRef())
    case 0x06:
      let len = try readUVarint()
      guard len >= 0, pos + len <= end else { throw DengBinaryWireError.truncatedTLV }
      guard let s = String(bytes: bytes[pos..<(pos + len)], encoding: .utf8) else {
        throw DengBinaryWireError.invalidUTF8
      }
      pos += len
      return .string(s)
    case 0x07:
      let count = try readUVarint()
      var arr: [JSONValue] = []
      arr.reserveCapacity(count)
      for _ in 0..<count { arr.append(try readBval()) }
      return .array(arr)
    case 0x08:
      let count = try readUVarint()
      var obj: [String: JSONValue] = [:]
      obj.reserveCapacity(count)
      for _ in 0..<count {
        let k = try readStrRef()
        obj[k] = try readBval()
      }
      return .object(obj)
    default:
      throw DengBinaryWireError.unexpectedKind(tag)
    }
  }

  mutating func readText() throws -> DengUiText {
    let tag = try readU8()
    if tag == 0 {
      return .literal(try readStrRef())
    }
    if tag == 2 {
      let flags = try readU8()
      let lineLimit = (flags & 1) != 0 ? Int(try readI32LE()) : nil
      let selectable = (flags & 2) != 0
      let count = try readUVarint()
      var spans: [DengUiTextSpan] = []
      spans.reserveCapacity(count)
      for _ in 0..<count {
        let sflags = try readU8()
        let text = try readStrRef()
        let tone = (sflags & 32) != 0 ? DengUiTone.fromBinaryOrdinal(try readU8()) : nil
        let link = (sflags & 64) != 0 ? try readStrRef() : nil
        spans.append(DengUiTextSpan(
          text: text,
          bold: (sflags & 1) != 0,
          italic: (sflags & 2) != 0,
          code: (sflags & 4) != 0,
          strikethrough: (sflags & 8) != 0,
          underline: (sflags & 16) != 0,
          tone: tone,
          link: link
        ))
      }
      return .rich(spans: spans, lineLimit: lineLimit, selectable: selectable)
    }
    let key = try readStrRef()
    let count = try readUVarint()
    var args: [String: String] = [:]
    args.reserveCapacity(count)
    for _ in 0..<count {
      let k = try readStrRef()
      args[k] = try readStrRef()
    }
    return .key(key, args)
  }

  mutating func readIcon() throws -> DengUiIcon? {
    let tag = try readU8()
    switch tag {
    case 0: return nil
    case 1:
      let ord = try readU8()
      switch ord {
      case 0: return .sparkles
      case 1: return .person
      case 2: return .globe
      case 3: return .buildings
      case 4: return .chat
      case 5: return .wrench
      case 6: return .signOut
      case 7: return .search
      case 8: return .check
      case 9: return .refresh
      case 10: return .info
      case 11: return .warning
      case 12: return .shield
      case 13: return .clock
      case 14: return .home
      case 15: return .bookmark
      case 16: return .settings
      case 17: return .heart
      case 18: return .plus
      case 19: return .trash
      case 20: return .calendar
      case 21: return .mail
      default: return nil
      }
    case 2:
      return .svg(try readStrRef())
    case 3:
      return .asset(try readStrRef())
    default:
      throw DengBinaryWireError.unexpectedKind(tag)
    }
  }

  mutating func readConfirm() throws -> DengUiConfirm {
    let flags = try readU8()
    let title = try readText()
    let confirmLabel = try readText()
    let body = (flags & 1) != 0 ? try readText() : nil
    let cancelLabel = (flags & 2) != 0 ? try readText() : nil
    return DengUiConfirm(
      title: title,
      body: body,
      confirmLabel: confirmLabel,
      cancelLabel: cancelLabel,
      destructive: (flags & 4) != 0
    )
  }

  mutating func readAction() throws -> DengUiAction {
    let flags = try readU8()
    let eventJson = (flags & 1) != 0 ? try readBval() : nil
    let openSheet = (flags & 2) != 0 ? try readStrRef() : nil
    let dismissSheet = (flags & 4) != 0
    let confirm = (flags & 8) != 0 ? try readConfirm() : nil
    return DengUiAction(eventJson: eventJson, openSheet: openSheet, dismissSheet: dismissSheet, confirm: confirm)
  }

  mutating func readButton() throws -> DengUiButton {
    let flags = try readU8()
    let id = try readStrRef()
    let label = try readText()
    let role = DengUiButtonRole.fromBinaryOrdinal(try readU8()) ?? .secondary
    let action = try readAction()
    let icon = (flags & 1) != 0 ? try readIcon() : nil
    var appearance: [String: DengButtonLook]?
    if (flags & 4) != 0 {
      let raw = try readBval()
      appearance = DengUiScreen.decodeValue([String: DengButtonLook].self, from: raw)
    }
    var content: DengNode?
    if (flags & 8) != 0 {
      let node = try readNode()
      content = node.validPassive ? node : nil
    }
    return DengUiButton(id: id, label: label, icon: icon, role: role, disabled: (flags & 2) != 0, action: action, appearance: appearance, content: content)
  }

  mutating func readNodePaint() throws -> DengNode.Paint {
    let light = Int(try readI32LE())
    let dark = Int(try readI32LE())
    let opacity = Int(try readU8())
    return DengNode.Paint(light: light, dark: dark, opacity: opacity)
  }

  mutating func readNodeGradient() throws -> DengNode.Gradient {
    let kind = (try readU8()) == 1 ? "radial" : "linear"
    let angle = Int(try readI32LE())
    let cx = Int(try readI32LE())
    let cy = Int(try readI32LE())
    let count = try readUVarint()
    var stops: [DengNode.GradientStop] = []
    stops.reserveCapacity(count)
    for _ in 0..<count {
      let pos = Int(try readU8())
      let p = try readNodePaint()
      stops.append(DengNode.GradientStop(position: pos, paint: p))
    }
    return DengNode.Gradient(kind: kind, angle: angle, cx: cx, cy: cy, stops: stops)
  }

  mutating func readHostBinding() throws -> DengHostBinding {
    let srcKinds = ["gesture", "scroll", "geometry", "interaction", "clock"]
    let sk = Int(try readU8())
    let srcKind = sk < srcKinds.count ? srcKinds[sk] : "clock"
    let srcId = try readStrRef()
    let srcChan = try readStrRef()
    let exprKindOrd = try readU8()
    let expr: DengHostExpr
    if exprKindOrd == 0 {
      let ef = try readU8()
      let scale = (ef & 1) != 0 ? try readF64LE() : nil
      let offset = (ef & 2) != 0 ? try readF64LE() : nil
      let mn = (ef & 4) != 0 ? try readF64LE() : nil
      let mx = (ef & 8) != 0 ? try readF64LE() : nil
      expr = DengHostExpr(kind: "clamp", scale: scale, offset: offset, min: mn, max: mx, stops: nil, stiffness: nil, damping: nil)
    } else if exprKindOrd == 1 {
      let count = try readUVarint()
      var stops: [[Double]] = []
      stops.reserveCapacity(count)
      for _ in 0..<count {
        stops.append([try readF64LE(), try readF64LE()])
      }
      expr = DengHostExpr(kind: "interpolate", scale: nil, offset: nil, min: nil, max: nil, stops: stops, stiffness: nil, damping: nil)
    } else {
      let ef = try readU8()
      let scale = (ef & 1) != 0 ? try readF64LE() : nil
      let offset = (ef & 2) != 0 ? try readF64LE() : nil
      let k = (ef & 4) != 0 ? try readF64LE() : nil
      let c = (ef & 8) != 0 ? try readF64LE() : nil
      expr = DengHostExpr(kind: "spring", scale: scale, offset: offset, min: nil, max: nil, stops: nil, stiffness: k, damping: c)
    }
    let target = try readStrRef()
    return DengHostBinding(source: DengHostVarSource(kind: srcKind, id: srcId, channel: srcChan), expr: expr, target: target)
  }

  mutating func readShaderUniform() throws -> DengShaderUniform {
    let name = try readStrRef()
    let k = try readU8()
    if k == 0 {
      return DengShaderUniform(name: name, kind: "float", value: try readF64LE(), x: nil, y: nil, paint: nil)
    } else if k == 1 {
      return DengShaderUniform(name: name, kind: "vec2", value: nil, x: try readF64LE(), y: try readF64LE(), paint: nil)
    } else {
      return DengShaderUniform(name: name, kind: "color", value: nil, x: nil, y: nil, paint: try readNodePaint())
    }
  }

  private static func makeModifier(
    kind: String,
    top: Int? = nil, trailing: Int? = nil, bottom: Int? = nil, leading: Int? = nil,
    paint: DengNode.Paint? = nil, gradient: DengNode.Gradient? = nil, material: String? = nil,
    width: Int? = nil, height: Int? = nil, radius: Int? = nil, elevation: Int? = nil,
    ratio: CGFloat? = nil, alpha: CGFloat? = nil, factor: CGFloat? = nil, degrees: CGFloat? = nil,
    x: Int? = nil, y: Int? = nil,
    id: String? = nil, action: DengUiAction? = nil,
    actions: [DengUiButton]? = nil, leading_actions: [DengUiButton]? = nil, trailing_actions: [DengUiButton]? = nil,
    ms: Int? = nil, curve: String? = nil, stiffness: Double? = nil, damping: Double? = nil,
    fade: Bool? = nil, group: String? = nil,
    drag_type: String? = nil, payload: String? = nil, accepts: [String]? = nil,
    bindings: [DengHostBinding]? = nil, uniforms: [DengShaderUniform]? = nil,
    safe_top: Bool? = nil, safe_trailing: Bool? = nil, safe_bottom: Bool? = nil, safe_leading: Bool? = nil,
    label: DengUiText? = nil, hint: DengUiText? = nil, role: String? = nil
  ) -> DengNode.Modifier {
    DengNode.Modifier(
      kind: kind, top: top, trailing: trailing, bottom: bottom, leading: leading,
      paint: paint, gradient: gradient, material: material,
      width: width, height: height, radius: radius, elevation: elevation,
      ratio: ratio, alpha: alpha, factor: factor, degrees: degrees,
      x: x, y: y, id: id, action: action,
      actions: actions, leading_actions: leading_actions, trailing_actions: trailing_actions,
      ms: ms, curve: curve, stiffness: stiffness, damping: damping,
      fade: fade, group: group, drag_type: drag_type, payload: payload, accepts: accepts,
      bindings: bindings, uniforms: uniforms,
      safe_top: safe_top, safe_trailing: safe_trailing, safe_bottom: safe_bottom, safe_leading: safe_leading,
      label: label, hint: hint, role: role
    )
  }

  mutating func readNodeModifier() throws -> DengNode.Modifier {
    let curves = ["linear", "ease_in", "ease_out", "ease_in_out", "spring"]
    let roles = ["button", "header", "link", "image", "summary"]
    let k = try readU8()
    switch k {
    case 0:
      let mf = try readU8()
      let top = (mf & 1) != 0 ? try readUVarint() : nil
      let trailing = (mf & 2) != 0 ? try readUVarint() : nil
      let bottom = (mf & 4) != 0 ? try readUVarint() : nil
      let leading = (mf & 8) != 0 ? try readUVarint() : nil
      return Self.makeModifier(kind: "padding", top: top, trailing: trailing, bottom: bottom, leading: leading)
    case 1:
      return Self.makeModifier(kind: "background", paint: try readNodePaint())
    case 2:
      return Self.makeModifier(kind: "gradient", gradient: try readNodeGradient())
    case 3:
      let o = try readU8()
      let mat = o == 0 ? "thin" : (o == 2 ? "thick" : "regular")
      return Self.makeModifier(kind: "material", material: mat)
    case 4:
      let p = try readNodePaint()
      let mf = try readU8()
      let w = (mf & 1) != 0 ? try readUVarint() : nil
      let r = (mf & 2) != 0 ? try readUVarint() : nil
      return Self.makeModifier(kind: "border", paint: p, width: w, radius: r)
    case 5:
      return Self.makeModifier(kind: "clip_rounded", radius: try readUVarint())
    case 6:
      return Self.makeModifier(kind: "clip_circle")
    case 7:
      return Self.makeModifier(kind: "shadow", elevation: Int(try readU8()))
    case 8, 9, 10:
      let name = k == 8 ? "size" : (k == 9 ? "min_size" : "max_size")
      let mf = try readU8()
      let w = (mf & 1) != 0 ? try readUVarint() : nil
      let h = (mf & 2) != 0 ? try readUVarint() : nil
      return Self.makeModifier(kind: name, width: w, height: h)
    case 11:
      return Self.makeModifier(kind: "aspect_ratio", ratio: CGFloat(try readF64LE()))
    case 12:
      return Self.makeModifier(kind: "opacity", alpha: CGFloat(try readF64LE()))
    case 13:
      let mf = try readU8()
      let x = (mf & 1) != 0 ? Int(try readI32LE()) : nil
      let y = (mf & 2) != 0 ? Int(try readI32LE()) : nil
      return Self.makeModifier(kind: "offset", x: x, y: y)
    case 14:
      return Self.makeModifier(kind: "scale", factor: CGFloat(try readF64LE()))
    case 15:
      return Self.makeModifier(kind: "rotation", degrees: CGFloat(try readF64LE()))
    case 16:
      let id = try readStrRef()
      let rawAct = try readBval()
      let act = DengUiScreen.decodeValue(DengUiAction.self, from: rawAct)
      return Self.makeModifier(kind: "on_tap", id: id, action: act)
    case 17:
      let n = try readUVarint()
      var btns: [DengUiButton] = []
      btns.reserveCapacity(n)
      for _ in 0..<n {
        if let b = DengUiScreen.decodeValue(DengUiButton.self, from: try readBval()) { btns.append(b) }
      }
      return Self.makeModifier(kind: "context_menu", actions: btns)
    case 18:
      let ln = try readUVarint()
      var lead: [DengUiButton] = []
      lead.reserveCapacity(ln)
      for _ in 0..<ln {
        if let b = DengUiScreen.decodeValue(DengUiButton.self, from: try readBval()) { lead.append(b) }
      }
      let tn = try readUVarint()
      var trail: [DengUiButton] = []
      trail.reserveCapacity(tn)
      for _ in 0..<tn {
        if let b = DengUiScreen.decodeValue(DengUiButton.self, from: try readBval()) { trail.append(b) }
      }
      return Self.makeModifier(kind: "swipe_actions", leading_actions: lead.isEmpty ? nil : lead, trailing_actions: trail.isEmpty ? nil : trail)
    case 19:
      let co = Int(try readU8())
      let curve = co < curves.count ? curves[co] : "spring"
      let mf = try readU8()
      let ms = (mf & 1) != 0 ? try readUVarint() : nil
      let st = (mf & 2) != 0 ? try readF64LE() : nil
      let dp = (mf & 4) != 0 ? try readF64LE() : nil
      return Self.makeModifier(kind: "animate", ms: ms, curve: curve, stiffness: st, damping: dp)
    case 20:
      let co = Int(try readU8())
      let curve = co < curves.count ? curves[co] : "spring"
      let mf = try readU8()
      let fade = (mf & 1) != 0 ? ((try readU8()) != 0) : nil
      let x = (mf & 2) != 0 ? Int(try readI32LE()) : nil
      let y = (mf & 4) != 0 ? Int(try readI32LE()) : nil
      let factor = (mf & 8) != 0 ? CGFloat(try readF64LE()) : nil
      let ms = (mf & 16) != 0 ? try readUVarint() : nil
      let st = (mf & 32) != 0 ? try readF64LE() : nil
      let dp = (mf & 64) != 0 ? try readF64LE() : nil
      return Self.makeModifier(kind: "transition", factor: factor, x: x, y: y, ms: ms, curve: curve, stiffness: st, damping: dp, fade: fade)
    case 21:
      let id = try readStrRef()
      let hasG = (try readU8()) != 0
      let group = hasG ? try readStrRef() : nil
      return Self.makeModifier(kind: "matched_id", id: id, group: group)
    case 22:
      let id = try readStrRef()
      let dt = try readStrRef()
      let pl = try readStrRef()
      return Self.makeModifier(kind: "draggable", id: id, drag_type: dt, payload: pl)
    case 23:
      let id = try readStrRef()
      let n = try readUVarint()
      var acc: [String] = []
      acc.reserveCapacity(n)
      for _ in 0..<n { acc.append(try readStrRef()) }
      let hasAct = (try readU8()) != 0
      let act = hasAct ? DengUiScreen.decodeValue(DengUiAction.self, from: try readBval()) : nil
      return Self.makeModifier(kind: "drop_target", id: id, action: act, accepts: acc)
    case 24:
      let n = try readUVarint()
      var bs: [DengHostBinding] = []
      bs.reserveCapacity(n)
      for _ in 0..<n { bs.append(try readHostBinding()) }
      return Self.makeModifier(kind: "host_bind", bindings: bs)
    case 25:
      let id = try readStrRef()
      let un = try readUVarint()
      var us: [DengShaderUniform] = []
      us.reserveCapacity(un)
      for _ in 0..<un { us.append(try readShaderUniform()) }
      let bn = try readUVarint()
      var bs: [DengHostBinding] = []
      bs.reserveCapacity(bn)
      for _ in 0..<bn { bs.append(try readHostBinding()) }
      return Self.makeModifier(kind: "effect", id: id, bindings: bs.isEmpty ? nil : bs, uniforms: us.isEmpty ? nil : us)
    case 26:
      let mask = try readU8()
      return Self.makeModifier(
        kind: "safe_area_inset",
        safe_top: (mask & 1) != 0 ? true : nil,
        safe_trailing: (mask & 2) != 0 ? true : nil,
        safe_bottom: (mask & 4) != 0 ? true : nil,
        safe_leading: (mask & 8) != 0 ? true : nil
      )
    case 27:
      let mask = try readU8()
      let p = (mask & 1) != 0 ? try readNodePaint() : nil
      let f = (mask & 2) != 0 ? CGFloat(try readF64LE()) : nil
      let a = (mask & 4) != 0 ? CGFloat(try readF64LE()) : nil
      return Self.makeModifier(kind: "hover_style", paint: p, alpha: a, factor: f)
    default:
      let mask = try readU8()
      let lbl = (mask & 1) != 0 ? DengUiScreen.decodeValue(DengUiText.self, from: try readBval()) : nil
      let hnt = (mask & 2) != 0 ? DengUiScreen.decodeValue(DengUiText.self, from: try readBval()) : nil
      let ro = (mask & 4) != 0 ? Int(try readU8()) : nil
      let role = ro.map { $0 < roles.count ? roles[$0] : "summary" }
      return Self.makeModifier(kind: "accessibility", label: lbl, hint: hnt, role: role)
    }
  }

  mutating func readNode() throws -> DengNode {
    let kinds = ["column", "row", "overlay", "wrap", "scroll", "pager", "refresh", "spacer", "text", "image", "custom", "item"]
    let aligns = ["start", "center", "end", "stretch"]
    let axes = ["", "horizontal", "vertical"]
    let snaps: [String?] = [nil, "page", "aligned"]
    let ko = Int(try readU8())
    let kind = ko < kinds.count ? kinds[ko] : "item"
    let meta = Int(try readU8())
    let align = aligns[meta & 3]
    let axis = axes[(meta >> 2) & 3]
    let snap = snaps[(meta >> 4) & 3]
    let flags = Int(try readU16LE())
    let slot = (flags & 1) != 0 ? try readUVarint() : -1
    let gap = (flags & 2) != 0 ? try readUVarint() : 0
    let runGap = (flags & 4) != 0 ? try readUVarint() : 0
    let below = (flags & 8) != 0 ? try readUVarint() : 0
    let weight = (flags & 16) != 0 ? try readUVarint() : 0
    var children: [DengNode] = []
    if (flags & 32) != 0 {
      let n = try readUVarint()
      children.reserveCapacity(n)
      for _ in 0..<n { children.append(try readNode()) }
    }
    var typography: DengNode.Typography?
    if (flags & 64) != 0 {
      let size = try readUVarint()
      let tw = try readUVarint()
      let lh = CGFloat(try readF64LE())
      let tr = CGFloat(try readF64LE())
      let heading = Int(try readU8())
      let tf = try readU8()
      let color = (tf & 1) != 0 ? try readNodePaint() : nil
      let grad = (tf & 2) != 0 ? try readNodeGradient() : nil
      typography = DengNode.Typography(size: size, weight: tw, heading: heading, line_height: lh, tracking: tr, color: color, gradient: grad)
    }
    var image: DengNode.Asset?
    if (flags & 128) != 0 {
      let src = try readStrRef()
      let dark = try readStrRef()
      let fit = (try readU8()) == 1 ? "cover" : "contain"
      let ratio = CGFloat(try readF64LE())
      image = DengNode.Asset(src: src, dark: dark, fit: fit, ratio: ratio)
    }
    var custom: DengNode.CustomSlot?
    if (flags & 256) != 0 {
      custom = DengNode.CustomSlot(id: try readStrRef(), slice: try readStrRef(), ratio: CGFloat(try readF64LE()))
    }
    var control: DengNode.Control?
    if (flags & 512) != 0 {
      let cv = Int(try readU8())
      let styles = ["automatic", "plain", "outlined", "filled"]
      control = DengNode.Control(style: styles[cv & 3], vertical: (cv & 4) != 0)
    }
    let caption = (flags & 1024) != 0 ? DengUiScreen.decodeValue(DengUiText.self, from: try readBval()) : nil
    let gesture = (flags & 2048) != 0 ? DengUiScreen.decodeValue(DengGestureSpec.self, from: try readBval()) : nil
    let pager = (flags & 4096) != 0 ? DengUiScreen.decodeValue(DengNode.Pager.self, from: try readBval()) : nil
    let refresh = (flags & 8192) != 0 ? DengUiScreen.decodeValue(DengNode.Refresh.self, from: try readBval()) : nil
    var modifiers: [DengNode.Modifier]?
    if (flags & 16384) != 0 {
      let n = try readUVarint()
      var ms: [DengNode.Modifier] = []
      ms.reserveCapacity(n)
      for _ in 0..<n { ms.append(try readNodeModifier()) }
      modifiers = ms
    }
    return DengNode(
      kind: kind, align: align, axis: axis,
      slot: slot, gap: gap, run_gap: runGap, below: below, weight: weight,
      children: children, typography: typography, image: image, custom: custom,
      gesture: gesture, pager: pager, refresh: refresh, control: control,
      caption: caption, modifiers: modifiers, snap: snap
    )
  }

  mutating func readToast() throws -> DengUiToast {
    let flags = try readU8()
    let id = try readStrRef()
    let message = try readText()
    let tone = DengUiTone.fromBinaryOrdinal(try readU8()) ?? .default
    let durationMs = Int(try readI32LE())
    let action = (flags & 1) != 0 ? try readButton() : nil
    let onDismiss = (flags & 2) != 0 ? try readAction() : nil
    return DengUiToast(id: id, message: message, tone: tone, durationMs: durationMs, action: action, onDismiss: onDismiss)
  }

  mutating func readFocus() throws -> DengUiFocus {
    let id = try readStrRef()
    let seq = Int(try readI32LE())
    return DengUiFocus(id: id, seq: seq)
  }

  mutating func readScrollTarget() throws -> DengUiScrollTarget {
    let id = try readStrRef()
    let anchor = DengUiScrollAnchor.fromBinaryOrdinal(try readU8()) ?? .start
    let animated = (try readU8()) != 0
    let seq = Int(try readI32LE())
    return DengUiScrollTarget(id: id, anchor: anchor, animated: animated, seq: seq)
  }

  mutating func readBanner() throws -> DengUiBanner {
    let flags = try readU8()
    let id = try readStrRef()
    let text = try readText()
    let tone = DengUiTone.fromBinaryOrdinal(try readU8()) ?? .default
    let icon = (flags & 1) != 0 ? try readIcon() : nil
    let retryAction = (flags & 2) != 0 ? try readAction() : nil
    let retryLabel = (flags & 4) != 0 ? try readText() : nil
    return DengUiBanner(id: id, text: text, tone: tone, icon: icon, retryAction: retryAction, retryLabel: retryLabel)
  }

  mutating func readChoice() throws -> DengUiChoice {
    let flags = try readU8()
    let value = try readStrRef()
    let label = try readText()
    let detail = (flags & 1) != 0 ? try readText() : nil
    let icon = (flags & 2) != 0 ? try readIcon() : nil
    return DengUiChoice(value: value, label: label, detail: detail, icon: icon)
  }

  mutating func readAccessory() throws -> DengUiAccessory {
    let tag = try readU8()
    switch tag {
    case 0: return .empty
    case 1: return .chevron
    case 2: return .checkmark
    case 3: return .badge(try readText())
    default: throw DengBinaryWireError.unexpectedKind(tag)
    }
  }

  mutating func readPalette() throws -> DengUiPalette {
    DengUiPalette(
      page: Int(try readI32LE()),
      surface: Int(try readI32LE()),
      ink: Int(try readI32LE()),
      muted: Int(try readI32LE()),
      accent: Int(try readI32LE())
    )
  }

  mutating func readStyle() throws -> DengUiStyle {
    DengUiStyle(
      light: try readPalette(),
      dark: try readPalette(),
      inset: Int(try readI32LE()),
      gap: Int(try readI32LE()),
      radius: Int(try readI32LE()),
      min_column: Int(try readI32LE()),
      max_width: Int(try readI32LE()),
      motion_ms: Int(try readI32LE()),
      serif: (try readU8()) != 0
    )
  }

  mutating func readGroup() throws -> DengUiGroup {
    let count = Int(try readI32LE())
    let columns = Int(try readI32LE())
    let minColumn = Int(try readI32LE())
    let ms = Int(try readI32LE())
    let curve: DengUiMotion.Curve
    switch try readU8() {
    case 0: curve = .Linear
    case 2: curve = .EaseInOut
    default: curve = .EaseOut
    }
    let fade = (try readU8()) != 0
    let rise = Int(try readI32LE())
    let scale = Int(try readI32LE())
    return DengUiGroup(
      count: count,
      columns: columns,
      min_column: minColumn,
      motion: DengUiMotion(ms: ms, curve: curve, fade: fade, rise: rise, scale: scale)
    )
  }

  mutating func readNavigation() throws -> DengUiNavigation {
    let nflags = try readU8()
    let section = try readStrRef()
    let selected = try readStrRef()
    let railWidth = Int(try readI32LE())
    let style = (nflags & 1) != 0 ? try readStrRef() : nil
    var destinations: [String]? = nil
    if (nflags & 2) != 0 {
      let count = try readUVarint()
      var ds: [String] = []
      ds.reserveCapacity(count)
      for _ in 0..<count { ds.append(try readStrRef()) }
      destinations = ds
    }
    return DengUiNavigation(section: section, selected: selected, railWidth: railWidth, style: style, destinations: destinations)
  }

  mutating func readFloatingBars() throws -> DengUiFloatingBars {
    let bflags = try readU8()
    let navigation = (bflags & 1) != 0 ? try readStrRef() : nil
    let toolbar = (bflags & 2) != 0 ? try readStrRef() : nil
    return DengUiFloatingBars(navigation: navigation, toolbar: toolbar)
  }

  mutating func readPresentation() throws -> DengUiPresentation {
    let pflags = try readU8()
    let id = try readStrRef()
    let onDismiss = try readBval()
    let split: Bool? = (pflags & 1) != 0 ? true : nil
    var placement: String? = nil
    if (pflags & 2) != 0 {
      switch try readU8() {
      case 1: placement = "bottom"
      case 2: placement = "fullscreen"
      default: placement = nil
      }
    }
    return DengUiPresentation(id: id, onDismiss: onDismiss, split: split, placement: placement)
  }

  mutating func readRoute() throws -> (DengRoutePath, Bool?) {
    let rflags = try readU8()
    let presented = (rflags & 1) != 0
    let allowsExit: Bool? = (rflags & 2) != 0 ? true : nil
    let version = Int(try readI32LE())
    let tab = Int(try readI32LE())
    let pathCount = try readUVarint()
    var path: [Int] = []
    path.reserveCapacity(pathCount)
    for _ in 0..<pathCount { path.append(Int(try readI32LE())) }
    let retCount = try readUVarint()
    var retained: [Int] = []
    retained.reserveCapacity(retCount)
    for _ in 0..<retCount { retained.append(Int(try readI32LE())) }
    return (DengRoutePath(version: version, tab: tab, path: path, retained: retained, presented: presented), allowsExit)
  }

  mutating func readMotionTheme() throws -> DengMotionTheme {
    DengMotionTheme([
      "route_ms": Int(try readI32LE()),
      "tab_ms": Int(try readI32LE()),
      "card_ms": Int(try readI32LE()),
      "fade_ms": Int(try readI32LE()),
      "press_ms": Int(try readI32LE()),
      "release_ms": Int(try readI32LE()),
      "press_percent": Int(try readI32LE()),
      "parallax_percent": Int(try readI32LE()),
      "corner": Int(try readI32LE()),
    ])
  }

  mutating func readShortcut() throws -> DengUiShortcut {
    let sflags = try readU8()
    let id = try readStrRef()
    let key = try readStrRef()
    let modCount = try readUVarint()
    var modifiers: [DengUiKeyModifier] = []
    modifiers.reserveCapacity(modCount)
    for _ in 0..<modCount {
      modifiers.append(DengUiKeyModifier.fromBinaryOrdinal(try readU8()) ?? .primary)
    }
    let action = try readAction()
    let label = (sflags & 1) != 0 ? try readText() : nil
    return DengUiShortcut(id: id, key: key, modifiers: modifiers, label: label, action: action, allowInInput: (sflags & 2) != 0)
  }

  mutating func readNavStack() throws -> DengUiNavStack {
    let count = try readUVarint()
    var entries: [DengUiNavEntry] = []
    entries.reserveCapacity(count)
    for _ in 0..<count {
      let id = try readStrRef()
      let title = try readText()
      let secCount = try readUVarint()
      var secs: [DengUiSection] = []
      secs.reserveCapacity(secCount)
      for _ in 0..<secCount { secs.append(try readSection()) }
      entries.append(DengUiNavEntry(id: id, title: title, sections: secs))
    }
    return DengUiNavStack(entries: entries, onPop: try readAction())
  }

  mutating func readPopover() throws -> DengUiPopover {
    let id = try readStrRef()
    let anchorId = try readStrRef()
    let edge: String
    switch try readU8() {
    case 0: edge = "top"
    case 1: edge = "bottom"
    case 2: edge = "leading"
    case 3: edge = "trailing"
    default: edge = "bottom"
    }
    let secCount = try readUVarint()
    var secs: [DengUiSection] = []
    secs.reserveCapacity(secCount)
    for _ in 0..<secCount { secs.append(try readSection()) }
    return DengUiPopover(id: id, anchorId: anchorId, edge: edge, sections: secs, onDismiss: try readAction())
  }

  mutating func readItem() throws -> DengUiItem {
    let kind = try readU8()
    switch kind {
    case 0: // Row
      let flags = try readU8()
      let id = try readStrRef()
      let title = try readText()
      let tone = DengUiTone.fromBinaryOrdinal(try readU8()) ?? .default
      let subtitle = (flags & 1) != 0 ? try readText() : nil
      let value = (flags & 2) != 0 ? try readText() : nil
      let icon = (flags & 4) != 0 ? try readIcon() : nil
      let disabled = (flags & 8) != 0
      let action = (flags & 16) != 0 ? try readAction() : nil
      var actions: [DengUiButton] = []
      if (flags & 32) != 0 {
        let count = try readUVarint()
        actions.reserveCapacity(count)
        for _ in 0..<count { actions.append(try readButton()) }
      }
      let accessory: DengUiAccessory = (flags & 64) != 0 ? try readAccessory() : .empty
      var content: DengNode?
      if (flags & 128) != 0 {
        let node = try readNode()
        content = node.validPassive ? node : nil
      }
      return .row(id: id, title: title, subtitle: subtitle, value: value, icon: icon, tone: tone, accessory: accessory, disabled: disabled, action: action, actions: actions, content: content)
    case 1: // Slider
      let flags = try readU8()
      let id = try readStrRef()
      let title = try readText()
      let value = try readF64LE()
      let minVal = try readF64LE()
      let maxVal = try readF64LE()
      let step = try readF64LE()
      let label = (flags & 1) != 0 ? try readText() : nil
      return .slider(id: id, title: title, value: value, min: minVal, max: maxVal, step: step, label: label, disabled: (flags & 2) != 0)
    case 2: // TextField
      let flags = try readU16LE()
      let id = try readStrRef()
      let title = try readText()
      let value = try readStrRef()
      let placeholder = (flags & 1) != 0 ? try readText() : nil
      let keyboard = (flags & 32) != 0 ? (DengUiKeyboard.fromBinaryOrdinal(try readU8()) ?? .default) : .default
      let submitLabel = (flags & 64) != 0 ? (DengUiSubmitLabel.fromBinaryOrdinal(try readU8()) ?? .default) : .default
      let onSubmit = (flags & 8) != 0 ? try readAction() : nil
      let error = (flags & 16) != 0 ? try readText() : nil
      return .textField(id: id, title: title, value: value, placeholder: placeholder, disabled: (flags & 2) != 0, secure: (flags & 4) != 0, keyboard: keyboard, submitLabel: submitLabel, onSubmit: onSubmit, error: error)
    case 3: // TextArea
      let flags = try readU8()
      let id = try readStrRef()
      let title = try readText()
      let value = try readStrRef()
      let minLines = Int(try readI32LE())
      let maxLines = Int(try readI32LE())
      let placeholder = (flags & 1) != 0 ? try readText() : nil
      let error = (flags & 4) != 0 ? try readText() : nil
      return .textField(id: id, title: title, value: value, placeholder: placeholder, disabled: (flags & 2) != 0, minLines: minLines, maxLines: maxLines, error: error)
    case 4: // Toggle
      let flags = try readU8()
      let id = try readStrRef()
      let title = try readText()
      let subtitle = (flags & 2) != 0 ? try readText() : nil
      let action = try readAction()
      return .toggle(id: id, title: title, subtitle: subtitle, checked: (flags & 1) != 0, action: action)
    case 5: // DatePicker
      let flags = try readU8()
      let id = try readStrRef()
      let title = try readText()
      let value = try readStrRef()
      let mode = DengUiDateMode.fromBinaryOrdinal(try readU8()) ?? .date
      let minVal = (flags & 1) != 0 ? try readStrRef() : nil
      let maxVal = (flags & 2) != 0 ? try readStrRef() : nil
      return .datePicker(id: id, title: title, value: value, mode: mode, min: minVal, max: maxVal, disabled: (flags & 4) != 0)
    case 6: // SearchPicker
      let flags = try readU8()
      let id = try readStrRef()
      let title = try readText()
      let selected = (flags & 1) != 0 ? try readStrRef() : nil
      let placeholder = (flags & 2) != 0 ? try readText() : nil
      let count = try readUVarint()
      var opts: [DengUiChoice] = []
      opts.reserveCapacity(count)
      for _ in 0..<count { opts.append(try readChoice()) }
      return .searchPicker(id: id, title: title, selected: selected, options: opts, placeholder: placeholder, clearable: (flags & 4) != 0, disabled: (flags & 8) != 0)
    case 7: // Progress
      let flags = try readU8()
      let id = try readStrRef()
      let title = try readText()
      let label = try readText()
      let completed: Int32? = (flags & 1) != 0 ? try readI32LE() : nil
      let total = try readI32LE()
      return .progress(id: id, title: title, label: label, completed: completed, total: total)
    case 8: // Button
      return .button(try readButton())
    case 9: // Banner
      return .banner(try readBanner())
    case 10: // Divider
      return .divider
    case 11: // GenericBval
      let raw = try readBval()
      return DengUiScreen.decodeValue(DengUiItem.self, from: raw) ?? .divider
    case 12: // Picker
      let id = try readStrRef()
      let title = try readText()
      let style = DengUiPickerStyle.fromBinaryOrdinal(try readU8()) ?? .segmented
      let selected = try readStrRef()
      let count = try readUVarint()
      var opts: [DengUiOption] = []
      opts.reserveCapacity(count)
      for _ in 0..<count {
        opts.append(DengUiOption(value: try readStrRef(), label: try readText(), action: try readAction()))
      }
      return .picker(id: id, title: title, style: style, selected: selected, options: opts)
    case 13: // Menu
      let flags = try readU8()
      let id = try readStrRef()
      let title = try readText()
      let icon = (flags & 1) != 0 ? try readIcon() : nil
      let count = try readUVarint()
      var actions: [DengUiButton] = []
      actions.reserveCapacity(count)
      for _ in 0..<count { actions.append(try readButton()) }
      var content: DengNode?
      if (flags & 4) != 0 {
        let node = try readNode()
        content = node.validPassive ? node : nil
      }
      return .menu(id: id, title: title, icon: icon, disabled: (flags & 2) != 0, actions: actions, content: content)
    case 14: // Table
      let flags = try readU8()
      let id = try readStrRef()
      let title = try readText()
      let colCount = try readUVarint()
      var columns: [DengUiTableColumn] = []
      columns.reserveCapacity(colCount)
      for _ in 0..<colCount {
        let cflags = try readU8()
        let cid = try readStrRef()
        let ctitle = try readText()
        let align: DengUiColumnAlign? = (cflags & 4) != 0 ? (DengUiColumnAlign.fromBinaryOrdinal(try readU8()) ?? .start) : nil
        let width: Int? = (cflags & 2) != 0 ? Int(try readI32LE()) : nil
        columns.append(DengUiTableColumn(id: cid, title: ctitle, align: align, sortable: (cflags & 1) != 0 ? true : nil, width: width))
      }
      let rowCount = try readUVarint()
      var rows: [DengUiTableRow] = []
      rows.reserveCapacity(rowCount)
      for _ in 0..<rowCount {
        let rflags = try readU8()
        let rid = try readStrRef()
        let cellCount = try readUVarint()
        var cells: [DengUiText] = []
        cells.reserveCapacity(cellCount)
        for _ in 0..<cellCount { cells.append(try readText()) }
        let action = (rflags & 1) != 0 ? try readAction() : nil
        var cellContents: [Int: DengNode]?
        if (rflags & 2) != 0 {
          let ccCount = try readUVarint()
          var cc: [Int: DengNode] = [:]
          cc.reserveCapacity(ccCount)
          for _ in 0..<ccCount {
            let colIdx = try readUVarint()
            let node = try readNode()
            if node.validInteractiveSlot {
              cc[colIdx] = node
            }
          }
          if !cc.isEmpty { cellContents = cc }
        }
        rows.append(DengUiTableRow(id: rid, cells: cells, action: action, cellContents: cellContents))
      }
      let sort: DengUiTableSort? = (flags & 1) != 0
        ? DengUiTableSort(column: try readStrRef(), direction: DengUiSortDirection.fromBinaryOrdinal(try readU8()) ?? .asc)
        : nil
      return .table(id: id, title: title, columns: columns, rows: rows, sort: sort, striped: (flags & 2) != 0)
    default:
      throw DengBinaryWireError.unexpectedKind(kind)
    }
  }

  mutating func readSection() throws -> DengUiSection {
    let id = try readStrRef()
    let flags = try readU8()
    let header = (flags & 1) != 0 ? try readText() : nil
    let footer = (flags & 2) != 0 ? try readText() : nil
    let composition: DengNode? = (flags & 16) != 0 ? try readNode() : nil
    var grid: DengUiGridLayout?
    if (flags & 32) != 0 {
      let gflags = try readU8()
      let cols = (gflags & 1) != 0 ? Int(try readI32LE()) : nil
      let minW = (gflags & 2) != 0 ? Int(try readI32LE()) : nil
      let spacing = Int(try readI32LE())
      grid = DengUiGridLayout(columns: cols, minWidth: minW, spacing: spacing)
    }
    let itemCount = try readUVarint()
    var items: [DengUiItem] = []
    items.reserveCapacity(itemCount)
    for _ in 0..<itemCount { items.append(try readItem()) }
    return DengUiSection(id: id, header: header, footer: footer, items: items, stickyHeader: (flags & 4) != 0, reorderable: (flags & 8) != 0, grid: grid, composition: composition)
  }

  mutating func readScreen() throws -> DengUiScreen {
    let id = try readStrRef()
    let title = try readText()
    let titleMode = DengUiTitleMode.fromBinaryOrdinal(try readU8()) ?? .large
    let flags = try readU16LE()
    let secCount = try readUVarint()
    var sections: [DengUiSection] = []
    sections.reserveCapacity(secCount)
    for _ in 0..<secCount { sections.append(try readSection()) }
    let sheetCount = try readUVarint()
    var sheets: [DengUiSheet] = []
    sheets.reserveCapacity(sheetCount)
    for _ in 0..<sheetCount {
      let sid = try readStrRef()
      let stitle = try readText()
      let ssecCount = try readUVarint()
      var ssecs: [DengUiSection] = []
      ssecs.reserveCapacity(ssecCount)
      for _ in 0..<ssecCount { ssecs.append(try readSection()) }
      sheets.append(DengUiSheet(id: sid, title: stitle, sections: ssecs))
    }
    let selectedRow = (flags & 1) != 0 ? try readStrRef() : nil
    let rowSource = (flags & 2) != 0 ? try readStrRef() : nil
    let toast = (flags & 4) != 0 ? try readToast() : nil
    let focus = (flags & 8) != 0 ? try readFocus() : nil
    var search: DengUiSearch?
    if (flags & 16) != 0 {
      let sflags = try readU8()
      let sid = try readStrRef()
      let sval = try readStrRef()
      let placeholder = (sflags & 1) != 0 ? try readText() : nil
      let onSubmit = (sflags & 4) != 0 ? try readAction() : nil
      search = DengUiSearch(id: sid, value: sval, placeholder: placeholder, disabled: (sflags & 2) != 0, onSubmit: onSubmit)
    }
    var refresh: DengUiRefresh?
    if (flags & 32) != 0 {
      let refreshing = (try readU8()) != 0
      let action = try readAction()
      refresh = DengUiRefresh(action: action, refreshing: refreshing)
    }
    var labels: DengUiLabels?
    if (flags & 64) != 0 {
      labels = DengUiLabels(done: try readStrRef(), cancel: try readStrRef(), retry: try readStrRef())
    }
    var style: DengUiStyle?
    var layout: [DengUiGroup]?
    var sheetRows: [String: String]?
    var presentation: DengUiPresentation?
    var navigation: DengUiNavigation?
    var floatingBars: DengUiFloatingBars?
    var route: DengRoutePath?
    var allowsExit: Bool?
    var motionTheme: DengMotionTheme?
    var shortcuts: [DengUiShortcut]?
    var navStack: DengUiNavStack?
    var popover: DengUiPopover?
    let scrollTo = (flags & 256) != 0 ? try readScrollTarget() : nil
    if (flags & 512) != 0 { style = try readStyle() }
    if (flags & 1024) != 0 {
      let gCount = try readUVarint()
      var groups: [DengUiGroup] = []
      groups.reserveCapacity(gCount)
      for _ in 0..<gCount { groups.append(try readGroup()) }
      layout = groups
    }
    if (flags & 2048) != 0 { navigation = try readNavigation() }
    if (flags & 4096) != 0 { floatingBars = try readFloatingBars() }
    if (flags & 8192) != 0 { presentation = try readPresentation() }
    if (flags & 16384) != 0 {
      let extFlags = try readU8()
      if (extFlags & 1) != 0 {
        let (r, exit) = try readRoute()
        route = r
        allowsExit = exit
      }
      if (extFlags & 2) != 0 { motionTheme = try readMotionTheme() }
      if (extFlags & 4) != 0 {
        let count = try readUVarint()
        var map: [String: String] = [:]
        map.reserveCapacity(count)
        for _ in 0..<count { map[try readStrRef()] = try readStrRef() }
        sheetRows = map
      }
      if (extFlags & 8) != 0 {
        let count = try readUVarint()
        var list: [DengUiShortcut] = []
        list.reserveCapacity(count)
        for _ in 0..<count { list.append(try readShortcut()) }
        shortcuts = list
      }
      if (extFlags & 16) != 0 { navStack = try readNavStack() }
      if (extFlags & 32) != 0 { popover = try readPopover() }
    }
    return DengUiScreen(
      id: id, title: title, titleMode: titleMode, sections: sections, sheets: sheets,
      style: style, layout: layout, sheetRows: sheetRows, rowSource: rowSource, selectedRow: selectedRow,
      presentation: presentation, navigation: navigation, floatingBars: floatingBars, route: route, allowsExit: allowsExit,
      motionTheme: motionTheme, labels: labels, refresh: refresh, toast: toast,
      search: search, focus: focus, scrollTo: scrollTo, shortcuts: shortcuts ?? [],
      navStack: navStack, popover: popover
    )
  }

  mutating func readPatch() throws -> DengBinaryValuesPatch {
    let count = try readUVarint()
    var ops: [DengBinaryPatchOp] = []
    ops.reserveCapacity(count)
    for _ in 0..<count {
      let op = try readU8()
      switch op {
      case 0x01: ops.append(.screenTitle(try readText()))
      case 0x02:
        let has = (try readU8()) != 0
        ops.append(.selectedRow(has ? try readStrRef() : nil))
      case 0x03:
        let has = (try readU8()) != 0
        ops.append(.toast(has ? try readToast() : nil))
      case 0x04:
        let has = (try readU8()) != 0
        ops.append(.focus(has ? try readFocus() : nil))
      case 0x10:
        let has = (try readU8()) != 0
        ops.append(.scrollTo(has ? try readScrollTarget() : nil))
      case 0x05:
        ops.append(.slotTitle(id: try readStrRef(), try readText()))
      case 0x06:
        let id = try readStrRef()
        let has = (try readU8()) != 0
        ops.append(.slotSubtitle(id: id, has ? try readText() : nil))
      case 0x07:
        let id = try readStrRef()
        let has = (try readU8()) != 0
        ops.append(.slotValueText(id: id, has ? try readText() : nil))
      case 0x08:
        let id = try readStrRef()
        ops.append(.slotNumber(id: id, try readF64LE()))
      case 0x09:
        let id = try readStrRef()
        let has = (try readU8()) != 0
        ops.append(.slotLabelText(id: id, has ? try readText() : nil))
      case 0x0A:
        let id = try readStrRef()
        ops.append(.slotString(id: id, try readStrRef()))
      case 0x0B:
        let id = try readStrRef()
        let has = (try readU8()) != 0
        ops.append(.slotErrorText(id: id, has ? try readText() : nil))
      case 0x0C:
        let id = try readStrRef()
        let has = (try readU8()) != 0
        ops.append(.slotChoice(id: id, has ? try readStrRef() : nil))
      case 0x0D:
        let id = try readStrRef()
        ops.append(.slotBool(id: id, (try readU8()) != 0))
      case 0x0E:
        let id = try readStrRef()
        let has = (try readU8()) != 0
        let completed: Int32? = has ? try readI32LE() : nil
        ops.append(.slotProgress(id: id, completed: completed, label: try readText()))
      case 0x0F:
        let hasSheet = (try readU8()) != 0
        let sheetID = hasSheet ? try readStrRef() : nil
        let sectionID = try readStrRef()
        let listCount = try readUVarint()
        var listOps: [DengBinaryListOp] = []
        listOps.reserveCapacity(listCount)
        for _ in 0..<listCount {
          let lop = try readU8()
          switch lop {
          case 0: listOps.append(.remove(id: try readStrRef()))
          case 1: listOps.append(.move(id: try readStrRef(), index: try readUVarint()))
          case 2: listOps.append(.insert(index: try readUVarint(), item: try readItem()))
          default: throw DengBinaryWireError.unexpectedKind(lop)
          }
        }
        ops.append(.listOps(DengBinaryListSectionPatch(sheetID: sheetID, sectionID: sectionID, ops: listOps)))
      default:
        throw DengBinaryWireError.unexpectedKind(op)
      }
    }
    return DengBinaryValuesPatch(ops: ops)
  }
}
