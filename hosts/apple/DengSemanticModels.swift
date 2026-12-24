import Foundation
import SwiftUI
import Combine
import Observation

#if (DENGUI_IOS_CAPTURE && targetEnvironment(simulator)) || (DENGUI_SEMANTIC_PROBE && os(macOS))
// Read the active host state too. A local sheet can be opened or
// dismissed without sending any event through the application core.
struct DengCapturePresentation: Equatable {
  let sheet: String?
  let split: Bool
  let locale: String
  let rtl: Bool
  let fontScale: CGFloat
  let reduceMotion: Bool
}
@MainActor let dengCapturePresentation = CurrentValueSubject<DengCapturePresentation, Never>(
  DengCapturePresentation(sheet: nil, split: false, locale: "", rtl: false, fontScale: 1, reduceMotion: false)
)

extension View {
  // Only the temporary capture root sees these overrides.
  func dengCapturePreferences(_ tag: String, rtl: Bool, reduceMotion: Bool) -> some View {
    transformEnvironment(\.locale) { if !tag.isEmpty { $0 = Locale(identifier: tag) } }
      .transformEnvironment(\.layoutDirection) {
        if rtl || !tag.isEmpty { $0 = rtl ? .rightToLeft : .leftToRight }
      }
      .environment(\.dengCaptureReduceMotion, reduceMotion)
  }
}
#endif

#if DENGUI_IOS_CAPTURE && targetEnvironment(simulator)
// Keep test-only counters out of production event handling.
@MainActor let dengCapturedActions = CurrentValueSubject<Int, Never>(0)
#endif

#if DENGUI_SEMANTIC_PROBE
// Optional test instrumentation. The host can inspect render work without
// adding test callbacks to its screen or exposing a debug server.
@MainActor
enum DengSemanticProbe {
  static var rowBodies: [String: Int] = [:]
  static var transitions: [String: Bool] = [:]
  static var pageReads = 0
  static var actionRequests = 0
  static weak var lastSource: SliceBox<DengRowDescriptor>?
}

#if os(macOS)
struct DengSheetFrame: NSViewRepresentable {
  final class Marker: NSView {
    var sheetID = ""
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
  }
  let id: String
  func makeNSView(context: Context) -> Marker { Marker() }
  func updateNSView(_ view: Marker, context: Context) { view.sheetID = id }
}

struct DengControlFrame: NSViewRepresentable {
  final class Marker: NSView {
    var controlID = ""
    var enabled = true
    var takesTap = true
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
  }
  let id: String
  let disabled: Bool
  let takesTap: Bool
  func makeNSView(context: Context) -> Marker { Marker() }
  func updateNSView(_ view: Marker, context: Context) {
    view.controlID = id
    view.enabled = !disabled && context.environment.isEnabled
    view.takesTap = takesTap
  }
}
#endif
#endif

enum DengUiText: Codable, Hashable, Sendable {
  case literal(String)
  case key(String, [String: String])
  case rich(spans: [DengUiTextSpan], lineLimit: Int?, selectable: Bool)

  var isBlank: Bool {
    switch self {
    case .literal(let value), .key(let value, _):
      return value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    case .rich(let spans, _, _):
      return spans.allSatisfy { $0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }
  }

  var richLineLimit: Int? {
    if case .rich(_, let lim, _) = self { return lim }
    return nil
  }

  var richSelectable: Bool {
    if case .rich(_, _, let sel) = self { return sel }
    return false
  }

  private enum CodingKeys: String, CodingKey {
    case kind, text, key, args, spans, selectable
    case lineLimit = "line_limit"
  }

  init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    let kind = try c.decode(String.self, forKey: .kind)
    switch kind {
    case "literal":
      self = .literal(try c.decode(String.self, forKey: .text))
    case "key":
      let key = try c.decode(String.self, forKey: .key)
      let args = try c.decodeIfPresent([String: String].self, forKey: .args) ?? [:]
      self = .key(key, args)
    case "rich":
      let spans = try c.decode([DengUiTextSpan].self, forKey: .spans)
      let lineLimit = try c.decodeIfPresent(Int.self, forKey: .lineLimit)
      let selectable = try c.decodeIfPresent(Bool.self, forKey: .selectable) ?? false
      self = .rich(spans: spans, lineLimit: lineLimit, selectable: selectable)
    default:
      throw DecodingError.dataCorruptedError(forKey: .kind, in: c, debugDescription: "Unknown UiText.kind \(kind)")
    }
  }

  func encode(to encoder: Encoder) throws {
    var c = encoder.container(keyedBy: CodingKeys.self)
    switch self {
    case .literal(let text):
      try c.encode("literal", forKey: .kind)
      try c.encode(text, forKey: .text)
    case .key(let key, let args):
      try c.encode("key", forKey: .kind)
      try c.encode(key, forKey: .key)
      try c.encode(args, forKey: .args)
    case .rich(let spans, let lineLimit, let selectable):
      try c.encode("rich", forKey: .kind)
      try c.encode(spans, forKey: .spans)
      if let lineLimit { try c.encode(lineLimit, forKey: .lineLimit) }
      if selectable { try c.encode(true, forKey: .selectable) }
    }
  }

  func resolve(_ resolver: (String, [String: String]) -> String) -> String {
    switch self {
    case .literal(let s): return s
    case .key(let k, let args): return resolver(k, args)
    case .rich(let spans, _, _): return spans.map(\.text).joined()
    }
  }

  func attributedString(palette: DengUiPalette?, resolveText: (String, [String: String]) -> String) -> AttributedString {
    switch self {
    case .literal(let s):
      return AttributedString(s)
    case .key(let k, let args):
      return AttributedString(resolveText(k, args))
    case .rich(let spans, _, _):
      var out = AttributedString()
      for sp in spans {
        var piece = AttributedString(sp.text)
        var traits: InlinePresentationIntent = []
        if sp.bold { traits.insert(.stronglyEmphasized) }
        if sp.italic { traits.insert(.emphasized) }
        if sp.code { traits.insert(.code) }
        if sp.strikethrough { traits.insert(.strikethrough) }
        if !traits.isEmpty { piece.inlinePresentationIntent = traits }
        if sp.underline { piece.underlineStyle = .single }
        if let tone = sp.tone { piece.foregroundColor = tone.color(in: palette) }
        if let rawLink = sp.link,
           (rawLink.hasPrefix("https://") || rawLink.hasPrefix("http://") || rawLink.hasPrefix("mailto:")),
           let url = URL(string: rawLink) {
          piece.link = url
        }
        out.append(piece)
      }
      return out
    }
  }
}

extension DengUiTone {
  func color(in palette: DengUiPalette?) -> Color {
    if let palette {
      switch self {
      case .default: return Color(rgb: palette.ink)
      case .secondary: return Color(rgb: palette.muted)
      case .accent, .positive: return Color(rgb: palette.accent)
      case .destructive, .warning: break
      }
    }
    switch self {
    case .default: return .primary
    case .secondary: return .secondary
    case .accent: return .accentColor
    case .destructive: return .red
    case .positive: return .green
    case .warning: return .orange
    }
  }
}

enum DengUiIcon: Codable, Equatable, Sendable {
  case sparkles
  case person
  case globe
  case buildings
  case chat
  case wrench
  case signOut
  case search
  case check
  case refresh
  case info
  case warning
  case shield
  case clock
  case home
  case bookmark
  case settings
  case heart
  case plus
  case trash
  case calendar
  case mail
  case svg(String)
  case asset(String)

  var rawValue: String { wireValue }

  var wireValue: String {
    switch self {
    case .sparkles: return "sparkles"
    case .person: return "person"
    case .globe: return "globe"
    case .buildings: return "buildings"
    case .chat: return "chat"
    case .wrench: return "wrench"
    case .signOut: return "sign_out"
    case .search: return "search"
    case .check: return "check"
    case .refresh: return "refresh"
    case .info: return "info"
    case .warning: return "warning"
    case .shield: return "shield"
    case .clock: return "clock"
    case .home: return "home"
    case .bookmark: return "bookmark"
    case .settings: return "settings"
    case .heart: return "heart"
    case .plus: return "plus"
    case .trash: return "trash"
    case .calendar: return "calendar"
    case .mail: return "mail"
    case .svg(let path): return "svg:" + path
    case .asset(let src): return "asset:" + src
    }
  }

  var sfSymbolName: String {
    switch self {
    case .sparkles: return "sparkles"
    case .person: return "person.crop.circle.fill"
    case .globe: return "globe.americas.fill"
    case .buildings: return "building.2.fill"
    case .chat: return "bubble.left.and.bubble.right.fill"
    case .wrench: return "wrench.and.screwdriver"
    case .signOut: return "rectangle.portrait.and.arrow.right"
    case .search: return "magnifyingglass"
    case .check: return "checkmark.circle.fill"
    case .refresh: return "arrow.triangle.2.circlepath"
    case .info: return "info.circle"
    case .warning: return "exclamationmark.triangle"
    case .shield: return "shield.fill"
    case .clock: return "clock"
    case .home: return "house"
    case .bookmark: return "bookmark"
    case .settings: return "gearshape"
    case .heart: return "heart"
    case .plus: return "plus"
    case .trash: return "trash"
    case .calendar: return "calendar"
    case .mail: return "envelope"
    case .svg, .asset: return ""
    }
  }

  static func isValidSvgPath(_ d: String) -> Bool {
    DengSemanticProtocol.isValidSvgPath(d)
  }

  static func isValidAssetPath(_ path: String) -> Bool {
    DengSemanticProtocol.isValidAssetPath(path)
  }

  init(from decoder: Decoder) throws {
    let container = try decoder.singleValueContainer()
    let raw = try container.decode(String.self)
    if raw.hasPrefix("svg:") {
      let path = String(raw.dropFirst(4))
      guard Self.isValidSvgPath(path) else {
        throw DecodingError.dataCorruptedError(in: container, debugDescription: "Invalid svg icon path")
      }
      self = .svg(path)
      return
    }
    if raw.hasPrefix("asset:") {
      let src = String(raw.dropFirst(6))
      guard Self.isValidAssetPath(src) else {
        throw DecodingError.dataCorruptedError(in: container, debugDescription: "Invalid asset icon path")
      }
      self = .asset(src)
      return
    }
    switch raw {
    case "sparkles": self = .sparkles
    case "person": self = .person
    case "globe": self = .globe
    case "buildings": self = .buildings
    case "chat": self = .chat
    case "wrench": self = .wrench
    case "sign_out": self = .signOut
    case "search": self = .search
    case "check": self = .check
    case "refresh": self = .refresh
    case "info": self = .info
    case "warning": self = .warning
    case "shield": self = .shield
    case "clock": self = .clock
    case "home": self = .home
    case "bookmark": self = .bookmark
    case "settings": self = .settings
    case "heart": self = .heart
    case "plus": self = .plus
    case "trash": self = .trash
    case "calendar": self = .calendar
    case "mail": self = .mail
    default:
      throw DecodingError.dataCorruptedError(in: container, debugDescription: "Unknown icon: \(raw)")
    }
  }

  func encode(to encoder: Encoder) throws {
    var container = encoder.singleValueContainer()
    try container.encode(wireValue)
  }
}

struct DengSvgPathShape: Shape {
  let pathData: String

  func path(in rect: CGRect) -> Path {
    let side = min(rect.width, rect.height)
    guard side > 0 else { return Path() }
    let scale = side / 24.0
    let ox = rect.minX + (rect.width - side) / 2.0
    let oy = rect.minY + (rect.height - side) / 2.0
    func pt(_ x: Double, _ y: Double) -> CGPoint {
      CGPoint(x: ox + x * scale, y: oy + y * scale)
    }

    var result = Path()
    let chars = Array(pathData.unicodeScalars)
    var index = 0
    var curX = 0.0, curY = 0.0
    var startX = 0.0, startY = 0.0
    var lastCtrlX = 0.0, lastCtrlY = 0.0
    var lastCmd: UnicodeScalar = " "

    func skipSeparators() {
      while index < chars.count {
        let v = chars[index].value
        if v == 0x20 || v == 0x2C || v == 0x09 || v == 0x0A || v == 0x0D {
          index += 1
        } else {
          break
        }
      }
    }

    func hasNumber() -> Bool {
      skipSeparators()
      guard index < chars.count else { return false }
      let v = chars[index].value
      return (v >= 0x30 && v <= 0x39) || v == 0x2D || v == 0x2B || v == 0x2E
    }

    func nextNumber() -> Double? {
      skipSeparators()
      guard index < chars.count else { return nil }
      let start = index
      if chars[index] == "-" || chars[index] == "+" { index += 1 }
      var seenDot = false
      var digits = false
      while index < chars.count {
        let v = chars[index].value
        if v >= 0x30 && v <= 0x39 {
          digits = true
          index += 1
        } else if v == 0x2E && !seenDot {
          seenDot = true
          index += 1
        } else {
          break
        }
      }
      guard digits else { index = start; return nil }
      return Double(String(String.UnicodeScalarView(chars[start..<index])))
    }

    while index < chars.count {
      skipSeparators()
      guard index < chars.count else { break }
      let sc = chars[index]
      let cmd: UnicodeScalar
      if (sc.value >= 0x41 && sc.value <= 0x5A) || (sc.value >= 0x61 && sc.value <= 0x7A) {
        cmd = sc
        index += 1
      } else {
        cmd = lastCmd == "M" ? "L" : (lastCmd == "m" ? "l" : lastCmd)
      }
      switch cmd {
      case "M", "m":
        guard let x = nextNumber(), let y = nextNumber() else { index = chars.count; break }
        curX = cmd == "m" ? curX + x : x
        curY = cmd == "m" ? curY + y : y
        startX = curX; startY = curY
        result.move(to: pt(curX, curY))
        lastCtrlX = curX; lastCtrlY = curY
        lastCmd = cmd
        while hasNumber() {
          guard let lx = nextNumber(), let ly = nextNumber() else { break }
          curX = cmd == "m" ? curX + lx : lx
          curY = cmd == "m" ? curY + ly : ly
          result.addLine(to: pt(curX, curY))
          lastCtrlX = curX; lastCtrlY = curY
          lastCmd = cmd == "m" ? "l" : "L"
        }
      case "L", "l":
        guard let x = nextNumber(), let y = nextNumber() else { index = chars.count; break }
        curX = cmd == "l" ? curX + x : x
        curY = cmd == "l" ? curY + y : y
        result.addLine(to: pt(curX, curY))
        lastCtrlX = curX; lastCtrlY = curY
        lastCmd = cmd
      case "H", "h":
        guard let x = nextNumber() else { index = chars.count; break }
        curX = cmd == "h" ? curX + x : x
        result.addLine(to: pt(curX, curY))
        lastCtrlX = curX; lastCtrlY = curY
        lastCmd = cmd
      case "V", "v":
        guard let y = nextNumber() else { index = chars.count; break }
        curY = cmd == "v" ? curY + y : y
        result.addLine(to: pt(curX, curY))
        lastCtrlX = curX; lastCtrlY = curY
        lastCmd = cmd
      case "C", "c":
        guard let x1 = nextNumber(), let y1 = nextNumber(),
              let x2 = nextNumber(), let y2 = nextNumber(),
              let x = nextNumber(), let y = nextNumber() else { index = chars.count; break }
        let rel = cmd == "c"
        let cx1 = rel ? curX + x1 : x1, cy1 = rel ? curY + y1 : y1
        let cx2 = rel ? curX + x2 : x2, cy2 = rel ? curY + y2 : y2
        curX = rel ? curX + x : x
        curY = rel ? curY + y : y
        result.addCurve(to: pt(curX, curY), control1: pt(cx1, cy1), control2: pt(cx2, cy2))
        lastCtrlX = cx2; lastCtrlY = cy2
        lastCmd = cmd
      case "S", "s":
        guard let x2 = nextNumber(), let y2 = nextNumber(),
              let x = nextNumber(), let y = nextNumber() else { index = chars.count; break }
        let rel = cmd == "s"
        let cx1 = (lastCmd == "C" || lastCmd == "c" || lastCmd == "S" || lastCmd == "s") ? 2 * curX - lastCtrlX : curX
        let cy1 = (lastCmd == "C" || lastCmd == "c" || lastCmd == "S" || lastCmd == "s") ? 2 * curY - lastCtrlY : curY
        let cx2 = rel ? curX + x2 : x2, cy2 = rel ? curY + y2 : y2
        curX = rel ? curX + x : x
        curY = rel ? curY + y : y
        result.addCurve(to: pt(curX, curY), control1: pt(cx1, cy1), control2: pt(cx2, cy2))
        lastCtrlX = cx2; lastCtrlY = cy2
        lastCmd = cmd
      case "Q", "q":
        guard let qx = nextNumber(), let qy = nextNumber(),
              let x = nextNumber(), let y = nextNumber() else { index = chars.count; break }
        let rel = cmd == "q"
        let cqx = rel ? curX + qx : qx, cqy = rel ? curY + qy : qy
        curX = rel ? curX + x : x
        curY = rel ? curY + y : y
        result.addQuadCurve(to: pt(curX, curY), control: pt(cqx, cqy))
        lastCtrlX = cqx; lastCtrlY = cqy
        lastCmd = cmd
      case "T", "t":
        guard let x = nextNumber(), let y = nextNumber() else { index = chars.count; break }
        let rel = cmd == "t"
        let cqx = (lastCmd == "Q" || lastCmd == "q" || lastCmd == "T" || lastCmd == "t") ? 2 * curX - lastCtrlX : curX
        let cqy = (lastCmd == "Q" || lastCmd == "q" || lastCmd == "T" || lastCmd == "t") ? 2 * curY - lastCtrlY : curY
        curX = rel ? curX + x : x
        curY = rel ? curY + y : y
        result.addQuadCurve(to: pt(curX, curY), control: pt(cqx, cqy))
        lastCtrlX = cqx; lastCtrlY = cqy
        lastCmd = cmd
      case "A", "a":
        guard nextNumber() != nil, nextNumber() != nil, nextNumber() != nil,
              nextNumber() != nil, nextNumber() != nil,
              let x = nextNumber(), let y = nextNumber() else { index = chars.count; break }
        curX = cmd == "a" ? curX + x : x
        curY = cmd == "a" ? curY + y : y
        result.addLine(to: pt(curX, curY))
        lastCtrlX = curX; lastCtrlY = curY
        lastCmd = cmd
      case "Z", "z":
        result.closeSubpath()
        curX = startX; curY = startY
        lastCtrlX = curX; lastCtrlY = curY
        lastCmd = cmd
      default:
        index += 1
      }
    }
    return result
  }
}

struct DengIconView: View {
  let icon: DengUiIcon
  var size: CGFloat = 18

  var body: some View {
    switch icon {
    case .svg(let d):
      DengSvgPathShape(pathData: d)
        .stroke(style: StrokeStyle(lineWidth: max(1.5, size * 0.08), lineCap: .round, lineJoin: .round))
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    case .asset(let src):
      Image(src)
        .resizable()
        .scaledToFit()
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    default:
      Image(systemName: icon.sfSymbolName)
    }
  }
}

enum DengUiAccessory: Codable, Equatable, Sendable {
  case empty
  case chevron
  case checkmark
  case badge(DengUiText)

  private enum CodingKeys: String, CodingKey {
    case kind, text
  }

  init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    let kind = try c.decode(String.self, forKey: .kind)
    switch kind {
    case "none": self = .empty
    case "chevron": self = .chevron
    case "checkmark": self = .checkmark
    case "badge": self = .badge(try c.decode(DengUiText.self, forKey: .text))
    default:
      throw DecodingError.dataCorruptedError(forKey: .kind, in: c, debugDescription: "Unknown UiAccessory.kind \(kind)")
    }
  }

  func encode(to encoder: Encoder) throws {
    var c = encoder.container(keyedBy: CodingKeys.self)
    switch self {
    case .empty: try c.encode("none", forKey: .kind)
    case .chevron: try c.encode("chevron", forKey: .kind)
    case .checkmark: try c.encode("checkmark", forKey: .kind)
    case .badge(let t):
      try c.encode("badge", forKey: .kind)
      try c.encode(t, forKey: .text)
    }
  }
}

// DengUiConfirm is generated in DengSemanticProtocol.generated.swift.

struct DengUiAction: Codable, Equatable, Sendable {
  let eventJson: JSONValue?
  let openSheet: String?
  let dismissSheet: Bool
  let confirm: DengUiConfirm?

  private enum CodingKeys: String, CodingKey {
    case confirm
    case eventJson = "event_json"
    case openSheet = "open_sheet"
    case dismissSheet = "dismiss_sheet"
  }

  func encodedEventString() -> String? {
    guard let ev = eventJson, ev != .null else { return nil }
    guard let data = try? JSONEncoder().encode(ev) else { return nil }
    return String(data: data, encoding: .utf8)
  }
}

struct DengButtonLook: Codable, Equatable, Sendable {
  let preset: String?
  let material: String?
  let radius: Int?
  let min_height: Int?

  enum Surface { case glassProminent, glass, filled, outlined, plain }

  func surface(role: DengUiButtonRole, supportsGlass: Bool, reduceTransparency: Bool) -> Surface {
    let filled = preset == "filled" || ((preset == nil || preset == "automatic") && role == .primary)
    if material == "glass" && supportsGlass && !reduceTransparency {
      return filled ? .glassProminent : .glass
    }
    if filled { return .filled }
    if preset == "outlined" || ((preset == nil || preset == "automatic") && role == .secondary) {
      return .outlined
    }
    return .plain
  }
}

struct DengUiButton: Codable, Equatable, Sendable {
  let id: String
  let label: DengUiText
  let icon: DengUiIcon?
  let role: DengUiButtonRole
  let disabled: Bool
  let action: DengUiAction
  var appearance: [String: DengButtonLook]? = nil
  var content: DengNode? = nil

  var checkedContent: DengNode? {
    content.flatMap { $0.validPassive ? $0 : nil }
  }

  var look: DengButtonLook? {
    #if os(macOS)
    return appearance?["macos"] ?? appearance?["base"]
    #else
    return appearance?["ios"] ?? appearance?["base"]
    #endif
  }
}

struct DengUiTableRow: Codable, Equatable, Sendable, Identifiable {
  let id: String
  let cells: [DengUiText]
  var action: DengUiAction? = nil
  var cellContents: [Int: DengNode]? = nil

  private enum CodingKeys: String, CodingKey {
    case id, cells, action
    case cellContents = "cell_contents"
  }

  init(id: String, cells: [DengUiText], action: DengUiAction? = nil, cellContents: [Int: DengNode]? = nil) {
    self.id = id
    self.cells = cells
    self.action = action
    self.cellContents = cellContents
  }

  init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    id = try c.decode(String.self, forKey: .id)
    cells = try c.decode([DengUiText].self, forKey: .cells)
    action = try c.decodeIfPresent(DengUiAction.self, forKey: .action)
    if let raw = try c.decodeIfPresent([String: DengNode].self, forKey: .cellContents) {
      var out: [Int: DengNode] = [:]
      for (k, v) in raw {
        if let idx = Int(k), idx >= 0, v.validInteractiveSlot {
          out[idx] = v
        }
      }
      cellContents = out.isEmpty ? nil : out
    } else {
      cellContents = nil
    }
  }

  func encode(to encoder: Encoder) throws {
    var c = encoder.container(keyedBy: CodingKeys.self)
    try c.encode(id, forKey: .id)
    try c.encode(cells, forKey: .cells)
    try c.encodeIfPresent(action, forKey: .action)
    if let cellContents, !cellContents.isEmpty {
      var raw: [String: DengNode] = [:]
      for (k, v) in cellContents {
        raw[String(k)] = v
      }
      try c.encode(raw, forKey: .cellContents)
    }
  }
}

// DengUiBanner, DengUiTableColumn, DengUiTableSort, DengUiChoice,
// DengUiRefresh, DengUiToast, DengUiSearch, and DengUiFocus are generated in
// DengSemanticProtocol.generated.swift. Keep only Swift host convenience extensions here.
extension DengUiTableColumn {
  var resolvedAlign: DengUiColumnAlign { align ?? .start }
  var isSortable: Bool { sortable ?? false }
}

extension DengUiSearch {
  func edit(_ next: String) -> DengUiAction? {
    guard !disabled, !next.contains("\n"), !next.contains("\r") else { return nil }
    return DengUiAction(
      eventJson: .object([
        "$dengui_input": .object(["id": .string(id), "kind": .string("text"), "value": .string(next)])
      ]),
      openSheet: nil,
      dismissSheet: false,
      confirm: nil
    )
  }
}

struct DengUiShortcut: Codable, Equatable, Sendable, Identifiable {
  let id: String
  let key: String
  let modifiers: [DengUiKeyModifier]
  let label: DengUiText?
  let action: DengUiAction
  let allowInInput: Bool

  private enum CodingKeys: String, CodingKey {
    case id, key, modifiers, label, action
    case allowInInput = "allow_in_input"
  }

  init(
    id: String,
    key: String,
    modifiers: [DengUiKeyModifier] = [.primary],
    label: DengUiText? = nil,
    action: DengUiAction,
    allowInInput: Bool = false
  ) {
    self.id = id
    self.key = key
    self.modifiers = modifiers
    self.label = label
    self.action = action
    self.allowInInput = allowInInput
  }

  static func validKey(_ k: String) -> Bool {
    if k.count == 1, let ch = k.unicodeScalars.first, k.unicodeScalars.count == 1 {
      return (ch >= "a" && ch <= "z") || (ch >= "0" && ch <= "9")
    }
    return k == "enter" || k == "escape" || k == "slash" || k == "backspace" || k == "tab"
  }

  init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    let id = try c.decode(String.self, forKey: .id)
    let key = try c.decode(String.self, forKey: .key)
    let modifiers = try c.decodeIfPresent([DengUiKeyModifier].self, forKey: .modifiers) ?? []
    guard !id.isEmpty, !id.hasPrefix("$"), !id.contains(".$"),
          Self.validKey(key), Set(modifiers).count == modifiers.count else {
      throw DecodingError.dataCorruptedError(forKey: .id, in: c, debugDescription: "Invalid UiShortcut")
    }
    self.id = id
    self.key = key
    self.modifiers = modifiers
    self.label = try c.decodeIfPresent(DengUiText.self, forKey: .label)
    self.action = try c.decode(DengUiAction.self, forKey: .action)
    self.allowInInput = try c.decodeIfPresent(Bool.self, forKey: .allowInInput) ?? false
  }
}

public struct DengCustomSlot: Equatable, Sendable {
  public let id: String
  public let slice: String
  public let ratio: CGFloat
  public let fallback: String
}

@MainActor
final class DengCustomSlotBox {
  let render: @MainActor (DengCustomSlot) -> AnyView?
  init(_ render: @escaping @MainActor (DengCustomSlot) -> AnyView?) {
    self.render = render
  }
}

private struct DengCustomSlotKey: EnvironmentKey {
  static let defaultValue: DengCustomSlotBox? = nil
}

public struct DengHostVarSource: Codable, Equatable, Sendable {
  public let kind: String
  public let id: String
  public let channel: String

  public var key: String { "\(kind):\(id):\(channel)" }

  var valid: Bool {
    guard DengGestureSpec.validID(id) else { return false }
    switch kind {
    case "gesture":
      return ["dx", "dy", "scale", "rotation", "velocity_x", "velocity_y"].contains(channel)
    case "scroll":
      return ["offset_x", "offset_y", "progress"].contains(channel)
    case "geometry":
      return ["width", "height", "min_x", "min_y"].contains(channel)
    case "interaction":
      return ["hovered", "pressed", "focused"].contains(channel)
    case "clock":
      return channel == "elapsed_sec"
    default:
      return false
    }
  }
}

public struct DengHostExpr: Codable, Equatable, Sendable {
  public let kind: String
  public let scale: Double?
  public let offset: Double?
  public let min: Double?
  public let max: Double?
  public let stops: [[Double]]?
  public let stiffness: Double?
  public let damping: Double?

  var valid: Bool {
    switch kind {
    case "clamp":
      guard let s = scale, let o = offset, let lo = min, let hi = max,
            s.isFinite, o.isFinite, lo.isFinite, hi.isFinite, lo <= hi else { return false }
      return true
    case "interpolate":
      guard let pts = stops, pts.count >= 2, pts.count <= 16 else { return false }
      var prevX: Double? = nil
      for p in pts {
        guard p.count == 2, p[0].isFinite, p[1].isFinite else { return false }
        if let px = prevX, p[0] <= px { return false }
        prevX = p[0]
      }
      return true
    case "spring":
      guard let s = scale, let o = offset, let k = stiffness, let c = damping,
            s.isFinite, o.isFinite, k.isFinite, c.isFinite,
            (10.0...2000.0).contains(k), (1.0...100.0).contains(c) else { return false }
      return true
    default:
      return false
    }
  }

  public func evaluate(_ input: Double) -> Double {
    switch kind {
    case "clamp":
      let raw = input * (scale ?? 1) + (offset ?? 0)
      return Swift.min(max ?? raw, Swift.max(min ?? raw, raw))
    case "interpolate":
      guard let pts = stops, !pts.isEmpty else { return input }
      if input <= pts[0][0] { return pts[0][1] }
      for i in 0..<(pts.count - 1) {
        let x0 = pts[i][0], y0 = pts[i][1]
        let x1 = pts[i + 1][0], y1 = pts[i + 1][1]
        if input <= x1 {
          let span = x1 - x0
          let t = span == 0 ? 0 : (input - x0) / span
          return y0 + (y1 - y0) * t
        }
      }
      return pts[pts.count - 1][1]
    case "spring":
      return input * (scale ?? 1) + (offset ?? 0)
    default:
      return input
    }
  }
}

public struct DengHostBinding: Codable, Equatable, Sendable {
  public let source: DengHostVarSource
  public let expr: DengHostExpr
  public let target: String

  var valid: Bool {
    guard source.valid, expr.valid else { return false }
    if ["offset_x", "offset_y", "scale", "rotation", "opacity", "corner_radius", "blur_radius"].contains(target) {
      return true
    }
    if target.hasPrefix("uniform:") {
      return DengGestureSpec.validID(String(target.dropFirst(8)))
    }
    return false
  }
}

public struct DengShaderUniform: Codable, Equatable, Sendable {
  public let name: String
  public let kind: String
  public let value: Double?
  public let x: Double?
  public let y: Double?
  let paint: DengNode.Paint?

  var valid: Bool {
    guard DengGestureSpec.validID(name) else { return false }
    switch kind {
    case "float":
      return value.map { $0.isFinite } ?? false
    case "vec2":
      return (x.map { $0.isFinite } ?? false) && (y.map { $0.isFinite } ?? false)
    case "color":
      return paint?.valid == true
    default:
      return false
    }
  }
}

public struct DengShaderEffect: Equatable, Sendable {
  public let id: String
  public let uniforms: [DengShaderUniform]
  public let bindings: [DengHostBinding]
}

@MainActor
final class DengShaderEffectBox {
  let render: @MainActor (DengShaderEffect, AnyView) -> AnyView?
  init(_ render: @escaping @MainActor (DengShaderEffect, AnyView) -> AnyView?) {
    self.render = render
  }
}

private struct DengShaderEffectKey: EnvironmentKey {
  static let defaultValue: DengShaderEffectBox? = nil
}

private struct DengMatchedNamespaceKey: EnvironmentKey {
  static let defaultValue: Namespace.ID? = nil
}

@MainActor
@Observable
final class DengHostVarStore {
  private(set) var values: [String: Double] = [:]

  func set(_ key: String, _ value: Double) {
    guard value.isFinite else { return }
    if let existing = values[key], abs(existing - value) < 0.0005 { return }
    values[key] = value
  }

  func value(for source: DengHostVarSource) -> Double {
    if let exact = values[source.key] { return exact }
    if source.kind == "scroll", let main = values["scroll:main:\(source.channel)"] {
      return main
    }
    return 0.0
  }
}

private struct DengHostVarsKey: EnvironmentKey {
  static let defaultValue: DengHostVarStore? = nil
}

extension EnvironmentValues {
  var dengMatchedNamespace: Namespace.ID? {
    get { self[DengMatchedNamespaceKey.self] }
    set { self[DengMatchedNamespaceKey.self] = newValue }
  }

  var dengHostVars: DengHostVarStore? {
    get { self[DengHostVarsKey.self] }
    set { self[DengHostVarsKey.self] = newValue }
  }
}

@MainActor
func resolveDengHostVar(
  _ source: DengHostVarSource,
  hovered: Bool,
  pressed: Bool,
  focused: Bool,
  frame: CGRect,
  elapsedSec: Double,
  store: DengHostVarStore?
) -> Double {
  switch source.kind {
  case "interaction":
    switch source.channel {
    case "hovered": return hovered ? 1.0 : 0.0
    case "pressed": return pressed ? 1.0 : 0.0
    case "focused": return focused ? 1.0 : 0.0
    default: return 0.0
    }
  case "geometry":
    switch source.channel {
    case "width": return Double(frame.width)
    case "height": return Double(frame.height)
    case "min_x": return Double(frame.minX)
    case "min_y": return Double(frame.minY)
    default: return 0.0
    }
  case "clock":
    return source.channel == "elapsed_sec" ? elapsedSec : 0.0
  default:
    return store?.value(for: source) ?? 0.0
  }
}

private struct DengHostBindModifier: ViewModifier {
  let bindings: [DengHostBinding]
  @Environment(\.dengHostVars) private var hostVars
  @State private var isHovered = false
  @State private var isPressed = false
  @FocusState private var isFocused: Bool
  @State private var frame: CGRect = .zero
  @State private var startDate = Date()

  private var needsClock: Bool {
    bindings.contains { $0.source.kind == "clock" }
  }
  private var needsGeometry: Bool {
    bindings.contains { $0.source.kind == "geometry" }
  }
  private var needsPressed: Bool {
    bindings.contains { $0.source.kind == "interaction" && $0.source.channel == "pressed" }
  }
  private var needsFocused: Bool {
    bindings.contains { $0.source.kind == "interaction" && $0.source.channel == "focused" }
  }

  private func applyBindings(to content: Content, elapsedSec: Double) -> AnyView {
    var ox: CGFloat = 0
    var oy: CGFloat = 0
    var sc: CGFloat = 1
    var rot: Double = 0
    var op: Double = 1
    var cr: CGFloat = 0
    var br: CGFloat = 0
    for b in bindings {
      let input = resolveDengHostVar(
        b.source,
        hovered: isHovered,
        pressed: isPressed,
        focused: isFocused,
        frame: frame,
        elapsedSec: elapsedSec,
        store: hostVars
      )
      let v = b.expr.evaluate(input)
      switch b.target {
      case "offset_x": ox = CGFloat(v)
      case "offset_y": oy = CGFloat(v)
      case "scale": sc = CGFloat(Swift.max(0.01, v))
      case "rotation": rot = v
      case "opacity": op = Swift.min(1.0, Swift.max(0.0, v))
      case "corner_radius": cr = CGFloat(Swift.max(0.0, v))
      case "blur_radius": br = CGFloat(Swift.max(0.0, v))
      default: break
      }
    }
    var out = AnyView(content)
    if ox != 0 || oy != 0 { out = AnyView(out.offset(x: ox, y: oy)) }
    if sc != 1 { out = AnyView(out.scaleEffect(sc)) }
    if rot != 0 { out = AnyView(out.rotationEffect(.degrees(rot))) }
    if op != 1 { out = AnyView(out.opacity(op)) }
    if cr > 0 { out = AnyView(out.clipShape(RoundedRectangle(cornerRadius: cr))) }
    if br > 0 { out = AnyView(out.blur(radius: br)) }
    out = AnyView(out.onHover { isHovered = $0 })
    if needsPressed {
      out = AnyView(out.simultaneousGesture(
        DragGesture(minimumDistance: 0)
          .onChanged { _ in if !isPressed { isPressed = true } }
          .onEnded { _ in isPressed = false }
      ))
    }
    if needsFocused {
      out = AnyView(out.focused($isFocused))
    }
    if needsGeometry {
      out = AnyView(out.background(
        GeometryReader { proxy in
          Color.clear
            .onAppear { frame = proxy.frame(in: .global) }
            .onChange(of: proxy.frame(in: .global)) { _, next in frame = next }
        }
      ))
    }
    return out
  }

  func body(content: Content) -> some View {
    if needsClock {
      TimelineView(.animation) { context in
        applyBindings(to: content, elapsedSec: max(0, context.date.timeIntervalSince(startDate)))
      }
    } else {
      applyBindings(to: content, elapsedSec: 0)
    }
  }
}

struct DengBuiltInShaderModifier: ViewModifier {
  let effect: DengShaderEffect
  @Environment(\.dengHostVars) private var hostVars
  @Environment(\.dengReduceMotion) private var reduceMotion
  @State private var isHovered = false
  @State private var isPressed = false
  @State private var frame: CGRect = .zero
  @State private var startDate = Date()

  static func supports(_ id: String) -> Bool {
    id == "liquid_aurora" || id == "prism_grid"
  }

  private func resolvedFloat(_ name: String, default fallback: Double, elapsedSec: Double) -> Double {
    var value = effect.uniforms.first(where: { $0.name == name && $0.kind == "float" })?.value ?? fallback
    let target = "uniform:\(name)"
    for b in effect.bindings where b.target == target {
      let input = resolveDengHostVar(
        b.source,
        hovered: isHovered,
        pressed: isPressed,
        focused: false,
        frame: frame,
        elapsedSec: elapsedSec,
        store: hostVars
      )
      value = b.expr.evaluate(input)
    }
    return value
  }

  @ViewBuilder
  private func applyShader(to content: Content, elapsedSec: Double) -> some View {
    let time = reduceMotion ? 0.0 : resolvedFloat("u_time", default: elapsedSec, elapsedSec: elapsedSec)
    let intensity = resolvedFloat("u_intensity", default: 0.65, elapsedSec: elapsedSec)
    let blur = resolvedFloat("u_blur", default: 0.0, elapsedSec: elapsedSec)
    let w = Float(max(1, frame.width))
    let h = Float(max(1, frame.height))
    #if SWIFT_PACKAGE
      let lib = ShaderLibrary.bundle(.module)
      Group {
        if effect.id == "prism_grid" {
          content.colorEffect(lib.prismGrid(.float2(w, h), .float(Float(time)), .float(Float(intensity))))
        } else {
          content.colorEffect(lib.liquidAurora(.float2(w, h), .float(Float(time)), .float(Float(intensity))))
        }
      }
      .blur(radius: blur > 0 ? CGFloat(blur) : 0)
      .onHover { isHovered = $0 }
      .background(
        GeometryReader { proxy in
          Color.clear
            .onAppear { frame = proxy.frame(in: .global) }
            .onChange(of: proxy.frame(in: .global)) { _, next in frame = next }
        }
      )
    #else
      content
        .blur(radius: blur > 0 ? CGFloat(blur) : 0)
        .onHover { isHovered = $0 }
        .background(
          GeometryReader { proxy in
            Color.clear
              .onAppear { frame = proxy.frame(in: .global) }
              .onChange(of: proxy.frame(in: .global)) { _, next in frame = next }
          }
        )
    #endif
  }

  func body(content: Content) -> some View {
    if reduceMotion {
      applyShader(to: content, elapsedSec: 0)
    } else {
      TimelineView(.animation) { context in
        applyShader(to: content, elapsedSec: max(0, context.date.timeIntervalSince(startDate)))
      }
    }
  }
}

// DengUiOption is generated in DengSemanticProtocol.generated.swift.
extension DengUiOption: Hashable {
  func hash(into hasher: inout Hasher) {
    hasher.combine(value)
  }
}

enum DengUiItem: Codable, Equatable, Sendable {
  case row(
    id: String,
    title: DengUiText,
    subtitle: DengUiText?,
    value: DengUiText?,
    icon: DengUiIcon?,
    tone: DengUiTone,
    accessory: DengUiAccessory = .empty,
    disabled: Bool = false,
    action: DengUiAction? = nil,
    actions: [DengUiButton] = [],
    content: DengNode? = nil
  )
  case textField(id: String, title: DengUiText, value: String, placeholder: DengUiText?, disabled: Bool,
                 minLines: Int = 1, maxLines: Int = 1,
                 secure: Bool = false, keyboard: DengUiKeyboard = .default,
                 submitLabel: DengUiSubmitLabel = .default, onSubmit: DengUiAction? = nil,
                 error: DengUiText? = nil)
  case toggle(id: String, title: DengUiText, subtitle: DengUiText?, checked: Bool, action: DengUiAction)
  case picker(id: String, title: DengUiText, style: DengUiPickerStyle, selected: String, options: [DengUiOption])
  case slider(id: String, title: DengUiText, value: Double, min: Double, max: Double, step: Double,
              label: DengUiText?, disabled: Bool)
  case datePicker(id: String, title: DengUiText, value: String, mode: DengUiDateMode,
                  min: String?, max: String?, disabled: Bool)
  case menu(id: String, title: DengUiText, icon: DengUiIcon?, disabled: Bool, actions: [DengUiButton], content: DengNode? = nil)
  case searchPicker(id: String, title: DengUiText, selected: String?, options: [DengUiChoice],
                    placeholder: DengUiText?, clearable: Bool, disabled: Bool)
  case table(id: String, title: DengUiText, columns: [DengUiTableColumn], rows: [DengUiTableRow],
             sort: DengUiTableSort?, striped: Bool)
  case banner(DengUiBanner)
  case graphic(DengUiGraphic)
  case progress(id: String, title: DengUiText, label: DengUiText, completed: Int32?, total: Int32)
  case button(DengUiButton)
  case divider

  var itemKey: String? {
    switch self {
    case .row(let id, _, _, _, _, _, _, _, _, _, _),
         .textField(let id, _, _, _, _, _, _, _, _, _, _, _),
         .toggle(let id, _, _, _, _),
         .picker(let id, _, _, _, _),
         .slider(let id, _, _, _, _, _, _, _),
         .datePicker(let id, _, _, _, _, _, _),
         .menu(let id, _, _, _, _, _),
         .searchPicker(let id, _, _, _, _, _, _),
         .table(let id, _, _, _, _, _),
         .progress(let id, _, _, _, _):
      return id
    case .banner(let b): return b.id
    case .graphic(let g): return g.id
    case .button(let b): return b.id
    case .divider: return nil
    }
  }

  private static func inputAction(id: String, kind: String, value: JSONValue) -> DengUiAction {
    DengUiAction(
      eventJson: .object([
        "$dengui_input": .object(["id": .string(id), "kind": .string(kind), "value": value])
      ]),
      openSheet: nil,
      dismissSheet: false,
      confirm: nil
    )
  }

  func edit(_ text: String) -> DengUiAction? {
    guard case .textField(let id, _, _, _, false, _, let maxLines, _, _, _, _, _) = self else { return nil }
    let multiline = maxLines > 1
    let value = multiline
      ? text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
      : text.replacingOccurrences(of: "\r", with: "").replacingOccurrences(of: "\n", with: "")
    return Self.inputAction(id: id, kind: multiline ? "text_area" : "text", value: .string(value))
  }

  func choiceEdit(_ value: String) -> DengUiAction? {
    guard case .searchPicker(let id, _, _, let options, _, let clearable, false) = self else { return nil }
    if value.isEmpty {
      guard clearable else { return nil }
      return Self.inputAction(id: id, kind: "choice", value: .string(""))
    }
    guard options.contains(where: { $0.value == value }) else { return nil }
    return Self.inputAction(id: id, kind: "choice", value: .string(value))
  }

  func sortEdit(column: String, direction: DengUiSortDirection) -> DengUiAction? {
    guard case .table(let id, _, let columns, _, _, _) = self,
          columns.contains(where: { $0.id == column && $0.isSortable }) else { return nil }
    return Self.inputAction(
      id: id,
      kind: "sort",
      value: .object(["column": .string(column), "direction": .string(direction.rawValue)])
    )
  }

  var itemID: String? {
    switch self {
    case .row(let id, _, _, _, _, _, _, _, _, _, _),
         .textField(let id, _, _, _, _, _, _, _, _, _, _, _),
         .toggle(let id, _, _, _, _),
         .picker(let id, _, _, _, _),
         .slider(let id, _, _, _, _, _, _, _),
         .datePicker(let id, _, _, _, _, _, _),
         .menu(let id, _, _, _, _, _),
         .searchPicker(let id, _, _, _, _, _, _),
         .table(let id, _, _, _, _, _),
         .progress(let id, _, _, _, _):
      return id
    case .banner(let b): return b.id
    case .graphic(let g): return g.id
    case .button(let b): return b.id
    case .divider: return nil
    }
  }

  func sliderEdit(_ value: Double) -> DengUiAction? {
    guard case .slider(let id, _, _, let minVal, let maxVal, _, _, false) = self,
          value.isFinite else { return nil }
    let clamped = Swift.min(maxVal, Swift.max(minVal, value))
    return Self.inputAction(id: id, kind: "slider", value: .number(clamped))
  }

  func dateEdit(_ value: String) -> DengUiAction? {
    guard case .datePicker(let id, _, _, let mode, _, _, false) = self,
          Self.validDateValue(value, mode: mode) else { return nil }
    return Self.inputAction(id: id, kind: "date", value: .string(value))
  }

  static func validDateValue(_ raw: String, mode: DengUiDateMode) -> Bool {
    DengSemanticProtocol.isValidDateValue(raw, mode: mode)
  }

  private enum CodingKeys: String, CodingKey {
    case placeholder
    case minLines = "min_lines", maxLines = "max_lines"
    case completed, total, label, graphic
    case kind, id, title, subtitle, value, icon, tone, accessory, disabled, action, actions, content
    case checked, style, selected, options, banner, button
    case min, max, step, mode
    case secure, keyboard, submitLabel = "submit_label", onSubmit = "on_submit", error, clearable
    case columns, rows, sort, striped
  }

  var listIdentity: String {
    switch self {
    case .row(let id, _, _, _, _, _, _, _, _, _, _): return "row_\(id)"
    case .textField(let id, _, _, _, _, _, let maxLines, _, _, _, _, _):
      return maxLines > 1 ? "text_area_\(id)" : "text_field_\(id)"
    case .toggle(let id, _, _, _, _): return "toggle_\(id)"
    case .picker(let id, _, _, _, _): return "picker_\(id)"
    case .slider(let id, _, _, _, _, _, _, _): return "slider_\(id)"
    case .datePicker(let id, _, _, _, _, _, _): return "date_picker_\(id)"
    case .menu(let id, _, _, _, _, _): return "menu_\(id)"
    case .searchPicker(let id, _, _, _, _, _, _): return "search_picker_\(id)"
    case .table(let id, _, _, _, _, _): return "table_\(id)"
    case .banner(let b): return "banner_\(b.id)"
    case .graphic(let g): return "graphic_\(g.id)"
    case .progress(let id, _, _, _, _): return "progress_\(id)"
    case .button(let b): return "btn_\(b.id)"
    case .divider: return "divider"
    }
  }

  init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    let kind = try c.decode(String.self, forKey: .kind)
    switch kind {
    case "row":
      let id = try c.decode(String.self, forKey: .id)
      let title = try c.decode(DengUiText.self, forKey: .title)
      let subtitle = try c.decodeIfPresent(DengUiText.self, forKey: .subtitle)
      let value = try c.decodeIfPresent(DengUiText.self, forKey: .value)
      let icon = try c.decodeIfPresent(DengUiIcon.self, forKey: .icon)
      let tone = try c.decodeIfPresent(DengUiTone.self, forKey: .tone) ?? .default
      let accessory = try c.decodeIfPresent(DengUiAccessory.self, forKey: .accessory) ?? .empty
      let disabled = try c.decodeIfPresent(Bool.self, forKey: .disabled) ?? false
      let action = try c.decodeIfPresent(DengUiAction.self, forKey: .action)
      let actions = try c.decodeIfPresent([DengUiButton].self, forKey: .actions) ?? []
      let rawContent = try c.decodeIfPresent(DengNode.self, forKey: .content)
      let content: DengNode? = rawContent.flatMap { $0.validPassive ? $0 : nil }
      self = .row(
        id: id,
        title: title,
        subtitle: subtitle,
        value: value,
        icon: icon,
        tone: tone,
        accessory: accessory,
        disabled: disabled,
        action: action,
        actions: actions,
        content: content
      )
    case "text_field", "text_area":
      let multiline = kind == "text_area"
      let id = try c.decode(String.self, forKey: .id)
      let title = try c.decode(DengUiText.self, forKey: .title)
      let minLines = multiline ? try c.decode(Int.self, forKey: .minLines) : 1
      let maxLines = multiline ? try c.decode(Int.self, forKey: .maxLines) : 1
      let value = try c.decode(String.self, forKey: .value)
      guard !multiline || (minLines >= 1 && maxLines >= minLines && (2...64).contains(maxLines)
          && !value.utf8.contains(13)) else {
        throw DecodingError.dataCorruptedError(forKey: .kind, in: c, debugDescription: "Invalid text area")
      }
      let placeholder = try c.decodeIfPresent(DengUiText.self, forKey: .placeholder)
      let disabled = try c.decode(Bool.self, forKey: .disabled)
      let secure = multiline ? false : (try c.decodeIfPresent(Bool.self, forKey: .secure) ?? false)
      let keyboard: DengUiKeyboard = multiline ? .default : (try c.decodeIfPresent(DengUiKeyboard.self, forKey: .keyboard) ?? .default)
      let submitLabel: DengUiSubmitLabel = multiline ? .default : (try c.decodeIfPresent(DengUiSubmitLabel.self, forKey: .submitLabel) ?? .default)
      let onSubmit: DengUiAction? = multiline ? nil : try c.decodeIfPresent(DengUiAction.self, forKey: .onSubmit)
      let error = try c.decodeIfPresent(DengUiText.self, forKey: .error)
      self = .textField(
        id: id,
        title: title,
        value: value,
        placeholder: placeholder,
        disabled: disabled,
        minLines: minLines,
        maxLines: maxLines,
        secure: secure,
        keyboard: keyboard,
        submitLabel: submitLabel,
        onSubmit: onSubmit,
        error: error
      )
    case "toggle":
      self = .toggle(
        id: try c.decode(String.self, forKey: .id),
        title: try c.decode(DengUiText.self, forKey: .title),
        subtitle: try c.decodeIfPresent(DengUiText.self, forKey: .subtitle),
        checked: try c.decode(Bool.self, forKey: .checked),
        action: try c.decode(DengUiAction.self, forKey: .action)
      )
    case "picker":
      self = .picker(
        id: try c.decode(String.self, forKey: .id),
        title: try c.decode(DengUiText.self, forKey: .title),
        style: try c.decode(DengUiPickerStyle.self, forKey: .style),
        selected: try c.decode(String.self, forKey: .selected),
        options: try c.decode([DengUiOption].self, forKey: .options)
      )
    case "slider":
      let id = try c.decode(String.self, forKey: .id)
      let value = try c.decode(Double.self, forKey: .value)
      let minVal = try c.decode(Double.self, forKey: .min)
      let maxVal = try c.decode(Double.self, forKey: .max)
      let step = try c.decode(Double.self, forKey: .step)
      guard !id.isEmpty, value.isFinite, minVal.isFinite, maxVal.isFinite, step.isFinite,
            minVal < maxVal, value >= minVal, value <= maxVal, step >= 0 else {
        throw DecodingError.dataCorruptedError(forKey: .kind, in: c, debugDescription: "Invalid slider")
      }
      self = .slider(
        id: id,
        title: try c.decode(DengUiText.self, forKey: .title),
        value: value,
        min: minVal,
        max: maxVal,
        step: step,
        label: try c.decodeIfPresent(DengUiText.self, forKey: .label),
        disabled: try c.decodeIfPresent(Bool.self, forKey: .disabled) ?? false
      )
    case "date_picker":
      let id = try c.decode(String.self, forKey: .id)
      let mode = try c.decode(DengUiDateMode.self, forKey: .mode)
      let value = try c.decode(String.self, forKey: .value)
      let minVal = try c.decodeIfPresent(String.self, forKey: .min)
      let maxVal = try c.decodeIfPresent(String.self, forKey: .max)
      guard !id.isEmpty, Self.validDateValue(value, mode: mode),
            minVal.map({ Self.validDateValue($0, mode: mode) }) ?? true,
            maxVal.map({ Self.validDateValue($0, mode: mode) }) ?? true else {
        throw DecodingError.dataCorruptedError(forKey: .kind, in: c, debugDescription: "Invalid date_picker")
      }
      if let minVal, let maxVal, minVal > maxVal {
        throw DecodingError.dataCorruptedError(forKey: .min, in: c, debugDescription: "Invalid date_picker bounds")
      }
      self = .datePicker(
        id: id,
        title: try c.decode(DengUiText.self, forKey: .title),
        value: value,
        mode: mode,
        min: minVal,
        max: maxVal,
        disabled: try c.decodeIfPresent(Bool.self, forKey: .disabled) ?? false
      )
    case "menu":
      let id = try c.decode(String.self, forKey: .id)
      guard !id.isEmpty else {
        throw DecodingError.dataCorruptedError(forKey: .id, in: c, debugDescription: "Empty menu id")
      }
      let rawContent = try c.decodeIfPresent(DengNode.self, forKey: .content)
      let title = try c.decode(DengUiText.self, forKey: .title)
      let icon = try c.decodeIfPresent(DengUiIcon.self, forKey: .icon)
      let disabled = try c.decodeIfPresent(Bool.self, forKey: .disabled) ?? false
      let actions = try c.decode([DengUiButton].self, forKey: .actions)
      let content: DengNode? = rawContent.flatMap { $0.validPassive ? $0 : nil }
      self = .menu(
        id: id,
        title: title,
        icon: icon,
        disabled: disabled,
        actions: actions,
        content: content
      )
    case "search_picker":
      let id = try c.decode(String.self, forKey: .id)
      let options = try c.decode([DengUiChoice].self, forKey: .options)
      let selected = try c.decodeIfPresent(String.self, forKey: .selected)
      guard !id.isEmpty, !options.isEmpty, options.count <= 2000 else {
        throw DecodingError.dataCorruptedError(forKey: .options, in: c, debugDescription: "Invalid search_picker options")
      }
      var seen = Set<String>()
      for opt in options {
        guard !opt.value.isEmpty, !opt.value.utf8.contains(10), !opt.value.utf8.contains(13),
              seen.insert(opt.value).inserted else {
          throw DecodingError.dataCorruptedError(forKey: .options, in: c, debugDescription: "Invalid search_picker choice")
        }
      }
      if let selected, !seen.contains(selected) {
        throw DecodingError.dataCorruptedError(forKey: .selected, in: c, debugDescription: "Unknown search_picker selection")
      }
      let title = try c.decode(DengUiText.self, forKey: .title)
      let placeholder = try c.decodeIfPresent(DengUiText.self, forKey: .placeholder)
      let clearable = try c.decodeIfPresent(Bool.self, forKey: .clearable) ?? false
      let disabled = try c.decodeIfPresent(Bool.self, forKey: .disabled) ?? false
      self = .searchPicker(
        id: id,
        title: title,
        selected: selected,
        options: options,
        placeholder: placeholder,
        clearable: clearable,
        disabled: disabled
      )
    case "table":
      let id = try c.decode(String.self, forKey: .id)
      let columns = try c.decode([DengUiTableColumn].self, forKey: .columns)
      let rows = try c.decode([DengUiTableRow].self, forKey: .rows)
      let sort = try c.decodeIfPresent(DengUiTableSort.self, forKey: .sort)
      guard !id.isEmpty, (1...24).contains(columns.count), rows.count <= 500 else {
        throw DecodingError.dataCorruptedError(forKey: .columns, in: c, debugDescription: "Invalid table bounds")
      }
      var colIds = Set<String>()
      var sortableIds = Set<String>()
      for col in columns {
        guard !col.id.isEmpty, colIds.insert(col.id).inserted else {
          throw DecodingError.dataCorruptedError(forKey: .columns, in: c, debugDescription: "Invalid table column")
        }
        if let w = col.width, !(40...600).contains(w) {
          throw DecodingError.dataCorruptedError(forKey: .columns, in: c, debugDescription: "Invalid table column width")
        }
        if col.isSortable { sortableIds.insert(col.id) }
      }
      var rowIds = Set<String>()
      for row in rows {
        guard !row.id.isEmpty, rowIds.insert(row.id).inserted, row.cells.count == columns.count else {
          throw DecodingError.dataCorruptedError(forKey: .rows, in: c, debugDescription: "Invalid table row")
        }
      }
      if let sort, !sortableIds.contains(sort.column) {
        throw DecodingError.dataCorruptedError(forKey: .sort, in: c, debugDescription: "Invalid table sort column")
      }
      self = .table(
        id: id,
        title: try c.decode(DengUiText.self, forKey: .title),
        columns: columns,
        rows: rows,
        sort: sort,
        striped: try c.decodeIfPresent(Bool.self, forKey: .striped) ?? false
      )
    case "banner":
      self = .banner(try c.decode(DengUiBanner.self, forKey: .banner))
    case "graphic":
      let graphic = try c.decode(DengUiGraphic.self, forKey: .graphic)
      guard graphic.valid else {
        throw DecodingError.dataCorruptedError(forKey: .graphic, in: c, debugDescription: "Invalid graphic")
      }
      self = .graphic(graphic)
    case "progress":
      let id = try c.decode(String.self, forKey: .id)
      let completed = try c.decode(Int32?.self, forKey: .completed)
      let total = try c.decode(Int32.self, forKey: .total)
      guard !id.isEmpty, total > 0, (completed ?? 0) >= 0, (completed ?? 0) <= total else {
        throw DecodingError.dataCorruptedError(forKey: .completed, in: c, debugDescription: "Invalid progress")
      }
      self = .progress(id: id, title: try c.decode(DengUiText.self, forKey: .title),
                       label: try c.decode(DengUiText.self, forKey: .label), completed: completed, total: total)
    case "button":
      self = .button(try c.decode(DengUiButton.self, forKey: .button))
    case "divider":
      self = .divider
    default:
      throw DecodingError.dataCorruptedError(forKey: .kind, in: c, debugDescription: "Unknown UiItem.kind \(kind)")
    }
  }

  func encode(to encoder: Encoder) throws {
    var c = encoder.container(keyedBy: CodingKeys.self)
    switch self {
    case .row(let id, let title, let subtitle, let value, let icon, let tone, let accessory, let disabled, let action, let actions, let content):
      try c.encode("row", forKey: .kind)
      try c.encode(id, forKey: .id)
      try c.encode(title, forKey: .title)
      try c.encodeIfPresent(subtitle, forKey: .subtitle)
      try c.encodeIfPresent(value, forKey: .value)
      try c.encodeIfPresent(icon, forKey: .icon)
      try c.encode(tone, forKey: .tone)
      try c.encode(accessory, forKey: .accessory)
      try c.encode(disabled, forKey: .disabled)
      try c.encodeIfPresent(action, forKey: .action)
      try c.encode(actions, forKey: .actions)
      try c.encodeIfPresent(content, forKey: .content)
    case .textField(let id, let title, let value, let placeholder, let disabled, let minLines, let maxLines,
                    let secure, let keyboard, let submitLabel, let onSubmit, let error):
      try c.encode(maxLines > 1 ? "text_area" : "text_field", forKey: .kind)
      if maxLines > 1 {
        try c.encode(minLines, forKey: .minLines)
        try c.encode(maxLines, forKey: .maxLines)
      }
      try c.encode(id, forKey: .id)
      try c.encode(title, forKey: .title)
      try c.encode(value, forKey: .value)
      try c.encodeIfPresent(placeholder, forKey: .placeholder)
      try c.encode(disabled, forKey: .disabled)
      if maxLines == 1 {
        if secure { try c.encode(true, forKey: .secure) }
        if keyboard != .default { try c.encode(keyboard, forKey: .keyboard) }
        if submitLabel != .default { try c.encode(submitLabel, forKey: .submitLabel) }
        try c.encodeIfPresent(onSubmit, forKey: .onSubmit)
      }
      try c.encodeIfPresent(error, forKey: .error)
    case .toggle(let id, let title, let subtitle, let checked, let action):
      try c.encode("toggle", forKey: .kind)
      try c.encode(id, forKey: .id)
      try c.encode(title, forKey: .title)
      try c.encodeIfPresent(subtitle, forKey: .subtitle)
      try c.encode(checked, forKey: .checked)
      try c.encode(action, forKey: .action)
    case .picker(let id, let title, let style, let selected, let options):
      try c.encode("picker", forKey: .kind)
      try c.encode(id, forKey: .id)
      try c.encode(title, forKey: .title)
      try c.encode(style, forKey: .style)
      try c.encode(selected, forKey: .selected)
      try c.encode(options, forKey: .options)
    case .slider(let id, let title, let value, let min, let max, let step, let label, let disabled):
      try c.encode("slider", forKey: .kind)
      try c.encode(id, forKey: .id)
      try c.encode(title, forKey: .title)
      try c.encode(value, forKey: .value)
      try c.encode(min, forKey: .min)
      try c.encode(max, forKey: .max)
      try c.encode(step, forKey: .step)
      try c.encodeIfPresent(label, forKey: .label)
      try c.encode(disabled, forKey: .disabled)
    case .datePicker(let id, let title, let value, let mode, let min, let max, let disabled):
      try c.encode("date_picker", forKey: .kind)
      try c.encode(id, forKey: .id)
      try c.encode(title, forKey: .title)
      try c.encode(value, forKey: .value)
      try c.encode(mode, forKey: .mode)
      try c.encodeIfPresent(min, forKey: .min)
      try c.encodeIfPresent(max, forKey: .max)
      try c.encode(disabled, forKey: .disabled)
    case .menu(let id, let title, let icon, let disabled, let actions, let content):
      try c.encode("menu", forKey: .kind)
      try c.encode(id, forKey: .id)
      try c.encode(title, forKey: .title)
      try c.encodeIfPresent(icon, forKey: .icon)
      try c.encode(disabled, forKey: .disabled)
      try c.encode(actions, forKey: .actions)
      try c.encodeIfPresent(content, forKey: .content)
    case .searchPicker(let id, let title, let selected, let options, let placeholder, let clearable, let disabled):
      try c.encode("search_picker", forKey: .kind)
      try c.encode(id, forKey: .id)
      try c.encode(title, forKey: .title)
      try c.encode(selected, forKey: .selected)
      try c.encodeIfPresent(placeholder, forKey: .placeholder)
      try c.encode(clearable, forKey: .clearable)
      try c.encode(disabled, forKey: .disabled)
      try c.encode(options, forKey: .options)
    case .table(let id, let title, let columns, let rows, let sort, let striped):
      try c.encode("table", forKey: .kind)
      try c.encode(id, forKey: .id)
      try c.encode(title, forKey: .title)
      try c.encode(columns, forKey: .columns)
      try c.encode(rows, forKey: .rows)
      try c.encodeIfPresent(sort, forKey: .sort)
      if striped { try c.encode(true, forKey: .striped) }
    case .banner(let b):
      try c.encode("banner", forKey: .kind)
      try c.encode(b, forKey: .banner)
    case .graphic(let g):
      try c.encode("graphic", forKey: .kind)
      try c.encode(g, forKey: .graphic)
    case .progress(let id, let title, let label, let completed, let total):
      try c.encode("progress", forKey: .kind)
      try c.encode(id, forKey: .id)
      try c.encode(title, forKey: .title)
      try c.encode(label, forKey: .label)
      try c.encode(completed, forKey: .completed)
      try c.encode(total, forKey: .total)
    case .button(let b):
      try c.encode("button", forKey: .kind)
      try c.encode(b, forKey: .button)
    case .divider:
      try c.encode("divider", forKey: .kind)
    }
  }
}

// The layout carries references to the existing section items. Reuse the
// ordinary action renderer for every interactive leaf.
struct DengNode: Codable, Equatable, Sendable {
  typealias Paint = DengUiGraphic.Paint
  struct GradientStop: Codable, Equatable, Sendable {
    let position: Int
    let paint: Paint
  }
  struct Gradient: Codable, Equatable, Sendable {
    let kind: String
    let angle, cx, cy: Int
    let stops: [GradientStop]

    var valid: Bool {
      ["linear", "radial"].contains(kind) &&
        (2...8).contains(stops.count) &&
        (0...360).contains(angle) &&
        (0...100).contains(cx) &&
        (0...100).contains(cy) &&
        stops.allSatisfy { (0...100).contains($0.position) && $0.paint.valid }
    }
  }
  struct Typography: Codable, Equatable, Sendable {
    let size, weight, heading: Int
    let line_height, tracking: CGFloat
    let color: Paint?
    let gradient: Gradient?
  }
  struct Asset: Codable, Equatable, Sendable {
    let src, dark, fit: String
    let ratio: CGFloat

    var valid: Bool {
      [src, dark].allSatisfy { path in
        guard !path.isEmpty && path.utf8.count <= 512 else { return false }
        if path.hasPrefix("https://") {
          return path.utf8.count > 8 && path.allSatisfy { $0.isASCII && !$0.isWhitespace && !$0.isNewline }
        }
        return !path.hasPrefix("/") && !path.contains("..") && !path.contains("//") &&
          path.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || "._/-".contains($0)) }
      } && ["contain", "cover"].contains(fit) && (0.05...20).contains(ratio)
    }
  }

  let kind, align, axis: String
  let slot, gap, run_gap, below, weight: Int
  let children: [DengNode]
  let typography: Typography?
  let image: Asset?
  struct Control: Codable, Equatable, Sendable {
    let style: String
    let vertical: Bool
  }
  struct CustomSlot: Codable, Equatable, Sendable {
    let id, slice: String
    let ratio: CGFloat

    var valid: Bool {
      func validIdent(_ s: String) -> Bool {
        !s.isEmpty && s.utf8.count <= 128 &&
          s.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || "._:-".contains($0)) }
      }
      return validIdent(id) && validIdent(slice) && (ratio == 0 || (0.05...20).contains(ratio))
    }
  }
  let custom: CustomSlot?
  let gesture: DengGestureSpec?
  struct Pager: Codable, Equatable, Sendable {
    let id: String
    let selected: Int
    let actions: [DengUiAction]
  }
  struct Refresh: Codable, Equatable, Sendable {
    let id: String
    let refreshing: Bool
    let action: DengUiAction
  }
  struct Modifier: Codable, Equatable, Sendable {
    let kind: String
    let top, trailing, bottom, leading: Int?
    let paint: Paint?
    let gradient: Gradient?
    let material: String?
    let width, height, radius, elevation: Int?
    let ratio, alpha, factor, degrees: CGFloat?
    let x, y: Int?
    let id: String?
    let action: DengUiAction?
    let actions: [DengUiButton]?
    let leading_actions: [DengUiButton]?
    let trailing_actions: [DengUiButton]?
    let ms: Int?
    let curve: String?
    let stiffness, damping: Double?
    let fade: Bool?
    let group: String?
    let drag_type, payload: String?
    let accepts: [String]?
    let bindings: [DengHostBinding]?
    let uniforms: [DengShaderUniform]?
    let safe_top: Bool?
    let safe_trailing: Bool?
    let safe_bottom: Bool?
    let safe_leading: Bool?
    let label: DengUiText?
    let hint: DengUiText?
    let role: String?

    private static func validAnimCurve(curve: String?, ms: Int?, stiffness: Double?, damping: Double?) -> Bool {
      switch curve {
      case "linear", "ease_in", "ease_out", "ease_in_out":
        return ms.map { (0...5000).contains($0) } ?? false
      case "spring":
        return (ms == nil || (0...5000).contains(ms!)) &&
          (stiffness.map { $0.isFinite && (10.0...2000.0).contains($0) } ?? false) &&
          (damping.map { $0.isFinite && (1.0...100.0).contains($0) } ?? false)
      default:
        return false
      }
    }

    private static func validButtons(_ list: [DengUiButton], maxCount: Int, seen: inout Set<String>) -> Bool {
      guard list.count <= maxCount else { return false }
      for btn in list {
        guard DengGestureSpec.validID(btn.id), seen.insert(btn.id).inserted else { return false }
      }
      return true
    }

    func valid(passive: Bool, allowInteractiveSlot: Bool = false) -> Bool {
      switch kind {
      case "padding":
        return [top, trailing, bottom, leading].allSatisfy { $0 == nil || (0...512).contains($0!) }
      case "background":
        return paint?.valid == true
      case "gradient":
        return gradient?.valid == true
      case "material":
        return material != nil && ["thin", "regular", "thick"].contains(material!)
      case "border":
        return paint?.valid == true &&
          (width == nil || (1...16).contains(width!)) &&
          (radius == nil || (0...512).contains(radius!))
      case "clip_rounded":
        return radius.map { (0...512).contains($0) } ?? false
      case "clip_circle":
        return true
      case "shadow":
        return elevation.map { (0...3).contains($0) } ?? false
      case "size", "min_size", "max_size":
        return (width != nil || height != nil) &&
          (width == nil || (0...8192).contains(width!)) &&
          (height == nil || (0...8192).contains(height!))
      case "aspect_ratio":
        return ratio.map { $0.isFinite && (0.05...20).contains($0) } ?? false
      case "opacity":
        return alpha.map { $0.isFinite && (0...1).contains($0) } ?? false
      case "offset":
        return (x == nil || (-2048...2048).contains(x!)) &&
          (y == nil || (-2048...2048).contains(y!))
      case "scale":
        return factor.map { $0.isFinite && (0.01...10).contains($0) } ?? false
      case "rotation":
        return degrees.map { $0.isFinite && (-3600...3600).contains($0) } ?? false
      case "on_tap":
        return (!passive || allowInteractiveSlot) && id.map(DengGestureSpec.validID) == true && action != nil
      case "context_menu":
        guard (!passive || allowInteractiveSlot), let btns = actions, !btns.isEmpty else { return false }
        var seen = Set<String>()
        return Self.validButtons(btns, maxCount: 16, seen: &seen)
      case "swipe_actions":
        guard !passive else { return false }
        let leadingList = leading_actions ?? []
        let trailingList = trailing_actions ?? []
        guard !leadingList.isEmpty || !trailingList.isEmpty else { return false }
        var seen = Set<String>()
        return Self.validButtons(leadingList, maxCount: 4, seen: &seen) &&
          Self.validButtons(trailingList, maxCount: 4, seen: &seen)
      case "animate":
        return Self.validAnimCurve(curve: curve, ms: ms, stiffness: stiffness, damping: damping)
      case "transition":
        return Self.validAnimCurve(curve: curve, ms: ms, stiffness: stiffness, damping: damping) &&
          (x == nil || (-512...512).contains(x!)) &&
          (y == nil || (-512...512).contains(y!)) &&
          (factor == nil || (factor!.isFinite && (0.1...2.0).contains(factor!)))
      case "matched_id":
        guard let id, DengGestureSpec.validID(id) else { return false }
        return group == nil || DengGestureSpec.validID(group!)
      case "draggable":
        return !passive &&
          id.map(DengGestureSpec.validID) == true &&
          drag_type.map(DengGestureSpec.validID) == true &&
          (payload.map { !$0.isEmpty && $0.utf8.count <= 4096 } ?? false)
      case "drop_target":
        return !passive &&
          id.map(DengGestureSpec.validID) == true &&
          (accepts.map { !$0.isEmpty && $0.count <= 16 && $0.allSatisfy(DengGestureSpec.validID) } ?? false)
      case "host_bind":
        guard let list = bindings, !list.isEmpty, list.count <= 16 else { return false }
        return list.allSatisfy(\.valid)
      case "effect":
        guard let id, DengGestureSpec.validID(id) else { return false }
        let us = uniforms ?? []
        guard us.count <= 16 else { return false }
        var seenNames = Set<String>()
        for u in us {
          guard u.valid, seenNames.insert(u.name).inserted else { return false }
        }
        let bs = bindings ?? []
        guard bs.count <= 8, bs.allSatisfy(\.valid) else { return false }
        return true
      case "safe_area_inset":
        return [safe_top, safe_trailing, safe_bottom, safe_leading].contains(true)
      case "hover_style":
        return (paint != nil || factor != nil || alpha != nil) &&
          (paint?.valid ?? true) &&
          (factor.map { $0.isFinite && (0.01...10).contains($0) } ?? true) &&
          (alpha.map { $0.isFinite && (0...1).contains($0) } ?? true)
      case "accessibility":
        return (label != nil || hint != nil || role != nil) &&
          (role == nil || ["button", "header", "link", "image", "summary"].contains(role!))
      default:
        return false
      }
    }
  }
  let pager: Pager?
  let refresh: Refresh?
  let control: Control?
  let caption: DengUiText?
  let modifiers: [Modifier]?
  let snap: String?

  func valid(for items: [DengUiItem]) -> Bool {
    var next = 0
    var count = 0
    func visit(_ node: DengNode, depth: Int, passive: Bool = false, inside: Bool = false) -> Bool {
      if let gesture = node.gesture, passive || inside || !gesture.valid { return false }
      let surface = inside || node.gesture != nil
      if surface && ["pager", "refresh", "scroll", "custom"].contains(node.kind) { return false }
      guard (node.kind == "pager") == (node.pager != nil),
            (node.kind == "refresh") == (node.refresh != nil) else { return false }
      if let p = node.pager {
        guard !passive, node.hasExplicitHeight, node.axis.isEmpty, DengGestureSpec.validID(p.id),
              node.children.indices.contains(p.selected), p.actions.count == node.children.count,
              p.actions.allSatisfy({ $0.isContainerEvent }) else { return false }
      }
      if let r = node.refresh {
        guard !passive, node.hasExplicitHeight, node.axis.isEmpty, DengGestureSpec.validID(r.id),
              node.children.count == 1, r.action.isContainerEvent else { return false }
      }
      count += 1
      guard count <= 512, depth <= 32,
            node.control == nil || (node.kind == "item" && !passive),
            (node.caption != nil) == (passive && (node.kind == "text" || node.kind == "image")),
            ["start", "center", "end", "stretch"].contains(node.align),
            (0...12).contains(node.weight),
            (0...8192).contains(node.below),
            [node.gap, node.run_gap].allSatisfy({ (0...512).contains($0) }),
            node.kind == "scroll" || node.snap == nil,
            node.modifiers == nil || (node.modifiers!.count <= 32 && node.modifiers!.allSatisfy { $0.valid(passive: passive) }),
            (node.kind == "text") == (node.typography != nil),
            (node.kind == "image") == (node.image != nil), node.image?.valid != false,
            (node.kind == "custom") == (node.custom != nil), node.custom?.valid != false
      else { return false }
      if let t = node.typography {
        guard (8...256).contains(t.size), (100...900).contains(t.weight),
              (1...4).contains(t.line_height), (-8...32).contains(t.tracking),
              (0...6).contains(t.heading), t.color?.valid != false, t.gradient?.valid != false else { return false }
      }
      switch node.kind {
      case "row", "column", "overlay", "wrap", "pager", "refresh":
        return node.slot == -1 && node.children.allSatisfy { visit($0, depth: depth + 1, passive: passive, inside: surface) }
      case "scroll":
        return node.slot == -1 && ["horizontal", "vertical"].contains(node.axis) &&
          (node.snap == nil || ["page", "aligned"].contains(node.snap!)) &&
          node.children.count == 1 && visit(node.children[0], depth: depth + 1, passive: passive)
      case "spacer":
        return node.slot == -1 && node.children.isEmpty
      case "text", "image":
        guard node.children.isEmpty else { return false }
        if passive { return node.slot == -1 }
        guard node.slot == next, items.indices.contains(next), case .row = items[next] else { return false }
        next += 1
        return true
      case "custom":
        guard !passive, node.children.isEmpty,
              node.slot == next, items.indices.contains(next), case .row = items[next] else { return false }
        next += 1
        return true
      case "item":
        guard !passive, node.slot == next, items.indices.contains(next) else { return false }
        if surface { guard case .button = items[next] else { return false } }
        next += 1
        guard let control = node.control else { return node.children.isEmpty }
        guard ["automatic", "plain", "outlined", "filled"].contains(control.style) else { return false }
        let expected: Int
        switch items[node.slot] {
        case .button, .toggle, .row, .menu: expected = 1
        case .picker(_, _, _, _, let options) where options.count >= 2: expected = options.count
        default: return false
        }
        guard node.children.count == expected || (node.children.isEmpty && control.style != "automatic")
        else { return false }
        return node.children.allSatisfy { visit($0, depth: depth + 1, passive: true) }
      default: return false
      }
    }
    return visit(self, depth: 1) && next == items.count
  }

  var hasExplicitHeight: Bool {
    modifiers?.contains(where: { $0.kind == "size" && ($0.height ?? 0) > 0 }) ?? false
  }

  var hasExplicitWidth: Bool {
    modifiers?.contains(where: { $0.kind == "size" && ($0.width ?? 0) > 0 }) ?? false
  }

  var validPassive: Bool {
    valid(for: [], passiveRoot: true)
  }

  var validInteractiveSlot: Bool {
    valid(for: [], passiveRoot: true, allowInteractiveSlot: true)
  }

  private func valid(for items: [DengUiItem], passiveRoot: Bool, allowInteractiveSlot: Bool = false) -> Bool {
    if !passiveRoot { return valid(for: items) }
    var count = 0
    func visit(_ node: DengNode, depth: Int) -> Bool {
      count += 1
      guard count <= 256, depth <= 24,
            node.gesture == nil, node.pager == nil, node.refresh == nil,
            node.control == nil, node.custom == nil, node.slot == -1,
            (node.caption != nil) == (node.kind == "text" || node.kind == "image"),
            ["start", "center", "end", "stretch"].contains(node.align),
            (0...12).contains(node.weight),
            (0...8192).contains(node.below),
            [node.gap, node.run_gap].allSatisfy({ (0...512).contains($0) }),
            node.kind == "scroll" || node.snap == nil,
            node.modifiers == nil || (node.modifiers!.count <= 32 && node.modifiers!.allSatisfy { $0.valid(passive: true, allowInteractiveSlot: allowInteractiveSlot) }),
            (node.kind == "text") == (node.typography != nil),
            (node.kind == "image") == (node.image != nil), node.image?.valid != false
      else { return false }
      switch node.kind {
      case "row", "column", "overlay", "wrap":
        return node.children.allSatisfy { visit($0, depth: depth + 1) }
      case "scroll":
        return ["horizontal", "vertical"].contains(node.axis) &&
          (node.snap == nil || ["page", "aligned"].contains(node.snap!)) &&
          node.children.count == 1 && visit(node.children[0], depth: depth + 1)
      case "spacer", "text", "image":
        return node.children.isEmpty
      default:
        return false
      }
    }
    return visit(self, depth: 1)
  }
}

// Keep the subviews mounted when crossing the local width threshold.
private struct DengNodeLayout: Layout {
  let node: DengNode
  let scale: CGFloat

  private func frames(_ proposed: CGSize?, _ views: Subviews) -> (CGSize, [CGRect]) {
    let width: CGFloat? = proposed.flatMap { $0.width.isFinite ? max(0, $0.width) : nil }
    let height: CGFloat? = proposed.flatMap { $0.height.isFinite ? max(0, $0.height) : nil }
    let row = node.kind == "row" && (width ?? .infinity) >= CGFloat(node.below) * max(1, scale)
    let gap = CGFloat(node.gap)
    let gaps = CGFloat(max(0, views.count - 1)) * gap
    let totalWeight = node.children.reduce(0) { $0 + $1.weight }
    let align = node.kind == "row" && !row ? "stretch" : node.align
    var cells = Array(repeating: CGSize.zero, count: views.count)
    var availableMain = max(0, ((row ? width : height) ?? 0) - gaps)
    let canFlex = row ? (width != nil) : (height != nil)
    for i in views.indices {
      let child = node.children[i]
      if canFlex && child.weight > 0 { continue }
      let w = row ? width.map { min($0, availableMain) } : width
      let h = row ? height : height.map { min($0, availableMain) }
      cells[i] = views[i].sizeThatFits(.init(width: w, height: h))
      if row {
        availableMain = max(0, availableMain - cells[i].width)
      } else {
        availableMain = max(0, availableMain - cells[i].height)
        if align == "stretch", !child.hasExplicitWidth, let width { cells[i].width = width }
      }
    }
    if totalWeight > 0 && canFlex {
      for i in views.indices where node.children[i].weight > 0 {
        let share = availableMain * CGFloat(node.children[i].weight) / CGFloat(totalWeight)
        if row {
          cells[i] = views[i].sizeThatFits(.init(width: share, height: height))
          cells[i].width = share
        } else {
          cells[i] = views[i].sizeThatFits(.init(width: width, height: share))
          cells[i].height = share
          if align == "stretch", !node.children[i].hasExplicitWidth, let width { cells[i].width = width }
        }
      }
    }
    let total = cells.reduce(gaps) { $0 + (row ? $1.width : $1.height) }
    let cross = cells.map { row ? $0.height : $0.width }.max() ?? 0
    // A nested row of fixed controls must leave space for its siblings.
    let fit = row && totalWeight == 0 && node.below == 0
    let size = CGSize(width: fit ? total : (width ?? (row ? total : cross)), height: row ? cross : total)
    var cursor: CGFloat = 0
    let frames = cells.map { cell -> CGRect in
      let extra = row ? size.height - cell.height : size.width - cell.width
      let offset = align == "center" ? extra / 2 : align == "end" ? extra : 0
      defer { cursor += gap + (row ? cell.width : cell.height) }
      return CGRect(x: row ? cursor : offset, y: row ? offset : cursor, width: cell.width,
                    height: row && align == "stretch" ? size.height : cell.height)
    }
    return (size, frames)
  }

  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    let size: CGSize? = (proposal.width != nil || proposal.height != nil)
      ? CGSize(width: proposal.width ?? .infinity, height: proposal.height ?? .infinity) : nil
    return frames(size, subviews).0
  }

  func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
    let rects = frames(bounds.size, subviews).1
    for i in subviews.indices {
      let r = rects[i]
      subviews[i].place(at: CGPoint(x: bounds.minX + r.minX, y: bounds.minY + r.minY),
                        anchor: .topLeading, proposal: ProposedViewSize(r.size))
    }
  }
}

private struct DengFlowLayout: Layout {
  let gap: CGFloat
  let runGap: CGFloat
  let align: String

  private struct Placed {
    var x: CGFloat
    var y: CGFloat
    var size: CGSize
  }

  private func arrange(maxWidth: CGFloat?, subviews: Subviews) -> (CGSize, [Placed]) {
    let limit = maxWidth.flatMap { $0.isFinite ? max(0, $0) : nil }
    var placed = [Placed]()
    var lines = [(range: Range<Int>, height: CGFloat)]()
    var x: CGFloat = 0
    var y: CGFloat = 0
    var lineStart = 0
    var lineHeight: CGFloat = 0
    var usedWidth: CGFloat = 0
    for view in subviews {
      let size = view.sizeThatFits(.init(width: limit, height: nil))
      if x > 0, let limit, x + gap + size.width > limit {
        lines.append((lineStart..<placed.count, lineHeight))
        y += lineHeight + runGap
        x = 0
        lineStart = placed.count
        lineHeight = 0
      }
      if x > 0 { x += gap }
      placed.append(Placed(x: x, y: y, size: size))
      x += size.width
      lineHeight = max(lineHeight, size.height)
      usedWidth = max(usedWidth, x)
    }
    if lineStart < placed.count {
      lines.append((lineStart..<placed.count, lineHeight))
      y += lineHeight
    }
    for line in lines {
      for idx in line.range {
        let extra = line.height - placed[idx].size.height
        switch align {
        case "center": placed[idx].y += extra / 2
        case "end": placed[idx].y += extra
        case "stretch": placed[idx].size.height = line.height
        default: break
        }
      }
    }
    return (CGSize(width: limit ?? usedWidth, height: y), placed)
  }

  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    arrange(maxWidth: proposal.width, subviews: subviews).0
  }

  func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
    let items = arrange(maxWidth: bounds.width, subviews: subviews).1
    for i in subviews.indices {
      let item = items[i]
      subviews[i].place(at: CGPoint(x: bounds.minX + item.x, y: bounds.minY + item.y),
                        anchor: .topLeading, proposal: ProposedViewSize(item.size))
    }
  }
}

private struct DengHoverStyleModifier: ViewModifier {
  let background: Color?
  let scale: CGFloat?
  let opacity: Double?
  @State private var isHovered = false
  func body(content: Content) -> some View {
    content
      .background(isHovered ? (background ?? .clear) : .clear)
      .scaleEffect(isHovered ? (scale ?? 1.0) : 1.0)
      .opacity(isHovered ? (opacity ?? 1.0) : 1.0)
      .onHover { isHovered = $0 }
  }
}

private struct DengScrollTargetLayoutModifier: ViewModifier {
  let enabled: Bool
  func body(content: Content) -> some View {
    if enabled {
      if #available(iOS 17.0, macOS 14.0, *) {
        content.scrollTargetLayout()
      } else {
        content
      }
    } else {
      content
    }
  }
}

private struct DengScrollSnapBehaviorModifier: ViewModifier {
  let snap: String?
  func body(content: Content) -> some View {
    if #available(iOS 17.0, macOS 14.0, *) {
      if snap == "page" {
        #if os(iOS)
        content.scrollTargetBehavior(.paging)
        #else
        content.scrollTargetBehavior(.viewAligned)
        #endif
      } else if snap == "aligned" {
        content.scrollTargetBehavior(.viewAligned)
      } else {
        content
      }
    } else {
      content
    }
  }
}

struct DengNodeView: View {
  let node: DengNode
  let items: [DengUiItem]
  let resolve: (String, [String: String]) -> String
  let render: (DengUiItem) -> AnyView
  let activate: (DengUiAction) -> Void
  let selectedRoute: String?
  @Environment(\.colorScheme) private var scheme
  @Environment(\.dengCustomSlot) private var customSlotBox
  @Environment(\.dengShaderEffect) private var shaderEffectBox
  @Environment(\.dengMatchedNamespace) private var envMatchedNamespace
  @ScaledMetric(relativeTo: .body) private var scale: CGFloat = 1
  @Namespace private var matchedNamespace

  init(node: DengNode, items: [DengUiItem],
       resolve: @escaping (String, [String: String]) -> String,
       activate: @escaping (DengUiAction) -> Void, selectedRoute: String? = nil,
       render: @escaping (DengUiItem) -> AnyView) {
    self.activate = activate
    self.selectedRoute = selectedRoute
    self.node = node
    self.items = items
    self.resolve = resolve
    self.render = render
  }

  private func paint(_ p: DengNode.Paint?) -> Color {
    guard let p else { return .clear }
    return Color(rgb: scheme == .dark ? p.dark : p.light).opacity(Double(p.opacity) / 100)
  }

  private var label: String {
    if let caption = node.caption { return caption.resolve(resolve) }
    guard items.indices.contains(node.slot), case .row(_, let text, _, _, _, _, _, _, _, _, _) = items[node.slot]
    else { return "" }
    return text.resolve(resolve)
  }

  private func child(_ index: Int) -> DengNodeView {
    DengNodeView(node: node.children[index], items: items, resolve: resolve,
                 activate: activate, selectedRoute: selectedRoute, render: render)
  }

  private var children: some View {
    ForEach(node.children.indices, id: \.self) { i in child(i) }
  }

  @ViewBuilder private func controlLabel(_ control: DengNode.Control, index: Int,
                                         title: String, selected: Bool,
                                         primary: Bool = false, destructive: Bool = false) -> some View {
    let accent = destructive ? Color.red : Color.accentColor
    let filled = control.style == "filled" && (primary || selected)
    let shape = RoundedRectangle(cornerRadius: 12)
    let background = filled ? accent : accent.opacity(selected ? 0.15 : control.style == "filled" ? 0.08 : 0)
    Group {
      if node.children.indices.contains(index) {
        AnyView(child(index))
      } else {
        HStack {
          if selected { Image(systemName: "checkmark") }
          Text(verbatim: title)
        }
      }
    }
    .padding(.horizontal, 12).padding(.vertical, 6)
    .frame(minWidth: 44, minHeight: 44)
    .foregroundStyle(filled ? Color.white : accent)
    .background(background, in: shape)
    .overlay { shape.strokeBorder(control.style == "outlined" ? accent : Color.clear) }
    .contentShape(Rectangle())
  }

  private func styledAction(_ control: DengNode.Control, id: String, label: DengUiText,
                            action: DengUiAction, disabled: Bool, destructive: Bool) -> some View {
    let selected = selectedRoute == id
    let title = label.resolve(resolve)
    return DengSemanticActionControl(action: action, role: destructive ? .destructive : nil,
                                     disabled: disabled, onTrigger: activate) {
      controlLabel(control, index: 0, title: title, selected: selected,
                   primary: true, destructive: destructive)
    }
    .buttonStyle(.plain).accessibilityLabel(Text(verbatim: title))
    .accessibilityAddTraits(selected ? .isSelected : [])
    .dengControlID(id, disabled: disabled)
    .id(id)
  }

  @ViewBuilder private func styledControl(_ control: DengNode.Control) -> some View {
    switch items[node.slot] {
    case .button(let button):
      if let look = button.look {
        DengThemedButton(button: button, look: look, resolve: resolve, activate: activate,
                         customLabel: node.children.isEmpty ? nil : AnyView(child(0)))
      } else {
        styledAction(control, id: button.id, label: button.label, action: button.action,
                     disabled: button.disabled, destructive: button.role == .destructive)
      }
    case .row(let id, let title, _, _, _, let tone, _, let disabled, let action, _, _):
      if let action {
        styledAction(control, id: id, label: title, action: action, disabled: disabled,
                     destructive: tone == .destructive)
      } else {
        controlLabel(control, index: 0, title: title.resolve(resolve), selected: false)
          .accessibilityLabel(Text(verbatim: title.resolve(resolve)))
          .dengControlID(id, disabled: disabled, takesTap: false)
      }
    case .menu(let id, let title, _, let disabled, let actions, _):
      Menu {
        ForEach(actions, id: \.id) { btn in
          Button(role: btn.role == .destructive ? .destructive : nil) {
            activate(btn.action)
          } label: {
            Text(btn.label.resolve(resolve))
          }
          .disabled(btn.disabled)
        }
      } label: {
        controlLabel(control, index: 0, title: title.resolve(resolve), selected: false)
      }
      .disabled(disabled)
      .accessibilityLabel(Text(verbatim: title.resolve(resolve)))
      .dengControlID(id, disabled: disabled)
    case .toggle(let id, let name, _, let checked, let action):
      let title = name.resolve(resolve)
      Button { activate(action) } label: {
        controlLabel(control, index: 0, title: title, selected: checked)
      }
      .buttonStyle(.plain)
      .accessibilityRepresentation {
        Toggle(title, isOn: Binding(get: { checked }, set: { if $0 != checked { activate(action) } }))
      }
      .dengControlID(id)
    case .picker(let id, let title, _, let selected, let options):
      let gap = CGFloat(node.gap)
      let layout = control.vertical ? AnyLayout(VStackLayout(spacing: gap)) : AnyLayout(HStackLayout(spacing: gap))
      layout {
        ForEach(Array(options.enumerated()), id: \.element.value) { i, option in
          let active = selected == option.value
          let label = option.label.resolve(resolve)
          Button {
            if !active { activate(option.action) }
          } label: {
            controlLabel(control, index: i, title: label, selected: active)
          }
          .buttonStyle(.plain).accessibilityLabel(Text(verbatim: label))
          .accessibilityAddTraits(active ? .isSelected : [])
          .dengControlID(id + ":" + option.value)
        }
      }
      .accessibilityElement(children: .contain)
      .accessibilityLabel(Text(verbatim: title.resolve(resolve)))
      .dengControlID(id, takesTap: false)
    default:
      EmptyView()
    }
  }


  private func gradientStyle(_ g: DengNode.Gradient) -> AnyShapeStyle {
    let stops = g.stops
      .sorted { $0.position < $1.position }
      .map { SwiftUI.Gradient.Stop(color: paint($0.paint), location: CGFloat($0.position) / 100.0) }
    if g.kind == "radial" {
      return AnyShapeStyle(
        EllipticalGradient(
          stops: stops,
          center: UnitPoint(x: CGFloat(g.cx) / 100.0, y: CGFloat(g.cy) / 100.0),
          startRadiusFraction: 0,
          endRadiusFraction: 0.72
        )
      )
    }
    let rad = CGFloat(g.angle) * .pi / 180
    let dx = sin(rad), dy = -cos(rad)
    let half = (abs(dx) + abs(dy)) / 2
    let start = UnitPoint(x: 0.5 - half * dx, y: 0.5 - half * dy)
    let end = UnitPoint(x: 0.5 + half * dx, y: 0.5 + half * dy)
    return AnyShapeStyle(LinearGradient(stops: stops, startPoint: start, endPoint: end))
  }

  @ViewBuilder private var content: some View {
    if let t = node.typography, !node.children.indices.contains(0), node.kind == "text", node.caption == nil,
       items.indices.contains(node.slot),
       case .row(let slotId, _, _, _, _, _, _, _, _, _, _) = items[node.slot] {
      DengNodeTextLeaf(
        slotId: slotId,
        fallback: node.caption ?? items[node.slot].rowTitleFallback,
        resolve: resolve,
        typography: t,
        color: t.color.map { paint($0) },
        gradient: t.gradient.map { gradientStyle($0) },
        scale: scale
      )
    } else if let t = node.typography {
      let size = CGFloat(t.size) * scale
      let weights: [Font.Weight] = [.ultraLight, .thin, .light, .regular, .medium, .semibold, .bold, .heavy, .black]
      let baseText = Text(verbatim: label)
        .font(.system(size: size, weight: weights[(t.weight + 50) / 100 - 1]))
        .tracking(t.tracking * scale)
        .lineSpacing(max(0, size * (t.line_height - 1.2)))
        .accessibilityAddTraits(t.heading == 0 ? [] : .isHeader)
      if let g = t.gradient {
        baseText.foregroundStyle(gradientStyle(g))
      } else {
        baseText.foregroundColor(t.color == nil ? nil : paint(t.color))
      }
    } else if let image = node.image {
      let source = scheme == .dark ? image.dark : image.src
      Color.clear.aspectRatio(image.ratio, contentMode: .fit)
        .overlay {
          if source.hasPrefix("https://"), let url = URL(string: source) {
            AsyncImage(url: url) { phase in
              switch phase {
              case .success(let loaded):
                loaded.resizable().aspectRatio(contentMode: image.fit == "cover" ? .fill : .fit)
              case .failure:
                Color.secondary.opacity(0.10)
                  .overlay {
                    Image(systemName: "photo")
                      .foregroundStyle(.secondary)
                  }
              case .empty:
                Color.secondary.opacity(0.08)
                  .overlay {
                    ProgressView().controlSize(.small)
                  }
              @unknown default:
                Color.clear
              }
            }
          } else {
            Image(source).resizable()
              .aspectRatio(contentMode: image.fit == "cover" ? .fill : .fit)
          }
        }
        .clipped().accessibilityElement(children: .ignore).accessibilityLabel(Text(verbatim: label))
    } else if let spec = node.custom {
      let info = DengCustomSlot(id: spec.id, slice: spec.slice, ratio: spec.ratio, fallback: label)
      let rendered: AnyView = customSlotBox?.render(info) ?? AnyView(
        Text(verbatim: label)
          .font(.subheadline)
          .foregroundStyle(.secondary)
          .padding(12)
          .frame(maxWidth: .infinity, minHeight: 48)
          .background(Color.secondary.opacity(0.08))
          .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
      )
      if spec.ratio > 0 {
        Color.clear
          .aspectRatio(spec.ratio, contentMode: .fit)
          .overlay { rendered }
          .clipped()
      } else {
        rendered
      }
    } else if let control = node.control {
      styledControl(control)
    } else if node.kind == "item" {
      render(items[node.slot])
    } else if node.kind == "spacer" {
      Color.clear.frame(height: 0)
    } else if node.kind == "overlay" {
      ZStack(alignment: node.align == "start" ? .topLeading : node.align == "end" ? .bottomTrailing : .center) {
        children
      }
    } else if node.kind == "wrap" {
      DengFlowLayout(gap: CGFloat(node.gap), runGap: CGFloat(node.run_gap), align: node.align) { children }
    } else if let p = node.pager {
      DengPager(spec: p, activate: activate, page: child).id(p.id)
    } else if let r = node.refresh {
      DengRefreshContainer(spec: r, activate: activate) { child(0) }.id(r.id)
    } else if node.kind == "scroll" {
      let vertical = node.axis == "vertical"
      ScrollView(vertical ? .vertical : .horizontal) {
        Group {
          if vertical {
            VStack(alignment: .leading, spacing: 0) { children }
          } else {
            HStack(alignment: .center, spacing: 0) { children }
          }
        }
        .modifier(DengScrollTargetLayoutModifier(enabled: node.snap == "page" || node.snap == "aligned"))
      }
      .modifier(DengScrollSnapBehaviorModifier(snap: node.snap))
    } else {
      DengNodeLayout(node: node, scale: scale) { children }
    }
  }

  private func applyModifiers<V: View>(to base: V, modifiers: [DengNode.Modifier]) -> AnyView {
    // Compose applies modifiers outer-to-inner; SwiftUI wraps inner-to-outer,
    // so iterate in reverse to preserve identical outer-to-inner visual order.
    var current = AnyView(base)
    for m in modifiers.reversed() {
      switch m.kind {
      case "padding":
        current = AnyView(current.padding(EdgeInsets(
          top: CGFloat(m.top ?? 0),
          leading: CGFloat(m.leading ?? 0),
          bottom: CGFloat(m.bottom ?? 0),
          trailing: CGFloat(m.trailing ?? 0)
        )))
      case "background":
        current = AnyView(current.background(paint(m.paint)))
      case "gradient":
        if let g = m.gradient {
          current = AnyView(current.background(Rectangle().fill(gradientStyle(g))))
        }
      case "material":
        switch m.material {
        case "thin": current = AnyView(current.background(Rectangle().fill(.thinMaterial)))
        case "regular": current = AnyView(current.background(Rectangle().fill(.regularMaterial)))
        case "thick": current = AnyView(current.background(Rectangle().fill(.thickMaterial)))
        default: break
        }
      case "border":
        let shape = RoundedRectangle(cornerRadius: CGFloat(m.radius ?? 0))
        current = AnyView(current.overlay(
          shape.strokeBorder(paint(m.paint), lineWidth: CGFloat(m.width ?? 1)).allowsHitTesting(false)
        ))
      case "clip_rounded":
        current = AnyView(current.clipShape(RoundedRectangle(cornerRadius: CGFloat(m.radius ?? 0))))
      case "clip_circle":
        current = AnyView(current.clipShape(Circle()))
      case "shadow":
        let e = m.elevation ?? 0
        current = AnyView(current.shadow(
          color: e > 0
            ? Color.black.opacity((scheme == .dark ? 0.24 : 0.06) + Double(e) * (scheme == .dark ? 0.08 : 0.04))
            : .clear,
          radius: CGFloat(e * 4), x: 0, y: CGFloat(e * 2)
        ))
      case "size":
        current = AnyView(current.frame(
          width: m.width.map { CGFloat($0) },
          height: m.height.map { CGFloat($0) }
        ))
      case "min_size":
        current = AnyView(current.frame(
          minWidth: m.width.map { CGFloat($0) },
          minHeight: m.height.map { CGFloat($0) }
        ))
      case "max_size":
        current = AnyView(current.frame(
          maxWidth: m.width.map { CGFloat($0) },
          maxHeight: m.height.map { CGFloat($0) }
        ))
      case "aspect_ratio":
        if let r = m.ratio {
          current = AnyView(current.aspectRatio(r, contentMode: .fit))
        }
      case "opacity":
        if let a = m.alpha {
          current = AnyView(current.opacity(Double(a)))
        }
      case "offset":
        current = AnyView(current.offset(x: CGFloat(m.x ?? 0), y: CGFloat(m.y ?? 0)))
      case "scale":
        if let f = m.factor {
          current = AnyView(current.scaleEffect(f))
        }
      case "rotation":
        if let d = m.degrees {
          current = AnyView(current.rotationEffect(.degrees(Double(d))))
        }
      case "on_tap":
        if let id = m.id, let act = m.action {
          current = AnyView(
            current
              .contentShape(Rectangle())
              .onTapGesture { activate(act) }
              .accessibilityAddTraits(.isButton)
              .dengControlID(id)
          )
        }
      case "context_menu":
        if let btns = m.actions, !btns.isEmpty {
          current = AnyView(current.contextMenu {
            ForEach(btns, id: \.id) { btn in
              Button(role: btn.role == .destructive ? .destructive : nil) {
                activate(btn.action)
              } label: {
                if let icon = btn.icon {
                  Label {
                    Text(btn.label.resolve(resolve))
                  } icon: {
                    DengIconView(icon: icon)
                  }
                } else {
                  Text(btn.label.resolve(resolve))
                }
              }
              .disabled(btn.disabled)
            }
          })
        }
      case "swipe_actions":
        if let leadingBtns = m.leading_actions, !leadingBtns.isEmpty {
          current = AnyView(current.swipeActions(edge: .leading, allowsFullSwipe: false) {
            ForEach(leadingBtns, id: \.id) { btn in
              Button(role: btn.role == .destructive ? .destructive : nil) {
                activate(btn.action)
              } label: {
                Text(btn.label.resolve(resolve))
              }
              .disabled(btn.disabled)
            }
          })
        }
        if let trailingBtns = m.trailing_actions, !trailingBtns.isEmpty {
          current = AnyView(current.swipeActions(edge: .trailing, allowsFullSwipe: false) {
            ForEach(trailingBtns, id: \.id) { btn in
              Button(role: btn.role == .destructive ? .destructive : nil) {
                activate(btn.action)
              } label: {
                Text(btn.label.resolve(resolve))
              }
              .disabled(btn.disabled)
            }
          })
        }
      case "animate":
        current = AnyView(current.animation(modifierAnimation(for: m), value: node))
      case "transition":
        var t: AnyTransition = (m.fade ?? true) ? .opacity : .identity
        if (m.x ?? 0) != 0 || (m.y ?? 0) != 0 {
          t = t.combined(with: .offset(x: CGFloat(m.x ?? 0), y: CGFloat(m.y ?? 0)))
        }
        if let f = m.factor, f != 1 {
          t = t.combined(with: .scale(scale: f))
        }
        current = AnyView(current.transition(t.animation(modifierAnimation(for: m))))
      case "matched_id":
        if let id = m.id {
          let key = "\(m.group ?? "default"):\(id)"
          current = AnyView(current.matchedGeometryEffect(id: key, in: envMatchedNamespace ?? matchedNamespace))
        }
      case "draggable":
        if let id = m.id, let dt = m.drag_type, let payload = m.payload {
          let encoded = "dengui:\(dt):\(id):\(payload)"
          current = AnyView(current.draggable(encoded).dengControlID(id))
        }
      case "drop_target":
        if let id = m.id, let accepts = m.accepts, !accepts.isEmpty {
          let action = m.action
          current = AnyView(
            current.dropDestination(for: String.self) { items, _ in
              guard let raw = items.first else { return false }
              var dragType = accepts[0]
              var sourceId: String? = nil
              var payload = raw
              if raw.hasPrefix("dengui:") {
                let rest = String(raw.dropFirst(7))
                if let c1 = rest.firstIndex(of: ":") {
                  let dt = String(rest[..<c1])
                  let after1 = rest[rest.index(after: c1)...]
                  if let c2 = after1.firstIndex(of: ":") {
                    dragType = dt
                    sourceId = String(after1[..<c2])
                    payload = String(after1[after1.index(after: c2)...])
                  }
                }
              }
              guard accepts.contains(dragType) else { return false }
              if let action {
                activate(action)
              } else {
                var valObj: [String: JSONValue] = [
                  "drag_type": .string(dragType),
                  "payload": .string(payload),
                ]
                if let sourceId, !sourceId.isEmpty {
                  valObj["source_id"] = .string(sourceId)
                }
                activate(DengUiAction(
                  eventJson: .object([
                    "$dengui_input": .object([
                      "id": .string(id),
                      "kind": .string("drop"),
                      "value": .object(valObj),
                    ])
                  ]),
                  openSheet: nil,
                  dismissSheet: false,
                  confirm: nil
                ))
              }
              return true
            }
            .dengControlID(id, takesTap: false)
          )
        }
      case "host_bind":
        if let list = m.bindings, !list.isEmpty {
          current = AnyView(current.modifier(DengHostBindModifier(bindings: list)))
        }
      case "effect":
        if let id = m.id {
          let info = DengShaderEffect(id: id, uniforms: m.uniforms ?? [], bindings: m.bindings ?? [])
          if let customView = shaderEffectBox?.render(info, current) {
            current = customView
          } else if DengBuiltInShaderModifier.supports(id) {
            current = AnyView(current.modifier(DengBuiltInShaderModifier(effect: info)))
          } else if let blurUniform = info.uniforms.first(where: { $0.name == "u_blur" && $0.kind == "float" }),
                    let r = blurUniform.value, r > 0 {
            current = AnyView(current.blur(radius: CGFloat(r)))
          }
        }
      case "safe_area_inset":
        var edges: Edge.Set = []
        if m.safe_top == true { edges.insert(.top) }
        if m.safe_trailing == true { edges.insert(.trailing) }
        if m.safe_bottom == true { edges.insert(.bottom) }
        if m.safe_leading == true { edges.insert(.leading) }
        if !edges.isEmpty {
          if #available(iOS 17.0, macOS 14.0, *) {
            current = AnyView(current.safeAreaPadding(edges))
          }
        }
      case "hover_style":
        let bg: Color? = m.paint != nil ? paint(m.paint) : nil
        current = AnyView(current.modifier(DengHoverStyleModifier(
          background: bg,
          scale: m.factor,
          opacity: m.alpha.map { Double($0) }
        )))
      case "accessibility":
        if let lbl = m.label {
          current = AnyView(current.accessibilityLabel(Text(verbatim: lbl.resolve(resolve))))
        }
        if let hnt = m.hint {
          current = AnyView(current.accessibilityHint(Text(verbatim: hnt.resolve(resolve))))
        }
        if let r = m.role {
          switch r {
          case "button": current = AnyView(current.accessibilityAddTraits(.isButton))
          case "header": current = AnyView(current.accessibilityAddTraits(.isHeader))
          case "link": current = AnyView(current.accessibilityAddTraits(.isLink))
          case "image": current = AnyView(current.accessibilityAddTraits(.isImage))
          case "summary": current = AnyView(current.accessibilityAddTraits(.isSummaryElement))
          default: break
          }
        }
      default:
        break
      }
    }
    return current
  }

  private func modifierAnimation(for m: DengNode.Modifier) -> Animation {
    let duration = Double(m.ms ?? 220) / 1000.0
    switch m.curve {
    case "spring":
      return .interpolatingSpring(stiffness: m.stiffness ?? 300.0, damping: m.damping ?? 24.0)
    case "linear":
      return .linear(duration: duration)
    case "ease_in":
      return .easeIn(duration: duration)
    case "ease_out":
      return .easeOut(duration: duration)
    default:
      return .easeInOut(duration: duration)
    }
  }

  var body: some View {
    let base = content
      .modifier(DengButtonBounds(enabled: node.kind == "item"))
      .modifier(DengGestures(spec: node.gesture, activate: activate))
    if let mods = node.modifiers, !mods.isEmpty {
      applyModifiers(to: base, modifiers: mods)
    } else {
      base
    }
  }
}

struct DengUiSection: Codable, Equatable, Sendable, Identifiable {
  let id: String
  let header: DengUiText?
  let footer: DengUiText?
  let items: [DengUiItem]
  var stickyHeader: Bool? = nil
  var reorderable: Bool? = nil
  var grid: DengUiGridLayout? = nil
  var composition: DengNode? = nil

  enum CodingKeys: String, CodingKey {
    case id, header, footer, items, grid, composition
    case stickyHeader = "sticky_header"
    case reorderable
  }

  var isStickyHeader: Bool { stickyHeader ?? false }
  var isReorderable: Bool { reorderable ?? false }

  func moveAction(from source: String, to destination: String) -> DengUiAction? {
    var ids = items.compactMap(\.itemID)
    guard source != destination, let from = ids.firstIndex(of: source),
          let to = ids.firstIndex(of: destination) else { return nil }
    ids.remove(at: from)
    ids.insert(source, at: to)
    return reorderAction(ids)
  }

  func reorderAction(_ nextIds: [String]) -> DengUiAction? {
    guard isReorderable, composition == nil else { return nil }
    let current = items.compactMap(\.itemID)
    guard !current.isEmpty, current.count == items.count, Set(current).count == current.count,
          nextIds.count == current.count,
          Set(nextIds) == Set(current) else { return nil }
    return DengUiAction(
      eventJson: .object([
        "$dengui_input": .object([
          "id": .string(id),
          "kind": .string("reorder"),
          "value": .array(nextIds.map { .string($0) }),
        ])
      ]),
      openSheet: nil,
      dismissSheet: false,
      confirm: nil
    )
  }

  var checkedComposition: DengNode? {
    guard let composition, composition.valid(for: items) else { return nil }
    return composition
  }

  var rows: [(key: String, offset: Int, item: DengUiItem)] {
    items.enumerated().map { index, item in
      if case .divider = item { return ("divider_\(index)", index, item) }
      return (item.listIdentity, index, item)
    }
  }
}

// DengUiSheet is generated in DengSemanticProtocol.generated.swift.
extension DengUiSheet: Identifiable {}

struct DengUiPresentation: Codable, Equatable, Sendable {
  let id: String
  let onDismiss: JSONValue
  var split: Bool? = nil
  var placement: String? = nil

  private enum CodingKeys: String, CodingKey {
    case id, split, placement
    case onDismiss = "on_dismiss"
  }
}

// DengUiNavEntry, DengUiNavStack, and DengUiPopover are generated in DengSemanticProtocol.generated.swift.
extension DengUiNavEntry: Identifiable {}
extension DengUiPopover: Identifiable {}

struct DengUiPalette: Codable, Equatable, Sendable {
  let page, surface, ink, muted, accent: Int
}

struct DengUiStyle: Codable, Equatable, Sendable {
  let light, dark: DengUiPalette
  let inset, gap, radius, min_column, max_width, motion_ms: Int
  let serif: Bool

  func columns(width: CGFloat, scale: CGFloat, group: DengUiGroup? = nil) -> Int {
    let available = min(width, CGFloat(max_width)) - 2 * CGFloat(inset)
    let minimum = CGFloat(group?.min_column ?? min_column) * max(1, scale)
    let limit = min(group?.columns ?? 2, group?.count ?? 2)
    guard limit > 1 else { return 1 }
    for n in stride(from: limit, through: 2, by: -1) {
      if available >= CGFloat(n) * minimum + CGFloat(n - 1) * CGFloat(gap) { return n }
    }
    return 1
  }
}

struct DengUiMotion: Codable, Equatable, Sendable {
  enum Curve: String, Codable, Sendable { case Linear, EaseOut, EaseInOut }
  let ms: Int
  let curve: Curve
  let fade: Bool
  let rise, scale: Int

  var timing: UnitCurve {
    switch curve {
    case .Linear: return .linear
    case .EaseOut: return .bezier(startControlPoint: .zero, endControlPoint: UnitPoint(x: 0.58, y: 1))
    case .EaseInOut: return .bezier(startControlPoint: UnitPoint(x: 0.42, y: 0), endControlPoint: UnitPoint(x: 0.58, y: 1))
    }
  }

  func shouldReveal(after interval: Double?) -> Bool {
    ms > 0 && (fade || rise != 0 || scale != 100) && (interval ?? .infinity) >= Double(ms)
  }

  func transform(_ progress: Double) -> (opacity: Double, y: CGFloat, scale: CGFloat) {
    (fade ? progress : 1, CGFloat(rise) * (1 - progress),
     1 + (CGFloat(scale) / 100 - 1) * (1 - progress))
  }

  var animation: Animation? {
    guard ms > 0 else { return nil }
    let duration = Double(ms) / 1000
    switch curve {
    case .Linear: return .linear(duration: duration)
    case .EaseOut: return .timingCurve(0, 0, 0.58, 1, duration: duration)
    case .EaseInOut: return .timingCurve(0.42, 0, 0.58, 1, duration: duration)
    }
  }

  var effect: AnyTransition {
    guard ms > 0 else { return .identity }
    var effect: AnyTransition = fade ? .opacity : .identity
    if rise != 0 { effect = effect.combined(with: .offset(y: CGFloat(rise))) }
    if scale != 100 { effect = effect.combined(with: .scale(scale: CGFloat(scale) / 100)) }
    return effect
  }
}

// A section can receive a new ordering before its previous insertions and
// removals have finished. Only a change of identity starts this clock.
final class DengRowChanges {
  private var previous: [String]?
  private var changedAt: Double?
  private var reveal = false

  func shouldAnimate(_ ids: [String], motion: DengUiMotion?, now: Double) -> Bool {
    guard let motion else {
      previous = nil
      changedAt = nil
      reveal = false
      return false
    }
    if previous != ids {
      reveal = motion.shouldReveal(after: changedAt.map { now - $0 })
      previous = ids
      changedAt = now
    }
    return reveal
  }
}

struct DengRowMotion: ViewModifier {
  let ids: [String]
  let motion: DengUiMotion?
  @State private var changes = DengRowChanges()

  func body(content: Content) -> some View {
    content.transaction(value: ids) { transaction in
      let now = Double(DispatchTime.now().uptimeNanoseconds) / 1_000_000
      let animate = changes.shouldAnimate(ids, motion: motion, now: now)
      if !transaction.disablesAnimations {
        transaction.animation = animate ? motion?.animation : nil
      }
      #if DENGUI_SEMANTIC_PROBE
      if let first = ids.first {
        DengSemanticProbe.transitions[first] = transaction.animation != nil
      }
      #endif
    }
  }
}

private struct DengValueText: View {
  let value: String
  let motion: DengUiMotion?

  var body: some View {
    Text(value).modifier(DengValueReveal(value: value, motion: motion))
  }
}

// Text and drawings use the same reveal and interruption policy. The
// accessible element keeps its identity while the presentation changes.
struct DengValueReveal<Value: Equatable & Sendable>: ViewModifier {
  let value: Value
  let motion: DengUiMotion?
  @State private var changedAt: Double?
  @State private var trigger = 0
  @State private var interrupted = false

  func body(content: Content) -> some View {
    if let motion, motion.shouldReveal(after: nil) {
      let snap = interrupted
      content
        .keyframeAnimator(initialValue: 1.0, trigger: trigger) { content, progress in
          let frame = motion.transform(snap ? 1 : progress)
          content.opacity(frame.opacity).scaleEffect(frame.scale).offset(y: frame.y)
        } keyframes: { _ in
          MoveKeyframe(0.0)
          LinearKeyframe(1.0, duration: Double(motion.ms) / 1000, timingCurve: motion.timing)
        }
        .transaction(value: value) { $0.animation = nil }
        .onChange(of: value) {
          let now = Double(DispatchTime.now().uptimeNanoseconds) / 1_000_000
          interrupted = !motion.shouldReveal(after: changedAt.map { now - $0 })
          changedAt = now
          if !interrupted { trigger &+= 1 }
        }
    } else {
      content
    }
  }
}

struct DengUiGroup: Codable, Equatable, Sendable {
  let count, columns, min_column: Int
  let motion: DengUiMotion

  var valid: Bool {
    count > 0 && (1...12).contains(columns) && (120...2048).contains(min_column)
      && (0...1000).contains(motion.ms) && (-128...128).contains(motion.rise)
      && (50...150).contains(motion.scale)
  }
}

struct DengUiSectionGroup: Identifiable {
  let id: String
  let sections: ArraySlice<DengUiSection>
  let columns: Int
  let motion: DengUiMotion?
}

extension Color {
  init(rgb: Int) {
    self.init(.sRGB, red: Double(rgb >> 16 & 255) / 255,
              green: Double(rgb >> 8 & 255) / 255, blue: Double(rgb & 255) / 255)
  }
}

// DengUiNavigation is generated in DengSemanticProtocol.generated.swift.
extension DengUiNavigation {
  var validPlacement: Bool {
    switch style {
    case nil: return railWidth == 0 || (208...320).contains(railWidth)
    case "sidebar": return (208...320).contains(railWidth)
    case "rail": return (80...128).contains(railWidth)
    case "tabs", "top", "bottom", "menu": return railWidth == 0
    default: return false
    }
  }
}

struct DengUiDestinations {
  let spec: DengUiNavigation
  let title: DengUiText
  let buttons: [DengUiButton]
  let section: DengUiSection
  var rail: Bool { spec.railWidth > 0 }
  var top: Bool { spec.style == "top" || spec.style == "tabs" || spec.style == "menu" }
}

// DengUiLabels is generated in DengSemanticProtocol.generated.swift.

private struct DengButtonPaletteKey: EnvironmentKey {
  static let defaultValue: DengUiPalette? = nil
}

private struct DengLabelsKey: EnvironmentKey {
  static let defaultValue: DengUiLabels? = nil
}

private struct DengSlotsKey: EnvironmentKey {
  static let defaultValue: DengSlotStore? = nil
}

@MainActor
final class DengResolveBox {
  let resolve: (String, [String: String]) -> String
  init(_ resolve: @escaping (String, [String: String]) -> String) { self.resolve = resolve }
}

private struct DengResolveTextKey: EnvironmentKey {
  static let defaultValue: DengResolveBox? = nil
}

@MainActor
final class DengFocusRelay: ObservableObject {
  static let noopRequests = PassthroughSubject<DengUiFocus, Never>()
  let requests = PassthroughSubject<DengUiFocus, Never>()
  private(set) var latest: DengUiFocus? = nil
  private var consumed: DengUiFocus? = nil
  @Published private(set) var focusedInputs: Set<String> = []

  var isAnyInputFocused: Bool { !focusedInputs.isEmpty }

  func request(_ focus: DengUiFocus?) {
    guard let focus, focus != latest else { return }
    latest = focus
    requests.send(focus)
  }

  func consumeIfMatching(_ id: String) -> Bool {
    guard let latest, latest.id == id, consumed != latest else { return false }
    consumed = latest
    return true
  }

  func markConsumed(_ focus: DengUiFocus) {
    consumed = focus
  }

  func setFocused(_ id: String, _ isFocused: Bool) {
    if isFocused {
      focusedInputs.insert(id)
    } else {
      focusedInputs.remove(id)
    }
  }
}

private struct DengFocusRelayKey: EnvironmentKey {
  static let defaultValue: DengFocusRelay? = nil
}

extension EnvironmentValues {
  var dengButtonPalette: DengUiPalette? {
    get { self[DengButtonPaletteKey.self] }
    set { self[DengButtonPaletteKey.self] = newValue }
  }

  var dengLabels: DengUiLabels? {
    get { self[DengLabelsKey.self] }
    set { self[DengLabelsKey.self] = newValue }
  }

  var dengResolveText: DengResolveBox? {
    get { self[DengResolveTextKey.self] }
    set { self[DengResolveTextKey.self] = newValue }
  }

  var dengFocusRelay: DengFocusRelay? {
    get { self[DengFocusRelayKey.self] }
    set { self[DengFocusRelayKey.self] = newValue }
  }
}

extension EnvironmentValues {
  var dengSlots: DengSlotStore? {
    get { self[DengSlotsKey.self] }
    set { self[DengSlotsKey.self] = newValue }
  }

  var dengCustomSlot: DengCustomSlotBox? {
    get { self[DengCustomSlotKey.self] }
    set { self[DengCustomSlotKey.self] = newValue }
  }

  var dengShaderEffect: DengShaderEffectBox? {
    get { self[DengShaderEffectKey.self] }
    set { self[DengShaderEffectKey.self] = newValue }
  }
}

public extension View {
  func dengShaderEffect(_ render: @escaping @MainActor (DengShaderEffect, AnyView) -> AnyView?) -> some View {
    environment(\.dengShaderEffect, DengShaderEffectBox(render))
  }
}

@MainActor
@Observable
final class DengSlotCell {
  var title: DengUiText?
  var subtitle: DengUiText?
  var hasSubtitle = false
  var valueText: DengUiText?
  var hasValueText = false
  var numberValue: Double?
  var labelText: DengUiText?
  var hasLabelText = false
  var stringValue: String?
  var boolValue: Bool?
  var progressCompleted: Int32?
  var hasProgressCompleted = false
  var progressLabel: DengUiText?
  var errorText: DengUiText?
  var hasErrorText = false
  var choiceValue: String?
  var hasChoiceValue = false

  func setTitle(_ v: DengUiText?) { if title != v { title = v } }
  func setSubtitle(_ v: DengUiText?) {
    if !hasSubtitle || subtitle != v {
      hasSubtitle = true
      subtitle = v
    }
  }
  func setValueText(_ v: DengUiText?) {
    if !hasValueText || valueText != v {
      hasValueText = true
      valueText = v
    }
  }
  func setNumberValue(_ v: Double?) { if numberValue != v { numberValue = v } }
  func setLabelText(_ v: DengUiText?) {
    if !hasLabelText || labelText != v {
      hasLabelText = true
      labelText = v
    }
  }
  func setStringValue(_ v: String?) { if stringValue != v { stringValue = v } }
  func setBoolValue(_ v: Bool?) { if boolValue != v { boolValue = v } }
  func setProgressCompleted(_ v: Int32?) {
    if !hasProgressCompleted || progressCompleted != v {
      hasProgressCompleted = true
      progressCompleted = v
    }
  }
  func setProgressLabel(_ v: DengUiText?) { if progressLabel != v { progressLabel = v } }
  func setErrorText(_ v: DengUiText?) {
    if !hasErrorText || errorText != v {
      hasErrorText = true
      errorText = v
    }
  }
  func setChoiceValue(_ v: String?) {
    if !hasChoiceValue || choiceValue != v {
      hasChoiceValue = true
      choiceValue = v
    }
  }

  func reset() {
    setTitle(nil)
    hasSubtitle = false
    subtitle = nil
    hasValueText = false
    valueText = nil
    setNumberValue(nil)
    hasLabelText = false
    labelText = nil
    setStringValue(nil)
    setBoolValue(nil)
    hasProgressCompleted = false
    progressCompleted = nil
    setProgressLabel(nil)
    hasErrorText = false
    errorText = nil
    hasChoiceValue = false
    choiceValue = nil
  }
}

@MainActor
@Observable
final class DengTransientSlots {
  var hasSynced = false
  var selectedRow: String?
  var toast: DengUiToast?
  var focus: DengUiFocus?
  var scrollTo: DengUiScrollTarget?

  func setSelectedRow(_ v: String?) {
    if !hasSynced || selectedRow != v {
      hasSynced = true
      selectedRow = v
    }
  }

  func setToast(_ v: DengUiToast?) {
    if !hasSynced || toast != v {
      hasSynced = true
      toast = v
    }
  }

  func setFocus(_ v: DengUiFocus?) {
    if !hasSynced || focus != v {
      hasSynced = true
      focus = v
    }
  }

  func setScrollTo(_ v: DengUiScrollTarget?) {
    if !hasSynced || scrollTo != v {
      hasSynced = true
      scrollTo = v
    }
  }

  func sync(from screen: DengUiScreen) {
    setSelectedRow(screen.selectedRow)
    setToast(screen.toast)
    setFocus(screen.focus)
    setScrollTo(screen.scrollTo)
  }

  func reset() {
    hasSynced = false
    selectedRow = nil
    toast = nil
    focus = nil
    scrollTo = nil
  }
}

@MainActor
final class DengSlotStore {
  let titleCell = DengSlotCell()
  let transient = DengTransientSlots()
  private var cells: [String: DengSlotCell] = [:]

  func cell(for id: String) -> DengSlotCell {
    if let existing = cells[id] { return existing }
    let created = DengSlotCell()
    cells[id] = created
    return created
  }

  func reset() {
    titleCell.reset()
    transient.reset()
    for cell in cells.values { cell.reset() }
  }

  func sync(from screen: DengUiScreen) {
    titleCell.setTitle(screen.title)
    transient.sync(from: screen)
    func syncSections(_ sections: [DengUiSection]) {
      for section in sections {
        for item in section.items {
          switch item {
          case .row(let id, let title, let subtitle, let value, _, _, _, _, _, _, _):
            let c = cell(for: id)
            c.setTitle(title)
            c.setSubtitle(subtitle)
            c.setValueText(value)
          case .slider(let id, _, let value, _, _, _, let label, _):
            let c = cell(for: id)
            c.setNumberValue(value)
            c.setLabelText(label)
          case .textField(let id, _, let value, _, _, _, _, _, _, _, _, let error):
            let c = cell(for: id)
            c.setStringValue(value)
            c.setErrorText(error)
          case .searchPicker(let id, _, let selected, _, _, _, _):
            cell(for: id).setChoiceValue(selected)
          case .datePicker(let id, _, let value, _, _, _, _):
            cell(for: id).setStringValue(value)
          case .toggle(let id, _, _, let checked, _):
            cell(for: id).setBoolValue(checked)
          case .progress(let id, _, let label, let completed, _):
            let c = cell(for: id)
            c.setProgressCompleted(completed)
            c.setProgressLabel(label)
          default:
            break
          }
        }
      }
    }
    syncSections(screen.sections)
    for sheet in screen.sheets {
      syncSections(sheet.sections)
    }
  }

  func applyPatch(_ values: [String: JSONValue]) {
    for (key, raw) in values {
      if key == "$title" {
        if let t = DengUiScreen.decodeCompactText(raw) { titleCell.setTitle(t) }
        continue
      }
      if key == "$selected_row" {
        if raw == .null {
          transient.setSelectedRow(nil)
        } else if case .string(let s) = raw {
          transient.setSelectedRow(s)
        }
        continue
      }
      if key == "$toast" {
        if raw == .null {
          transient.setToast(nil)
        } else if let decoded = DengUiScreen.decodeValue(DengUiToast.self, from: raw) {
          transient.setToast(decoded)
        }
        continue
      }
      if key == "$focus" {
        if raw == .null {
          transient.setFocus(nil)
        } else if let decoded = DengUiScreen.decodeValue(DengUiFocus.self, from: raw) {
          transient.setFocus(decoded)
        }
        continue
      }
      if key == "$scroll_to" {
        if raw == .null {
          transient.setScrollTo(nil)
        } else if let decoded = DengUiScreen.decodeValue(DengUiScrollTarget.self, from: raw) {
          transient.setScrollTo(decoded)
        }
        continue
      }
      if key.hasSuffix(".$subtitle") {
        let id = String(key.dropLast(".$subtitle".count))
        if let opt = DengUiScreen.decodeCompactOptText(raw) { cell(for: id).setSubtitle(opt) }
        continue
      }
      if key.hasSuffix(".$value") {
        let id = String(key.dropLast(".$value".count))
        if let opt = DengUiScreen.decodeCompactOptText(raw) { cell(for: id).setValueText(opt) }
        continue
      }
      if key.hasSuffix(".$label") {
        let id = String(key.dropLast(".$label".count))
        if let opt = DengUiScreen.decodeCompactOptText(raw) { cell(for: id).setLabelText(opt) }
        continue
      }
      if key.hasSuffix(".$error") {
        let id = String(key.dropLast(".$error".count))
        if let opt = DengUiScreen.decodeCompactOptText(raw) { cell(for: id).setErrorText(opt) }
        continue
      }
      let c = cell(for: key)
      switch raw {
      case .null:
        c.setChoiceValue(nil)
      case .bool(let b):
        c.setBoolValue(b)
      case .number(let n):
        c.setNumberValue(n)
      case .string(let s):
        c.setStringValue(s)
        c.setChoiceValue(s)
        c.setTitle(.literal(s))
      case .object(let obj):
        if obj["completed"] != nil || obj["label"] != nil {
          if let completedRaw = obj["completed"] {
            if case .number(let n) = completedRaw {
              c.setProgressCompleted(Int32(n))
            } else if completedRaw == .null {
              c.setProgressCompleted(nil)
            }
          }
          if let labelRaw = obj["label"], let lbl = DengUiScreen.decodeCompactText(labelRaw) {
            c.setProgressLabel(lbl)
          }
        } else if let text = DengUiScreen.decodeCompactText(raw) {
          c.setTitle(text)
        }
      default:
        break
      }
    }
  }

  func applyBinaryPatch(_ patch: DengBinaryValuesPatch) {
    for op in patch.ops {
      switch op {
      case .screenTitle(let t): titleCell.setTitle(t)
      case .selectedRow(let sr): transient.setSelectedRow(sr)
      case .toast(let t): transient.setToast(t)
      case .focus(let f): transient.setFocus(f)
      case .scrollTo(let st): transient.setScrollTo(st)
      case .slotTitle(let id, let t): cell(for: id).setTitle(t)
      case .slotSubtitle(let id, let s): cell(for: id).setSubtitle(s)
      case .slotValueText(let id, let v): cell(for: id).setValueText(v)
      case .slotNumber(let id, let n): cell(for: id).setNumberValue(n)
      case .slotLabelText(let id, let l): cell(for: id).setLabelText(l)
      case .slotString(let id, let s): cell(for: id).setStringValue(s)
      case .slotErrorText(let id, let e): cell(for: id).setErrorText(e)
      case .slotChoice(let id, let c): cell(for: id).setChoiceValue(c)
      case .slotBool(let id, let b): cell(for: id).setBoolValue(b)
      case .slotProgress(let id, let completed, let label):
        let c = cell(for: id)
        c.setProgressCompleted(completed)
        c.setProgressLabel(label)
      case .listOps:
        break
      }
    }
  }
}

@MainActor
final class DengScreenBox: ObservableObject {
  @Published private(set) var screen: DengUiScreen
  private(set) var currentScreen: DengUiScreen
  let slots = DengSlotStore()
  private let decoder = JSONDecoder()
  private let encoder = JSONEncoder()

  init(initial: DengUiScreen = .empty) {
    self.screen = initial
    self.currentScreen = initial
    if !initial.id.isEmpty {
      slots.sync(from: initial)
    }
  }

  func apply(rawSlice: JSONValue) {
    if rawSlice == .null {
      slots.reset()
      currentScreen = .empty
      if screen != .empty { screen = .empty }
      return
    }
    if case .object(let obj) = rawSlice,
       obj.count == 1,
       case .object(let values)? = obj["$values"],
       !currentScreen.id.isEmpty {
      currentScreen = currentScreen.applyingValuesPatch(values)
      if values["$lists"] != nil {
        slots.sync(from: currentScreen)
        if screen != currentScreen {
          screen = currentScreen
        }
      } else {
        slots.applyPatch(values)
      }
      return
    }
    guard let data = try? encoder.encode(rawSlice),
          let decoded = try? decoder.decode(DengUiScreen.self, from: data) else {
      return
    }
    apply(decoded: decoded)
  }

  /// Fast path for full screen updates decoded directly from the incoming bridge
  /// step bytes without re-encoding an intermediate JSONValue.
  func apply(decoded: DengUiScreen) {
    slots.sync(from: decoded)
    currentScreen = decoded
    if screen != decoded {
      screen = decoded
    }
  }

  /// Zero-JSON fast path for `DGW2` binary `$values` + `$lists` patches.
  func apply(binaryPatch: DengBinaryValuesPatch) {
    guard !currentScreen.id.isEmpty else { return }
    currentScreen = currentScreen.applyingBinaryPatch(binaryPatch)
    if binaryPatch.hasListOps {
      slots.sync(from: currentScreen)
      if screen != currentScreen {
        screen = currentScreen
      }
    } else {
      slots.applyBinaryPatch(binaryPatch)
    }
  }
}

@MainActor
final class DengSliderThrottle {
  private let intervalSeconds: TimeInterval
  private let now: () -> TimeInterval
  private let onSend: (Double) -> Void
  private var hasSent = false
  private var sentValue: Double = 0
  private var latestValue: Double = 0
  private var lastSentAt: TimeInterval = 0
  private var pendingTask: Task<Void, Never>?

  init(
    intervalSeconds: TimeInterval = 0.032,
    now: @escaping () -> TimeInterval = { ProcessInfo.processInfo.systemUptime },
    onSend: @escaping (Double) -> Void
  ) {
    self.intervalSeconds = intervalSeconds
    self.now = now
    self.onSend = onSend
  }

  deinit {
    pendingTask?.cancel()
  }

  func onInput(_ value: Double) {
    latestValue = value
    let elapsed = now() - lastSentAt
    if !hasSent || elapsed >= intervalSeconds {
      pendingTask?.cancel()
      pendingTask = nil
      if !hasSent || value != sentValue {
        deliver(value)
      }
    } else if pendingTask == nil {
      let delayNs = UInt64(max(0, intervalSeconds - elapsed) * 1_000_000_000)
      pendingTask = Task { @MainActor [weak self] in
        try? await Task.sleep(nanoseconds: delayNs)
        guard let self, !Task.isCancelled else { return }
        self.pendingTask = nil
        if !self.hasSent || self.latestValue != self.sentValue {
          self.deliver(self.latestValue)
        }
      }
    }
  }

  func flush(_ value: Double? = nil) {
    pendingTask?.cancel()
    pendingTask = nil
    let next = value ?? latestValue
    latestValue = next
    if !hasSent || next != sentValue {
      deliver(next)
    }
  }

  func syncExternal(_ value: Double) {
    pendingTask?.cancel()
    pendingTask = nil
    latestValue = value
    sentValue = value
    hasSent = false
  }

  private func deliver(_ value: Double) {
    sentValue = value
    latestValue = value
    hasSent = true
    lastSentAt = now()
    onSend(value)
  }
}

private struct DengNodeTextLeaf: View {
  let slotId: String
  let fallback: DengUiText
  let resolve: (String, [String: String]) -> String
  let typography: DengNode.Typography
  let color: Color?
  let gradient: AnyShapeStyle?
  let scale: CGFloat
  @Environment(\.dengSlots) private var slots
  @Environment(\.dengResolveText) private var envResolve

  var body: some View {
    let active = slots?.cell(for: slotId).title ?? fallback
    let resolver = envResolve?.resolve ?? resolve
    let size = CGFloat(typography.size) * scale
    let weights: [Font.Weight] = [.ultraLight, .thin, .light, .regular, .medium, .semibold, .bold, .heavy, .black]
    let baseText = Text(verbatim: active.resolve(resolver))
      .font(.system(size: size, weight: weights[(typography.weight + 50) / 100 - 1]))
      .tracking(typography.tracking * scale)
      .lineSpacing(max(0, size * (typography.line_height - 1.2)))
      .accessibilityAddTraits(typography.heading == 0 ? [] : .isHeader)
    if let gradient {
      baseText.foregroundStyle(gradient)
    } else {
      baseText.foregroundColor(color)
    }
  }
}

extension DengUiItem {
  var rowTitleFallback: DengUiText {
    if case .row(_, let title, _, _, _, _, _, _, _, _, _) = self { return title }
    return .literal("")
  }
}

struct DengUiScreen: Codable, Equatable, Sendable, Identifiable {
  let id: String
  let title: DengUiText
  let titleMode: DengUiTitleMode
  let sections: [DengUiSection]
  let sheets: [DengUiSheet]
  var style: DengUiStyle? = nil
  var layout: [DengUiGroup]? = nil
  var sheetRows: [String: String]? = nil
  var rowSource: String? = nil
  var selectedRow: String? = nil
  var presentation: DengUiPresentation? = nil
  var navigation: DengUiNavigation? = nil
  var floatingBars: DengUiFloatingBars? = nil
  var route: DengRoutePath? = nil
  var allowsExit: Bool? = nil
  var motionTheme: DengMotionTheme? = nil
  var labels: DengUiLabels? = nil
  var refresh: DengUiRefresh? = nil
  var toast: DengUiToast? = nil
  var search: DengUiSearch? = nil
  var focus: DengUiFocus? = nil
  var scrollTo: DengUiScrollTarget? = nil
  var shortcuts: [DengUiShortcut] = []
  var navStack: DengUiNavStack? = nil
  var popover: DengUiPopover? = nil

  private enum CodingKeys: String, CodingKey {
    case id, title, sections, sheets, style, layout, presentation, navigation, route, labels, refresh, toast
    case search, focus, shortcuts, popover
    case navStack = "nav_stack"
    case scrollTo = "scroll_to"
    case floatingBars = "floating_bars"
    case allowsExit = "allows_exit"
    case motionTheme = "motion_theme"
    case sheetRows = "sheet_rows"
    case rowSource = "row_source"
    case selectedRow = "selected_row"
    case titleMode = "title_mode"
  }

  init(
    id: String,
    title: DengUiText,
    titleMode: DengUiTitleMode,
    sections: [DengUiSection],
    sheets: [DengUiSheet],
    style: DengUiStyle? = nil,
    layout: [DengUiGroup]? = nil,
    sheetRows: [String: String]? = nil,
    rowSource: String? = nil,
    selectedRow: String? = nil,
    presentation: DengUiPresentation? = nil,
    navigation: DengUiNavigation? = nil,
    floatingBars: DengUiFloatingBars? = nil,
    route: DengRoutePath? = nil,
    allowsExit: Bool? = nil,
    motionTheme: DengMotionTheme? = nil,
    labels: DengUiLabels? = nil,
    refresh: DengUiRefresh? = nil,
    toast: DengUiToast? = nil,
    search: DengUiSearch? = nil,
    focus: DengUiFocus? = nil,
    scrollTo: DengUiScrollTarget? = nil,
    shortcuts: [DengUiShortcut] = [],
    navStack: DengUiNavStack? = nil,
    popover: DengUiPopover? = nil
  ) {
    self.id = id
    self.title = title
    self.titleMode = titleMode
    self.sections = sections
    self.sheets = sheets
    self.style = style
    self.layout = layout
    self.sheetRows = sheetRows
    self.rowSource = rowSource
    self.selectedRow = selectedRow
    self.presentation = presentation
    self.navigation = navigation
    self.floatingBars = floatingBars
    self.route = route
    self.allowsExit = allowsExit
    self.motionTheme = motionTheme
    self.labels = labels
    self.refresh = refresh
    self.toast = toast
    self.search = search
    self.focus = focus
    self.scrollTo = scrollTo
    self.shortcuts = shortcuts
    self.navStack = navStack
    self.popover = popover
  }

  init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    id = try c.decode(String.self, forKey: .id)
    title = try c.decode(DengUiText.self, forKey: .title)
    titleMode = try c.decodeIfPresent(DengUiTitleMode.self, forKey: .titleMode) ?? .large
    sections = try c.decode([DengUiSection].self, forKey: .sections)
    sheets = try c.decodeIfPresent([DengUiSheet].self, forKey: .sheets) ?? []
    style = try c.decodeIfPresent(DengUiStyle.self, forKey: .style)
    layout = try c.decodeIfPresent([DengUiGroup].self, forKey: .layout)
    sheetRows = try c.decodeIfPresent([String: String].self, forKey: .sheetRows)
    rowSource = try c.decodeIfPresent(String.self, forKey: .rowSource)
    selectedRow = try c.decodeIfPresent(String.self, forKey: .selectedRow)
    presentation = try c.decodeIfPresent(DengUiPresentation.self, forKey: .presentation)
    navigation = try c.decodeIfPresent(DengUiNavigation.self, forKey: .navigation)
    floatingBars = try c.decodeIfPresent(DengUiFloatingBars.self, forKey: .floatingBars)
    route = try c.decodeIfPresent(DengRoutePath.self, forKey: .route)
    allowsExit = try c.decodeIfPresent(Bool.self, forKey: .allowsExit)
    motionTheme = try c.decodeIfPresent(DengMotionTheme.self, forKey: .motionTheme)
    labels = try c.decodeIfPresent(DengUiLabels.self, forKey: .labels)
    refresh = try c.decodeIfPresent(DengUiRefresh.self, forKey: .refresh)
    toast = try c.decodeIfPresent(DengUiToast.self, forKey: .toast)
    search = try c.decodeIfPresent(DengUiSearch.self, forKey: .search)
    focus = try c.decodeIfPresent(DengUiFocus.self, forKey: .focus)
    scrollTo = try c.decodeIfPresent(DengUiScrollTarget.self, forKey: .scrollTo)
    let decodedShortcuts = try c.decodeIfPresent([DengUiShortcut].self, forKey: .shortcuts) ?? []
    guard decodedShortcuts.count <= 32,
          Set(decodedShortcuts.map(\.id)).count == decodedShortcuts.count else {
      throw DecodingError.dataCorruptedError(forKey: .shortcuts, in: c, debugDescription: "Invalid page shortcuts")
    }
    shortcuts = decodedShortcuts
    navStack = try c.decodeIfPresent(DengUiNavStack.self, forKey: .navStack)
    popover = try c.decodeIfPresent(DengUiPopover.self, forKey: .popover)
  }

  static let empty = DengUiScreen(
    id: "",
    title: .literal(""),
    titleMode: .large,
    sections: [],
    sheets: []
  )

  static func decodeCompactText(_ raw: JSONValue) -> DengUiText? {
    if case .string(let s) = raw {
      return .literal(s)
    }
    guard let data = try? JSONEncoder().encode(raw) else { return nil }
    return try? JSONDecoder().decode(DengUiText.self, from: data)
  }

  static func decodeCompactOptText(_ raw: JSONValue) -> DengUiText?? {
    if raw == .null { return .some(nil) }
    guard let decoded = decodeCompactText(raw) else { return nil }
    return .some(decoded)
  }

  static func decodeValue<T: Decodable>(_ type: T.Type, from raw: JSONValue) -> T? {
    guard let data = try? JSONEncoder().encode(raw) else { return nil }
    return try? JSONDecoder().decode(type, from: data)
  }

  func applyingValuesPatch(_ values: [String: JSONValue]) -> DengUiScreen {
    let nextTitle: DengUiText = if let rawTitle = values["$title"],
                                   let decoded = Self.decodeCompactText(rawTitle) {
      decoded
    } else {
      title
    }
    let nextSelectedRow: String? = if let rawSelected = values["$selected_row"] {
      if rawSelected == .null { nil }
      else if case .string(let s) = rawSelected { s }
      else { selectedRow }
    } else {
      selectedRow
    }
    let nextToast: DengUiToast? = if let rawToast = values["$toast"] {
      if rawToast == .null { nil }
      else if let decoded = Self.decodeValue(DengUiToast.self, from: rawToast) { decoded }
      else { toast }
    } else {
      toast
    }
    let nextFocus: DengUiFocus? = if let rawFocus = values["$focus"] {
      if rawFocus == .null { nil }
      else if let decoded = Self.decodeValue(DengUiFocus.self, from: rawFocus) { decoded }
      else { focus }
    } else {
      focus
    }
    let nextScrollTo: DengUiScrollTarget? = if let rawScrollTo = values["$scroll_to"] {
      if rawScrollTo == .null { nil }
      else if let decoded = Self.decodeValue(DengUiScrollTarget.self, from: rawScrollTo) { decoded }
      else { scrollTo }
    } else {
      scrollTo
    }
    func patchItems(_ items: [DengUiItem]) -> [DengUiItem] {
      items.map { item in
        switch item {
        case .row(let id, let rowTitle, let subtitle, let value, let icon, let tone, let accessory, let disabled, let action, let actions, let content):
          let patchedTitle = values[id].flatMap { Self.decodeCompactText($0) } ?? rowTitle
          let patchedSubtitle: DengUiText? = values["\(id).$subtitle"].flatMap { Self.decodeCompactOptText($0) } ?? subtitle
          let patchedValue: DengUiText? = values["\(id).$value"].flatMap { Self.decodeCompactOptText($0) } ?? value
          return .row(
            id: id, title: patchedTitle, subtitle: patchedSubtitle, value: patchedValue,
            icon: icon, tone: tone, accessory: accessory, disabled: disabled, action: action, actions: actions, content: content
          )
        case .slider(let id, let sliderTitle, let value, let minVal, let maxVal, let step, let label, let disabled):
          let patchedValue: Double = if case .number(let n)? = values[id] { n } else { value }
          let patchedLabel: DengUiText? = values["\(id).$label"].flatMap { Self.decodeCompactOptText($0) } ?? label
          return .slider(
            id: id, title: sliderTitle, value: patchedValue, min: minVal, max: maxVal, step: step,
            label: patchedLabel, disabled: disabled
          )
        case .textField(let id, let fieldTitle, let value, let placeholder, let disabled, let minLines, let maxLines,
                            let secure, let keyboard, let submitLabel, let onSubmit, let error):
          let patchedValue: String = if case .string(let s)? = values[id] { s } else { value }
          let patchedError: DengUiText? = if let rawErr = values["\(id).$error"],
                                             let decoded = Self.decodeCompactOptText(rawErr) {
            decoded
          } else {
            error
          }
          return .textField(
            id: id, title: fieldTitle, value: patchedValue, placeholder: placeholder,
            disabled: disabled, minLines: minLines, maxLines: maxLines,
            secure: secure, keyboard: keyboard, submitLabel: submitLabel, onSubmit: onSubmit,
            error: patchedError
          )
        case .searchPicker(let id, let pickerTitle, let selected, let options, let placeholder, let clearable, let disabled):
          let patchedSelected: String? = if let rawSel = values[id] {
            if rawSel == .null { nil }
            else if case .string(let s) = rawSel { s }
            else { selected }
          } else {
            selected
          }
          return .searchPicker(
            id: id, title: pickerTitle, selected: patchedSelected, options: options,
            placeholder: placeholder, clearable: clearable, disabled: disabled
          )
        case .datePicker(let id, let pickerTitle, let value, let mode, let minVal, let maxVal, let disabled):
          let patchedValue: String = if case .string(let s)? = values[id] { s } else { value }
          return .datePicker(
            id: id, title: pickerTitle, value: patchedValue, mode: mode,
            min: minVal, max: maxVal, disabled: disabled
          )
        case .toggle(let id, let toggleTitle, let subtitle, let checked, let action):
          let patchedChecked: Bool = if case .bool(let b)? = values[id] { b } else { checked }
          return .toggle(id: id, title: toggleTitle, subtitle: subtitle, checked: patchedChecked, action: action)
        case .progress(let id, let progTitle, let label, let completed, let total):
          guard case .object(let obj)? = values[id] else { return item }
          let patchedCompleted: Int32? = if let c = obj["completed"] {
            if case .number(let n) = c { Int32(n) } else if c == .null { nil } else { completed }
          } else {
            completed
          }
          let patchedLabel: DengUiText = obj["label"].flatMap { Self.decodeCompactText($0) } ?? label
          return .progress(id: id, title: progTitle, label: patchedLabel, completed: patchedCompleted, total: total)
        default:
          return item
        }
      }
    }
    func applyListOps(_ items: [DengUiItem], ops: [JSONValue]) -> [DengUiItem] {
      var out = items
      for rawOp in ops {
        guard case .object(let opObj) = rawOp,
              case .string(let op)? = opObj["op"] else { continue }
        switch op {
        case "remove":
          guard case .string(let targetId)? = opObj["id"],
                let idx = out.firstIndex(where: { $0.itemKey == targetId }) else { continue }
          out.remove(at: idx)
        case "move":
          guard case .string(let targetId)? = opObj["id"],
                case .number(let rawIdx)? = opObj["index"],
                rawIdx.isFinite, rawIdx.rounded(.towardZero) == rawIdx,
                let oldIdx = out.firstIndex(where: { $0.itemKey == targetId }) else { continue }
          let newIdx = Int(rawIdx)
          guard newIdx >= 0 && newIdx < out.count else { continue }
          let moved = out.remove(at: oldIdx)
          out.insert(moved, at: newIdx)
        case "insert":
          guard case .number(let rawIdx)? = opObj["index"],
                rawIdx.isFinite, rawIdx.rounded(.towardZero) == rawIdx,
                let rawItem = opObj["item"],
                let decoded = Self.decodeValue(DengUiItem.self, from: rawItem),
                let newId = decoded.itemKey,
                !out.contains(where: { $0.itemKey == newId }) else { continue }
          let idx = Int(rawIdx)
          guard idx >= 0 && idx <= out.count else { continue }
          out.insert(decoded, at: idx)
        default:
          break
        }
      }
      return out
    }
    let listEntries: [JSONValue]? = {
      if case .array(let arr)? = values["$lists"] { return arr }
      return nil
    }()
    func findListOps(sheetID: String?, sectionID: String) -> [JSONValue]? {
      guard let listEntries else { return nil }
      for rawEntry in listEntries {
        guard case .object(let e) = rawEntry,
              case .string(let targetSec)? = e["section"], targetSec == sectionID,
              case .array(let ops)? = e["ops"] else { continue }
        let targetSheet: String? = {
          if case .string(let s)? = e["sheet"], !s.isEmpty { return s }
          return nil
        }()
        if targetSheet == sheetID { return ops }
      }
      return nil
    }
    let nextSections = sections.map { sec -> DengUiSection in
      let baseItems = findListOps(sheetID: nil, sectionID: sec.id).map { applyListOps(sec.items, ops: $0) } ?? sec.items
      return DengUiSection(id: sec.id, header: sec.header, footer: sec.footer, items: patchItems(baseItems),
                           stickyHeader: sec.stickyHeader, reorderable: sec.reorderable, grid: sec.grid, composition: sec.composition)
    }
    let nextSheets = sheets.map { sheet in
      DengUiSheet(
        id: sheet.id,
        title: sheet.title,
        sections: sheet.sections.map { sec -> DengUiSection in
          let baseItems = findListOps(sheetID: sheet.id, sectionID: sec.id).map { applyListOps(sec.items, ops: $0) } ?? sec.items
          return DengUiSection(id: sec.id, header: sec.header, footer: sec.footer, items: patchItems(baseItems),
                               stickyHeader: sec.stickyHeader, reorderable: sec.reorderable, grid: sec.grid, composition: sec.composition)
        }
      )
    }
    return DengUiScreen(
      id: id, title: nextTitle, titleMode: titleMode, sections: nextSections, sheets: nextSheets,
      style: style, layout: layout, sheetRows: sheetRows, rowSource: rowSource, selectedRow: nextSelectedRow,
      presentation: presentation, navigation: navigation, floatingBars: floatingBars, route: route, allowsExit: allowsExit,
      motionTheme: motionTheme, labels: labels, refresh: refresh, toast: nextToast,
      search: search, focus: nextFocus, scrollTo: nextScrollTo, shortcuts: shortcuts,
      navStack: navStack, popover: popover
    )
  }

  func applyingBinaryPatch(_ patch: DengBinaryValuesPatch) -> DengUiScreen {
    var nextTitle = title
    var nextSelectedRow = selectedRow
    var nextToast = toast
    var nextFocus = focus
    var nextScrollTo = scrollTo
    var listPatches: [DengBinaryListSectionPatch] = []
    var titles: [String: DengUiText] = [:]
    var subtitles: [String: DengUiText?] = [:]
    var valueTexts: [String: DengUiText?] = [:]
    var numbers: [String: Double] = [:]
    var labelsMap: [String: DengUiText?] = [:]
    var stringsMap: [String: String] = [:]
    var errorsMap: [String: DengUiText?] = [:]
    var choicesMap: [String: String?] = [:]
    var boolsMap: [String: Bool] = [:]
    var progressMap: [String: (Int32?, DengUiText)] = [:]

    for op in patch.ops {
      switch op {
      case .screenTitle(let t): nextTitle = t
      case .selectedRow(let sr): nextSelectedRow = sr
      case .toast(let t): nextToast = t
      case .focus(let f): nextFocus = f
      case .scrollTo(let st): nextScrollTo = st
      case .slotTitle(let id, let t): titles[id] = t
      case .slotSubtitle(let id, let s): subtitles[id] = s
      case .slotValueText(let id, let v): valueTexts[id] = v
      case .slotNumber(let id, let n): numbers[id] = n
      case .slotLabelText(let id, let l): labelsMap[id] = l
      case .slotString(let id, let s): stringsMap[id] = s
      case .slotErrorText(let id, let e): errorsMap[id] = e
      case .slotChoice(let id, let c): choicesMap[id] = c
      case .slotBool(let id, let b): boolsMap[id] = b
      case .slotProgress(let id, let completed, let lbl): progressMap[id] = (completed, lbl)
      case .listOps(let lp): listPatches.append(lp)
      }
    }

    func applyListOps(_ items: [DengUiItem], ops: [DengBinaryListOp]) -> [DengUiItem] {
      var out = items
      for lop in ops {
        switch lop {
        case .remove(let targetId):
          if let idx = out.firstIndex(where: { $0.itemKey == targetId }) { out.remove(at: idx) }
        case .move(let targetId, let newIdx):
          if let oldIdx = out.firstIndex(where: { $0.itemKey == targetId }), newIdx >= 0 && newIdx < out.count {
            let moved = out.remove(at: oldIdx)
            out.insert(moved, at: newIdx)
          }
        case .insert(let idx, let item):
          if let newId = item.itemKey, idx >= 0 && idx <= out.count, !out.contains(where: { $0.itemKey == newId }) {
            out.insert(item, at: idx)
          }
        }
      }
      return out
    }

    let hasLeafEdits = !titles.isEmpty || !subtitles.isEmpty || !valueTexts.isEmpty || !numbers.isEmpty ||
      !labelsMap.isEmpty || !stringsMap.isEmpty || !errorsMap.isEmpty || !choicesMap.isEmpty ||
      !boolsMap.isEmpty || !progressMap.isEmpty

    func patchItems(_ items: [DengUiItem]) -> [DengUiItem] {
      guard hasLeafEdits else { return items }
      return items.map { item in
        switch item {
        case .row(let id, let rowTitle, let subtitle, let value, let icon, let tone, let accessory, let disabled, let action, let actions, let content):
          let t = titles[id] ?? rowTitle
          let sub = subtitles[id] ?? subtitle
          let val = valueTexts[id] ?? value
          return .row(id: id, title: t, subtitle: sub, value: val, icon: icon, tone: tone, accessory: accessory, disabled: disabled, action: action, actions: actions, content: content)
        case .slider(let id, let stitle, let value, let minV, let maxV, let step, let label, let disabled):
          let n = numbers[id] ?? value
          let lbl = labelsMap[id] ?? label
          return .slider(id: id, title: stitle, value: n, min: minV, max: maxV, step: step, label: lbl, disabled: disabled)
        case .textField(let id, let ftitle, let value, let placeholder, let disabled, let minLines, let maxLines, let secure, let keyboard, let submitLabel, let onSubmit, let error):
          let v = stringsMap[id] ?? value
          let e = errorsMap[id] ?? error
          return .textField(id: id, title: ftitle, value: v, placeholder: placeholder, disabled: disabled, minLines: minLines, maxLines: maxLines, secure: secure, keyboard: keyboard, submitLabel: submitLabel, onSubmit: onSubmit, error: e)
        case .searchPicker(let id, let ptitle, let selected, let options, let placeholder, let clearable, let disabled):
          let sel = choicesMap[id] ?? selected
          return .searchPicker(id: id, title: ptitle, selected: sel, options: options, placeholder: placeholder, clearable: clearable, disabled: disabled)
        case .datePicker(let id, let ptitle, let value, let mode, let minV, let maxV, let disabled):
          let v = stringsMap[id] ?? value
          return .datePicker(id: id, title: ptitle, value: v, mode: mode, min: minV, max: maxV, disabled: disabled)
        case .toggle(let id, let ttitle, let subtitle, let checked, let action):
          let b = boolsMap[id] ?? checked
          return .toggle(id: id, title: ttitle, subtitle: subtitle, checked: b, action: action)
        case .progress(let id, let ptitle, _, _, let total):
          guard let (c, l) = progressMap[id] else { return item }
          return .progress(id: id, title: ptitle, label: l, completed: c, total: total)
        default:
          return item
        }
      }
    }

    let nextSections = sections.map { sec -> DengUiSection in
      let lp = listPatches.first { $0.sheetID == nil && $0.sectionID == sec.id }
      let baseItems = lp.map { applyListOps(sec.items, ops: $0.ops) } ?? sec.items
      return DengUiSection(id: sec.id, header: sec.header, footer: sec.footer, items: patchItems(baseItems),
                           stickyHeader: sec.stickyHeader, reorderable: sec.reorderable, grid: sec.grid, composition: sec.composition)
    }
    let nextSheets = sheets.map { sheet in
      DengUiSheet(id: sheet.id, title: sheet.title, sections: sheet.sections.map { sec -> DengUiSection in
        let lp = listPatches.first { $0.sheetID == sheet.id && $0.sectionID == sec.id }
        let baseItems = lp.map { applyListOps(sec.items, ops: $0.ops) } ?? sec.items
        return DengUiSection(id: sec.id, header: sec.header, footer: sec.footer, items: patchItems(baseItems),
                             stickyHeader: sec.stickyHeader, reorderable: sec.reorderable, grid: sec.grid, composition: sec.composition)
      })
    }
    return DengUiScreen(
      id: id, title: nextTitle, titleMode: titleMode, sections: nextSections, sheets: nextSheets,
      style: style, layout: layout, sheetRows: sheetRows, rowSource: rowSource, selectedRow: nextSelectedRow,
      presentation: presentation, navigation: navigation, floatingBars: floatingBars, route: route, allowsExit: allowsExit,
      motionTheme: motionTheme, labels: labels, refresh: refresh, toast: nextToast,
      search: search, focus: nextFocus, scrollTo: nextScrollTo, shortcuts: shortcuts,
      navStack: navStack, popover: popover
    )
  }

  var requestedSheet: String? {
    guard let p = presentation, !p.id.isEmpty, sheets.contains(where: { $0.id == p.id }),
          case .object(let payload) = p.onDismiss, payload.count == 1, payload["event"] != nil
    else { return nil }
    return p.id
  }

  var inlineDetail: String? {
    style != nil && presentation?.split == true ? requestedSheet : nil
  }

  func dismissalEvent(for id: String) -> String? {
    guard id == requestedSheet, let p = presentation,
          let data = try? JSONEncoder().encode(p.onDismiss) else { return nil }
    return String(data: data, encoding: .utf8)
  }

  // Adopt the first group only if it is a complete navigation section.
  // Otherwise keep rendering the original controls, once, as normal cards.
  var destinations: DengUiDestinations? {
    guard let nav = navigation, style != nil, let group = layout?.first,
          group.count == 1, group.columns == 1, group.valid,
          let section = sections.first, nav.section == section.id, let title = section.header,
          section.footer == nil, section.items.count >= 2,
          nav.validPlacement,
          (nav.destinations == nil) == (section.composition == nil) else { return nil }
    let expected = nav.destinations.map { Set($0) }
    if let expected {
      guard expected.count >= 2, expected.count == nav.destinations?.count,
            section.checkedComposition != nil else { return nil }
    }
    var buttons = [DengUiButton]()
    var ids = Set<String>()
    for item in section.items {
      if let expected {
        guard case .button(let button) = item, expected.contains(button.id) else { continue }
      }
      guard case .button(let b) = item, !b.id.isEmpty, ids.insert(b.id).inserted,
            b.role != .destructive else { return nil }
      buttons.append(b)
    }
    guard buttons.contains(where: { $0.id == nav.selected && !$0.disabled }) else { return nil }
    if let expected, ids != expected { return nil }
    return DengUiDestinations(spec: nav, title: title, buttons: buttons, section: section)
  }

  func groups(width: CGFloat, scale: CGFloat, reduceMotion: Bool) -> [DengUiSectionGroup] {
    guard let style, !sections.isEmpty else { return [] }
    let first = (destinations == nil ? 0 : 1) + (barPlacement?.toolbar == nil ? 0 : 1)
    guard sections.count > first else { return [] }
    let animated = !reduceMotion && style.motion_ms > 0
    func fallback() -> [DengUiSectionGroup] {
      let motion = DengUiMotion(ms: style.motion_ms, curve: .EaseOut, fade: true, rise: 0, scale: 100)
      return [DengUiSectionGroup(id: sections[first].id, sections: sections[first...],
        columns: min(sections.count - first, style.columns(width: width, scale: scale)),
        motion: animated ? motion : nil)]
    }
    guard let layout else { return fallback() }
    var groups = [DengUiSectionGroup]()
    var start = first
    for group in layout.dropFirst(first) {
      guard group.valid, group.count <= sections.count - start else { return fallback() }
      let end = start + group.count
      groups.append(DengUiSectionGroup(id: sections[start].id, sections: sections[start..<end],
        columns: style.columns(width: width, scale: scale, group: group),
        motion: animated && group.motion.ms > 0 ? group.motion : nil))
      start = end
    }
    return start == sections.count ? groups : fallback()
  }
}

