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

  var isBlank: Bool {
    switch self {
    case .literal(let value), .key(let value, _):
      return value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
  }

  private enum CodingKeys: String, CodingKey {
    case kind, text, key, args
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
    }
  }

  func resolve(_ resolver: (String, [String: String]) -> String) -> String {
    switch self {
    case .literal(let s): return s
    case .key(let k, let args): return resolver(k, args)
    }
  }
}

enum DengUiTone: String, Codable, Equatable, Sendable {
  case `default`
  case secondary
  case accent
  case destructive
  case positive
  case warning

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
    guard !d.isEmpty, d.count <= 2048 else { return false }
    var hasMove = false
    for scalar in d.unicodeScalars {
      if scalar == "M" || scalar == "m" { hasMove = true }
      switch scalar.value {
      case 0x61...0x7A, 0x41...0x5A, 0x30...0x39, 0x20, 0x2E, 0x2C, 0x2D, 0x2B, 0x09, 0x0A, 0x0D:
        continue
      default:
        return false
      }
    }
    return hasMove
  }

  static func isValidAssetPath(_ path: String) -> Bool {
    guard !path.isEmpty, path.count <= 512,
          !path.hasPrefix("/"), !path.contains(".."), !path.contains("//") else {
      return false
    }
    for scalar in path.unicodeScalars {
      switch scalar.value {
      case 0x61...0x7A, 0x41...0x5A, 0x30...0x39, 0x2E, 0x2F, 0x2D, 0x5F:
        continue
      default:
        return false
      }
    }
    return true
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

enum DengUiTitleMode: String, Codable, Equatable, Sendable {
  case large
  case inline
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

enum DengUiButtonRole: String, Codable, Equatable, Sendable {
  case primary
  case secondary
  case destructive
  case plain
}

enum DengUiPickerStyle: String, Codable, Equatable, Sendable {
  case segmented
  case menu
}

struct DengUiConfirm: Codable, Equatable, Sendable {
  let title: DengUiText
  let body: DengUiText?
  let confirmLabel: DengUiText
  let cancelLabel: DengUiText?
  let destructive: Bool

  private enum CodingKeys: String, CodingKey {
    case title, body, destructive
    case confirmLabel = "confirm_label"
    case cancelLabel = "cancel_label"
  }
}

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

  var look: DengButtonLook? {
    #if os(macOS)
    return appearance?["macos"] ?? appearance?["base"]
    #else
    return appearance?["ios"] ?? appearance?["base"]
    #endif
  }
}

struct DengUiBanner: Codable, Equatable, Sendable {
  let id: String
  let text: DengUiText
  let tone: DengUiTone
  let icon: DengUiIcon?
  let retryAction: DengUiAction?
  let retryLabel: DengUiText?

  private enum CodingKeys: String, CodingKey {
    case id, text, tone, icon
    case retryAction = "retry_action"
    case retryLabel = "retry_label"
  }
}

public enum DengUiDateMode: String, Codable, Equatable, Sendable {
  case date
  case time
  case dateTime = "date_time"
}

enum DengUiKeyboard: String, Codable, Equatable, Sendable {
  case `default`
  case email
  case number
  case decimal
  case phone
  case url
}

enum DengUiSubmitLabel: String, Codable, Equatable, Sendable {
  case `default`
  case done
  case next
  case go
  case search
  case send
}

enum DengUiColumnAlign: String, Codable, Equatable, Sendable {
  case start
  case center
  case end
}

enum DengUiSortDirection: String, Codable, Equatable, Sendable {
  case asc
  case desc
}

struct DengUiTableColumn: Codable, Equatable, Sendable {
  let id: String
  let title: DengUiText
  var align: DengUiColumnAlign? = nil
  var sortable: Bool? = nil
  var width: Int? = nil

  var resolvedAlign: DengUiColumnAlign { align ?? .start }
  var isSortable: Bool { sortable ?? false }
}

struct DengUiTableRow: Codable, Equatable, Sendable {
  let id: String
  let cells: [DengUiText]
  var action: DengUiAction? = nil
}

struct DengUiTableSort: Codable, Equatable, Sendable {
  let column: String
  let direction: DengUiSortDirection
}

struct DengUiChoice: Codable, Equatable, Sendable {
  let value: String
  let label: DengUiText
  let detail: DengUiText?
  let icon: DengUiIcon?

  init(value: String, label: DengUiText, detail: DengUiText? = nil, icon: DengUiIcon? = nil) {
    self.value = value
    self.label = label
    self.detail = detail
    self.icon = icon
  }
}

struct DengUiRefresh: Codable, Equatable, Sendable {
  let action: DengUiAction
  let refreshing: Bool
}

struct DengUiToast: Codable, Equatable, Sendable {
  let id: String
  let message: DengUiText
  let tone: DengUiTone
  let durationMs: Int
  let action: DengUiButton?
  let onDismiss: DengUiAction?

  private enum CodingKeys: String, CodingKey {
    case id, message, tone, action
    case durationMs = "duration_ms"
    case onDismiss = "on_dismiss"
  }
}

struct DengUiSearch: Codable, Equatable, Sendable {
  let id: String
  let value: String
  let placeholder: DengUiText?
  let disabled: Bool
  let onSubmit: DengUiAction?

  private enum CodingKeys: String, CodingKey {
    case id, value, placeholder, disabled
    case onSubmit = "on_submit"
  }

  init(
    id: String,
    value: String,
    placeholder: DengUiText? = nil,
    disabled: Bool = false,
    onSubmit: DengUiAction? = nil
  ) {
    self.id = id
    self.value = value
    self.placeholder = placeholder
    self.disabled = disabled
    self.onSubmit = onSubmit
  }

  init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    let id = try c.decode(String.self, forKey: .id)
    let value = try c.decode(String.self, forKey: .value)
    guard !id.isEmpty, !id.hasPrefix("$"), !id.contains(".$"),
          !value.contains("\n"), !value.contains("\r") else {
      throw DecodingError.dataCorruptedError(forKey: .id, in: c, debugDescription: "Invalid UiSearch")
    }
    self.id = id
    self.value = value
    self.placeholder = try c.decodeIfPresent(DengUiText.self, forKey: .placeholder)
    self.disabled = try c.decodeIfPresent(Bool.self, forKey: .disabled) ?? false
    self.onSubmit = try c.decodeIfPresent(DengUiAction.self, forKey: .onSubmit)
  }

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

struct DengUiFocus: Codable, Equatable, Sendable {
  let id: String
  let seq: Int

  init(id: String, seq: Int) {
    self.id = id
    self.seq = seq
  }

  init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    let id = try c.decode(String.self, forKey: .id)
    let seq = try c.decode(Int.self, forKey: .seq)
    guard !id.isEmpty, !id.hasPrefix("$"), !id.contains(".$"), seq >= 1 else {
      throw DecodingError.dataCorruptedError(forKey: .id, in: c, debugDescription: "Invalid UiFocus")
    }
    self.id = id
    self.seq = seq
  }

  private enum CodingKeys: String, CodingKey { case id, seq }
}

enum DengUiKeyModifier: String, Codable, Equatable, Hashable, Sendable {
  case primary, shift, alt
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
private final class DengCustomSlotBox {
  let render: @MainActor (DengCustomSlot) -> AnyView?
  init(_ render: @escaping @MainActor (DengCustomSlot) -> AnyView?) {
    self.render = render
  }
}

private struct DengCustomSlotKey: EnvironmentKey {
  static let defaultValue: DengCustomSlotBox? = nil
}

struct DengUiOption: Codable, Equatable, Sendable, Hashable {
  let value: String
  let label: DengUiText
  let action: DengUiAction

  static func == (lhs: DengUiOption, rhs: DengUiOption) -> Bool {
    lhs.value == rhs.value && lhs.label == rhs.label && lhs.action == rhs.action
  }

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
    actions: [DengUiButton] = []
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
  case menu(id: String, title: DengUiText, icon: DengUiIcon?, disabled: Bool, actions: [DengUiButton])
  case searchPicker(id: String, title: DengUiText, selected: String?, options: [DengUiChoice],
                    placeholder: DengUiText?, clearable: Bool, disabled: Bool)
  case table(id: String, title: DengUiText, columns: [DengUiTableColumn], rows: [DengUiTableRow],
             sort: DengUiTableSort?, striped: Bool)
  case banner(DengUiBanner)
  case graphic(DengUiGraphic)
  case progress(id: String, title: DengUiText, label: DengUiText, completed: Int32?, total: Int32)
  case button(DengUiButton)
  case divider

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
    case .row(let id, _, _, _, _, _, _, _, _, _),
         .textField(let id, _, _, _, _, _, _, _, _, _, _, _),
         .toggle(let id, _, _, _, _),
         .picker(let id, _, _, _, _),
         .slider(let id, _, _, _, _, _, _, _),
         .datePicker(let id, _, _, _, _, _, _),
         .menu(let id, _, _, _, _),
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
    func digits(_ s: Substring, count: Int) -> Int? {
      guard s.count == count, s.allSatisfy({ $0.isASCII && $0.isNumber }) else { return nil }
      return Int(s)
    }
    func validDatePart(_ s: Substring) -> Bool {
      let parts = s.split(separator: "-", omittingEmptySubsequences: false)
      guard parts.count == 3,
            let y = digits(parts[0], count: 4), (1...9999).contains(y),
            let m = digits(parts[1], count: 2), (1...12).contains(m),
            let d = digits(parts[2], count: 2) else { return false }
      let maxDays = [31, (y % 4 == 0 && (y % 100 != 0 || y % 400 == 0)) ? 29 : 28,
                     31, 30, 31, 30, 31, 31, 30, 31, 30, 31][m - 1]
      return (1...maxDays).contains(d)
    }
    func validTimePart(_ s: Substring) -> Bool {
      let parts = s.split(separator: ":", omittingEmptySubsequences: false)
      guard parts.count == 2,
            let h = digits(parts[0], count: 2), (0...23).contains(h),
            let m = digits(parts[1], count: 2), (0...59).contains(m) else { return false }
      return true
    }
    switch mode {
    case .date: return validDatePart(raw[...])
    case .time: return validTimePart(raw[...])
    case .dateTime:
      let parts = raw.split(separator: "T", omittingEmptySubsequences: false)
      return parts.count == 2 && validDatePart(parts[0]) && validTimePart(parts[1])
    }
  }

  private enum CodingKeys: String, CodingKey {
    case placeholder
    case minLines = "min_lines", maxLines = "max_lines"
    case completed, total, label, graphic
    case kind, id, title, subtitle, value, icon, tone, accessory, disabled, action, actions
    case checked, style, selected, options, banner, button
    case min, max, step, mode
    case secure, keyboard, submitLabel = "submit_label", onSubmit = "on_submit", error, clearable
    case columns, rows, sort, striped
  }

  var listIdentity: String {
    switch self {
    case .row(let id, _, _, _, _, _, _, _, _, _): return "row_\(id)"
    case .textField(let id, _, _, _, _, _, let maxLines, _, _, _, _, _):
      return maxLines > 1 ? "text_area_\(id)" : "text_field_\(id)"
    case .toggle(let id, _, _, _, _): return "toggle_\(id)"
    case .picker(let id, _, _, _, _): return "picker_\(id)"
    case .slider(let id, _, _, _, _, _, _, _): return "slider_\(id)"
    case .datePicker(let id, _, _, _, _, _, _): return "date_picker_\(id)"
    case .menu(let id, _, _, _, _): return "menu_\(id)"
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
      self = .row(
        id: try c.decode(String.self, forKey: .id),
        title: try c.decode(DengUiText.self, forKey: .title),
        subtitle: try c.decodeIfPresent(DengUiText.self, forKey: .subtitle),
        value: try c.decodeIfPresent(DengUiText.self, forKey: .value),
        icon: try c.decodeIfPresent(DengUiIcon.self, forKey: .icon),
        tone: try c.decodeIfPresent(DengUiTone.self, forKey: .tone) ?? .default,
        accessory: try c.decodeIfPresent(DengUiAccessory.self, forKey: .accessory) ?? .empty,
        disabled: try c.decodeIfPresent(Bool.self, forKey: .disabled) ?? false,
        action: try c.decodeIfPresent(DengUiAction.self, forKey: .action),
        actions: try c.decodeIfPresent([DengUiButton].self, forKey: .actions) ?? []
      )
    case "text_field", "text_area":
      let multiline = kind == "text_area"
      let minLines = multiline ? try c.decode(Int.self, forKey: .minLines) : 1
      let maxLines = multiline ? try c.decode(Int.self, forKey: .maxLines) : 1
      let value = try c.decode(String.self, forKey: .value)
      guard !multiline || (minLines >= 1 && maxLines >= minLines && (2...64).contains(maxLines)
          && !value.utf8.contains(13)) else {
        throw DecodingError.dataCorruptedError(forKey: .kind, in: c, debugDescription: "Invalid text area")
      }
      self = .textField(
        id: try c.decode(String.self, forKey: .id),
        title: try c.decode(DengUiText.self, forKey: .title),
        value: value,
        placeholder: try c.decodeIfPresent(DengUiText.self, forKey: .placeholder),
        disabled: try c.decode(Bool.self, forKey: .disabled),
        minLines: minLines, maxLines: maxLines,
        secure: multiline ? false : (try c.decodeIfPresent(Bool.self, forKey: .secure) ?? false),
        keyboard: multiline ? .default : (try c.decodeIfPresent(DengUiKeyboard.self, forKey: .keyboard) ?? .default),
        submitLabel: multiline ? .default : (try c.decodeIfPresent(DengUiSubmitLabel.self, forKey: .submitLabel) ?? .default),
        onSubmit: multiline ? nil : try c.decodeIfPresent(DengUiAction.self, forKey: .onSubmit),
        error: try c.decodeIfPresent(DengUiText.self, forKey: .error)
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
      self = .menu(
        id: id,
        title: try c.decode(DengUiText.self, forKey: .title),
        icon: try c.decodeIfPresent(DengUiIcon.self, forKey: .icon),
        disabled: try c.decodeIfPresent(Bool.self, forKey: .disabled) ?? false,
        actions: try c.decode([DengUiButton].self, forKey: .actions)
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
      self = .searchPicker(
        id: id,
        title: try c.decode(DengUiText.self, forKey: .title),
        selected: selected,
        options: options,
        placeholder: try c.decodeIfPresent(DengUiText.self, forKey: .placeholder),
        clearable: try c.decodeIfPresent(Bool.self, forKey: .clearable) ?? false,
        disabled: try c.decodeIfPresent(Bool.self, forKey: .disabled) ?? false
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
    case .row(let id, let title, let subtitle, let value, let icon, let tone, let accessory, let disabled, let action, let actions):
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
    case .menu(let id, let title, let icon, let disabled, let actions):
      try c.encode("menu", forKey: .kind)
      try c.encode(id, forKey: .id)
      try c.encode(title, forKey: .title)
      try c.encodeIfPresent(icon, forKey: .icon)
      try c.encode(disabled, forKey: .disabled)
      try c.encode(actions, forKey: .actions)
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
  let slot, gap, run_gap, below, width, height, pad_top, pad_trailing, pad_bottom, pad_leading, radius, weight, elevation: Int
  let children: [DengNode]
  let background, border: Paint?
  let gradient: Gradient?
  let material: String?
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
  let control: Control?
  let caption: DengUiText?

  func valid(for items: [DengUiItem]) -> Bool {
    var next = 0
    var count = 0
    func visit(_ node: DengNode, depth: Int, passive: Bool = false) -> Bool {
      count += 1
      guard count <= 512, depth <= 32,
            node.control == nil || (node.kind == "item" && !passive),
            (node.caption != nil) == (passive && (node.kind == "text" || node.kind == "image")),
            ["start", "center", "end", "stretch"].contains(node.align),
            (0...12).contains(node.weight),
            (0...3).contains(node.elevation),
            [node.width, node.height, node.below].allSatisfy({ (0...8192).contains($0) }),
            [node.gap, node.run_gap, node.pad_top, node.pad_trailing, node.pad_bottom, node.pad_leading, node.radius]
              .allSatisfy({ (0...512).contains($0) }),
            node.background?.valid != false,
            node.gradient?.valid != false,
            node.material == nil || ["thin", "regular", "thick"].contains(node.material!),
            node.border?.valid != false,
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
      case "row", "column", "overlay", "wrap":
        return node.slot == -1 && node.children.allSatisfy { visit($0, depth: depth + 1, passive: passive) }
      case "scroll":
        return node.slot == -1 && ["horizontal", "vertical"].contains(node.axis) &&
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
        next += 1
        guard let control = node.control else { return node.children.isEmpty }
        guard ["automatic", "plain", "outlined", "filled"].contains(control.style) else { return false }
        let expected: Int
        switch items[node.slot] {
        case .button, .toggle: expected = 1
        case .row(_, _, _, _, _, _, _, _, let action, _) where action != nil: expected = 1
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
        if align == "stretch", child.width == 0, let width { cells[i].width = width }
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
          if align == "stretch", node.children[i].width == 0, let width { cells[i].width = width }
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

private struct DengNodeView: View {
  let node: DengNode
  let items: [DengUiItem]
  let resolve: (String, [String: String]) -> String
  let render: (DengUiItem) -> AnyView
  let activate: (DengUiAction) -> Void
  let selectedRoute: String?
  @Environment(\.colorScheme) private var scheme
  @Environment(\.dengCustomSlot) private var customSlotBox
  @ScaledMetric(relativeTo: .body) private var scale: CGFloat = 1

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
    guard items.indices.contains(node.slot), case .row(_, let text, _, _, _, _, _, _, _, _) = items[node.slot]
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
    case .row(let id, let title, _, _, _, let tone, _, let disabled, let action, _):
      if let action {
        styledAction(control, id: id, label: title, action: action, disabled: disabled,
                     destructive: tone == .destructive)
      }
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
       case .row(let slotId, _, _, _, _, _, _, _, _, _) = items[node.slot] {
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
    } else if node.kind == "scroll" {
      let vertical = node.axis == "vertical"
      ScrollView(vertical ? .vertical : .horizontal) {
        if vertical {
          VStack(alignment: .leading, spacing: 0) { children }
        } else {
          HStack(alignment: .center, spacing: 0) { children }
        }
      }
    } else {
      DengNodeLayout(node: node, scale: scale) { children }
    }
  }

  var body: some View {
    let shape = RoundedRectangle(cornerRadius: CGFloat(node.radius))
    content
      .padding(.top, CGFloat(node.pad_top))
      .padding(.trailing, CGFloat(node.pad_trailing))
      .padding(.bottom, CGFloat(node.pad_bottom))
      .padding(.leading, CGFloat(node.pad_leading))
      .frame(width: node.width == 0 ? nil : CGFloat(node.width),
             height: node.height == 0 ? nil : CGFloat(node.height))
      .background {
        ZStack {
          switch node.material {
          case "thin": Rectangle().fill(.thinMaterial)
          case "regular": Rectangle().fill(.regularMaterial)
          case "thick": Rectangle().fill(.thickMaterial)
          default: EmptyView()
          }
          if let g = node.gradient {
            Rectangle().fill(gradientStyle(g))
          } else if node.background != nil {
            paint(node.background)
          }
        }
      }
      .clipShape(shape)
      .overlay {
        if let border = node.border {
          shape.strokeBorder(paint(border), lineWidth: 1).allowsHitTesting(false)
        } else if scheme == .dark && node.elevation > 0 {
          shape.strokeBorder(Color.white.opacity(0.06 + Double(node.elevation) * 0.03), lineWidth: 1)
            .allowsHitTesting(false)
        }
      }
      .shadow(
        color: node.elevation > 0
          ? Color.black.opacity((scheme == .dark ? 0.24 : 0.06) + Double(node.elevation) * (scheme == .dark ? 0.08 : 0.04))
          : .clear,
        radius: CGFloat(node.elevation * 4), x: 0, y: CGFloat(node.elevation * 2)
      )
  }
}

struct DengUiSection: Codable, Equatable, Sendable, Identifiable {
  let id: String
  let header: DengUiText?
  let footer: DengUiText?
  let items: [DengUiItem]
  var stickyHeader: Bool? = nil
  var reorderable: Bool? = nil
  var composition: DengNode? = nil

  enum CodingKeys: String, CodingKey {
    case id, header, footer, items, composition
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

struct DengUiSheet: Codable, Equatable, Sendable, Identifiable {
  let id: String
  let title: DengUiText
  let sections: [DengUiSection]
}

struct DengUiPresentation: Codable, Equatable, Sendable {
  let id: String
  let onDismiss: JSONValue
  var split: Bool? = nil

  private enum CodingKeys: String, CodingKey {
    case id, split
    case onDismiss = "on_dismiss"
  }
}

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

private struct DengRowMotion: ViewModifier {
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

struct DengUiNavigation: Codable, Equatable, Sendable {
  let section, selected: String
  let railWidth: Int
  var style: String? = nil
  var destinations: [String]? = nil

  var validPlacement: Bool {
    switch style {
    case nil: return railWidth == 0 || (208...320).contains(railWidth)
    case "sidebar": return (208...320).contains(railWidth)
    case "rail": return (80...128).contains(railWidth)
    case "tabs", "top", "bottom", "menu": return railWidth == 0
    default: return false
    }
  }

  private enum CodingKeys: String, CodingKey {
    case section, selected, style, destinations
    case railWidth = "rail_width"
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

struct DengUiLabels: Codable, Equatable, Sendable {
  let done: String
  let cancel: String
  let retry: String
}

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
private final class DengResolveBox {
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

private extension EnvironmentValues {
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

  fileprivate var dengCustomSlot: DengCustomSlotBox? {
    get { self[DengCustomSlotKey.self] }
    set { self[DengCustomSlotKey.self] = newValue }
  }
}

@MainActor
@Observable
final class DengSlotCell {
  var title: DengUiText?
  var subtitle: DengUiText?
  var valueText: DengUiText?
  var numberValue: Double?
  var labelText: DengUiText?
  var stringValue: String?
  var boolValue: Bool?
  var progressCompleted: Int32?
  var progressLabel: DengUiText?
  var errorText: DengUiText?
  var hasErrorText = false
  var choiceValue: String?
  var hasChoiceValue = false

  func setTitle(_ v: DengUiText?) { if title != v { title = v } }
  func setSubtitle(_ v: DengUiText?) { if subtitle != v { subtitle = v } }
  func setValueText(_ v: DengUiText?) { if valueText != v { valueText = v } }
  func setNumberValue(_ v: Double?) { if numberValue != v { numberValue = v } }
  func setLabelText(_ v: DengUiText?) { if labelText != v { labelText = v } }
  func setStringValue(_ v: String?) { if stringValue != v { stringValue = v } }
  func setBoolValue(_ v: Bool?) { if boolValue != v { boolValue = v } }
  func setProgressCompleted(_ v: Int32?) { if progressCompleted != v { progressCompleted = v } }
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
    setSubtitle(nil)
    setValueText(nil)
    setNumberValue(nil)
    setLabelText(nil)
    setStringValue(nil)
    setBoolValue(nil)
    setProgressCompleted(nil)
    setProgressLabel(nil)
    hasErrorText = false
    errorText = nil
    hasChoiceValue = false
    choiceValue = nil
  }
}

@MainActor
final class DengSlotStore {
  let titleCell = DengSlotCell()
  private var cells: [String: DengSlotCell] = [:]

  func cell(for id: String) -> DengSlotCell {
    if let existing = cells[id] { return existing }
    let created = DengSlotCell()
    cells[id] = created
    return created
  }

  func reset() {
    titleCell.reset()
    for cell in cells.values { cell.reset() }
  }

  func sync(from screen: DengUiScreen) {
    titleCell.setTitle(screen.title)
    func syncSections(_ sections: [DengUiSection]) {
      for section in sections {
        for item in section.items {
          switch item {
          case .row(let id, let title, let subtitle, let value, _, _, _, _, _, _):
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
      slots.applyPatch(values)
      return
    }
    guard let data = try? encoder.encode(rawSlice),
          let decoded = try? decoder.decode(DengUiScreen.self, from: data) else {
      return
    }
    slots.sync(from: decoded)
    currentScreen = decoded
    if screen != decoded {
      screen = decoded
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

private extension DengUiItem {
  var rowTitleFallback: DengUiText {
    if case .row(_, let title, _, _, _, _, _, _, _, _) = self { return title }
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
  var shortcuts: [DengUiShortcut] = []

  private enum CodingKeys: String, CodingKey {
    case id, title, sections, sheets, style, layout, presentation, navigation, route, labels, refresh, toast
    case search, focus, shortcuts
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
    route: DengRoutePath? = nil,
    allowsExit: Bool? = nil,
    motionTheme: DengMotionTheme? = nil,
    labels: DengUiLabels? = nil,
    refresh: DengUiRefresh? = nil,
    toast: DengUiToast? = nil,
    search: DengUiSearch? = nil,
    focus: DengUiFocus? = nil,
    shortcuts: [DengUiShortcut] = []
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
    self.route = route
    self.allowsExit = allowsExit
    self.motionTheme = motionTheme
    self.labels = labels
    self.refresh = refresh
    self.toast = toast
    self.search = search
    self.focus = focus
    self.shortcuts = shortcuts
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
    let decodedShortcuts = try c.decodeIfPresent([DengUiShortcut].self, forKey: .shortcuts) ?? []
    guard decodedShortcuts.count <= 32,
          Set(decodedShortcuts.map(\.id)).count == decodedShortcuts.count else {
      throw DecodingError.dataCorruptedError(forKey: .shortcuts, in: c, debugDescription: "Invalid page shortcuts")
    }
    shortcuts = decodedShortcuts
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

  func applyingValuesPatch(_ values: [String: JSONValue]) -> DengUiScreen {
    let nextTitle: DengUiText = if let rawTitle = values["$title"],
                                   let decoded = Self.decodeCompactText(rawTitle) {
      decoded
    } else {
      title
    }
    func patchItems(_ items: [DengUiItem]) -> [DengUiItem] {
      items.map { item in
        switch item {
        case .row(let id, let rowTitle, let subtitle, let value, let icon, let tone, let accessory, let disabled, let action, let actions):
          let patchedTitle = values[id].flatMap { Self.decodeCompactText($0) } ?? rowTitle
          let patchedSubtitle: DengUiText? = values["\(id).$subtitle"].flatMap { Self.decodeCompactOptText($0) } ?? subtitle
          let patchedValue: DengUiText? = values["\(id).$value"].flatMap { Self.decodeCompactOptText($0) } ?? value
          return .row(
            id: id, title: patchedTitle, subtitle: patchedSubtitle, value: patchedValue,
            icon: icon, tone: tone, accessory: accessory, disabled: disabled, action: action, actions: actions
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
    let nextSections = sections.map {
      DengUiSection(id: $0.id, header: $0.header, footer: $0.footer, items: patchItems($0.items),
                    stickyHeader: $0.stickyHeader, reorderable: $0.reorderable, composition: $0.composition)
    }
    let nextSheets = sheets.map { sheet in
      DengUiSheet(
        id: sheet.id,
        title: sheet.title,
        sections: sheet.sections.map {
          DengUiSection(id: $0.id, header: $0.header, footer: $0.footer, items: patchItems($0.items),
                        stickyHeader: $0.stickyHeader, reorderable: $0.reorderable, composition: $0.composition)
        }
      )
    }
    return DengUiScreen(
      id: id, title: nextTitle, titleMode: titleMode, sections: nextSections, sheets: nextSheets,
      style: style, layout: layout, sheetRows: sheetRows, rowSource: rowSource, selectedRow: selectedRow,
      presentation: presentation, navigation: navigation, route: route, allowsExit: allowsExit,
      motionTheme: motionTheme, labels: labels, refresh: refresh, toast: toast,
      search: search, focus: focus, shortcuts: shortcuts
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

// MARK: - SwiftUI Renderers

// Every control (including a picker option, toggle or retry) enters here.
// Only the explicit confirm path can release a staged action.
struct DengActionGate {
  private(set) var pending: DengUiAction?
  private(set) var row: DengPendingRow?

  mutating func request(_ action: DengUiAction, row: DengPendingRow? = nil) -> DengUiAction? {
    guard pending == nil else { return nil }
    guard action.confirm != nil else { return action }
    pending = action
    self.row = row
    return nil
  }

  @MainActor mutating func accept() -> DengUiAction? {
    defer { cancel() }
    if let row, let pending, !row.matches(pending) { return nil }
    return pending
  }

  mutating func cancel() {
    pending = nil
    row = nil
  }
}

struct DengPendingRow {
  weak var rows: DengPagedSource?
  let descriptor: DengRowDescriptor
  let index: Int

  @MainActor func matches(_ action: DengUiAction) -> Bool {
    guard let rows,
          case .row(_, _, _, _, _, _, _, false, let current?, _) =
            rows.row(index, in: descriptor, fresh: true) else { return false }
    return current == action && rows.isCurrent(descriptor)
  }
}

struct DengRowDescriptor: Decodable, Equatable, Sendable {
  let count: Int32
  let generation: Int32
}

@MainActor
protocol DengRowProvider: AnyObject {
  func descriptor(_ key: String) -> SliceBox<DengRowDescriptor>
  func readRows(_ key: String, offset: Int, limit: Int, generation: Int) -> Data?
}

extension DengCore: DengRowProvider {
  func descriptor(_ key: String) -> SliceBox<DengRowDescriptor> {
    slice(key, initial: DengRowDescriptor(count: 0, generation: 0))
  }
}

// Bound retained data even if a user scrolls through every page.
@MainActor
final class DengRowCache {
  private let key: String
  init(key: String) { self.key = key }

  // Paged controls may only dispatch the reference for their own slot.
  private func accepts(_ item: DengUiItem, index: Int, generation: Int32) -> Bool {
    switch item {
    case .row(let id, _, _, _, _, let tone, _, _, let action, _):
      guard !id.isEmpty else { return false }
      guard let action else { return true }
      if let cfg = action.confirm, cfg.title.isBlank || cfg.confirmLabel.isBlank { return false }
      return (tone != .destructive || action.confirm?.destructive == true) &&
        action.openSheet == nil && !action.dismissSheet &&
        action.eventJson == .object(["$dengui_row": .object([
          "key": .string(key), "index": .number(Double(index)),
          "generation": .number(Double(generation)), "id": .string(id)
        ])])
    default: return false
    }
  }

  private struct Reply: Decodable {
    let ok: Bool
    let total, generation: Int32
    let offset: Int
    let items: [DengUiItem]
  }
  private var descriptor: DengRowDescriptor?
  private var pages: [(offset: Int, rows: [DengUiItem])] = []

  func row(_ index: Int, in source: DengRowDescriptor, fresh: Bool = false,
           load: (Int, Int, Int) -> Data?) -> DengUiItem? {
    guard source.generation > 0, index >= 0, index < Int(source.count) else { return nil }
    if descriptor != source {
      descriptor = source
      pages.removeAll(keepingCapacity: true)
    }
    // A confirmation must check exactly one current row, even on a cache hit.
    let offset = fresh ? index : index / 16 * 16
    if !fresh, let page = pages.first(where: { $0.offset == offset }) { return page.rows[index - offset] }
    let size = fresh ? 1 : min(16, Int(source.count) - offset)
    guard let data = load(offset, size, Int(source.generation)),
          let page = try? JSONDecoder().decode(Reply.self, from: data),
          page.ok, page.offset == offset, page.total == source.count,
          page.generation == source.generation, page.items.count == size,
          page.items.enumerated().allSatisfy({
            accepts($0.element, index: offset + $0.offset, generation: source.generation)
          }) else { return nil }
    if fresh { return page.items[0] }
    if pages.count == 4 { pages.removeFirst() }
    pages.append((offset, page.items))
    return page.items[index - offset]
  }
}

private struct DengRowRequest: Equatable {
  let key: String
  let owner: String
  let provider: ObjectIdentifier
}

// A dismissed native List can retain cells, including their captured view
// state. Keep the subscription and cached pages outside those cells so that
// the presenter can release both as soon as the sheet stops being current.
@MainActor
final class DengPagedSource: ObservableObject {
  @Published private(set) var descriptor = DengRowDescriptor(count: 0, generation: 0)
  private var subscription: AnyCancellable?
  private var box: SliceBox<DengRowDescriptor>?
  private var cache: DengRowCache?
  private let key: String
  private weak var provider: (any DengRowProvider)?

  init(key: String, provider: any DengRowProvider) {
    self.key = key
    self.provider = provider
    cache = DengRowCache(key: key)
    let box = provider.descriptor(key)
    #if DENGUI_SEMANTIC_PROBE
    DengSemanticProbe.lastSource = box
    #endif
    self.box = box
    subscription = box.$value.sink { [weak self] next in self?.descriptor = next }
  }

  func close() {
    subscription?.cancel()
    subscription = nil
    box = nil
    cache = nil
  }

  func isCurrent(_ source: DengRowDescriptor) -> Bool {
    box?.value == source && descriptor == source
  }

  func row(_ index: Int, in source: DengRowDescriptor, fresh: Bool = false) -> DengUiItem? {
    guard isCurrent(source), let provider else { return nil }
    return cache?.row(index, in: source, fresh: fresh) { offset, limit, generation in
      #if DENGUI_SEMANTIC_PROBE
      DengSemanticProbe.pageReads += 1
      #endif
      return provider.readRows(key, offset: offset, limit: limit, generation: generation)
    }
  }
}

private struct DengPagedRows: View {
  @ObservedObject var rows: DengPagedSource
  let palette: DengUiPalette?
  let resolveText: (String, [String: String]) -> String
  let avatarView: ((String, DengUiIcon?) -> AnyView)?
  let onTrigger: (DengUiAction, DengPendingRow) -> Void
  let onChangeSource: () -> Void
  var cardRadius: CGFloat? = nil
  var selectedRow: String? = nil

  var body: some View {
    let source = rows.descriptor
    ForEach(0..<max(0, Int(source.count)), id: \.self) { index in
      // A concrete container gives List a fixed one-view count. With a
      // conditional at the root SwiftUI evaluates every row to count it.
      HStack {
        DengDeferredRow(resolveText: resolveText, avatarView: avatarView, palette: palette,
          cardRadius: cardRadius, selectedRow: selectedRow,
          onTrigger: { action in
            if rows.isCurrent(source) {
              onTrigger(action, DengPendingRow(rows: rows, descriptor: source, index: index))
            }
          }) {
          rows.row(index, in: source)
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .background {
        if let cardRadius, let palette {
          RoundedRectangle(cornerRadius: cardRadius, style: .continuous)
            .fill(Color(rgb: palette.surface))
        }
      }
    }
    .onChange(of: source) { _, _ in onChangeSource() }
  }
}

// Keep the ForEach body a single view. List can enumerate identities without
// evaluating the row loader for offscreen cells.
private struct DengDeferredRow: View {
  let resolveText: (String, [String: String]) -> String
  let avatarView: ((String, DengUiIcon?) -> AnyView)?
  let palette: DengUiPalette?
  let cardRadius: CGFloat?
  let selectedRow: String?
  let onTrigger: (DengUiAction) -> Void
  let load: @MainActor () -> DengUiItem?

  private func isSelected(_ item: DengUiItem) -> Bool {
    guard let selectedRow else { return false }
    switch item {
    case .row(let id, _, _, _, _, _, _, _, _, _):
      return selectedRow == id
    default: return false
    }
  }

  var body: some View {
    if let item = load() {
      let selected = isSelected(item)
      DengSemanticItemRow(item: item, resolveText: resolveText, avatarView: avatarView, onTrigger: onTrigger,
                          palette: palette, isCard: cardRadius != nil)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .overlay {
          if selected, let cardRadius, let palette {
            let accent = Color(rgb: palette.accent)
            RoundedRectangle(cornerRadius: cardRadius, style: .continuous)
              .fill(accent.opacity(0.1))
              .strokeBorder(accent, lineWidth: 2)
              .allowsHitTesting(false)
              .accessibilityHidden(true)
          }
        }
    } else {
      Text("—").foregroundStyle(.secondary)
    }
  }
}

/// The linked MoonBit application has one process-wide bridge. Keep a
/// single host for all views that consume its semantic screen.
@MainActor
public final class DenguiApplication {
  let core: DengCore<JSONValue>
  let screenBox: DengScreenBox

  public init(slice: String = "main") {
    let runtime = DengCore<JSONValue>(initial: .null)
    let box = DengScreenBox()
    core = runtime
    screenBox = box
    runtime.observeScreen(key: slice, owner: box) { [weak box] raw in
      box?.apply(rawSlice: raw)
    }
  }

  /// Optional at app launch. Populate the first page before SwiftUI creates
  /// the window. Calling this again or mounting the root is idempotent.
  public func start() { core.start() }

  /// Subscribe to an auxiliary `view_slices` entry (e.g. a small telemetry or canvas slice)
  /// independently from the structural semantic screen slice.
  public func slice<T: Decodable & Equatable & Sendable>(_ key: String, initial: T) -> SliceBox<T> {
    core.slice(key, initial: initial)
  }

  /// Dispatch a JSON-encoded domain event directly to MoonBit Core.
  public func dispatchJSON(_ json: String) {
    core.dispatchJSON(json)
  }
}

/// A SwiftUI root for a semantic application. Native text input, sheets,
/// paged rows and the live SwiftUI environment are bound automatically.
@MainActor
public struct DenguiView: View {
  private let core: DengCore<JSONValue>
  @ObservedObject private var screenBox: DengScreenBox
  private let resolveText: (String, [String: String]) -> String
  private let initialSheetID: String?
  private let customSlot: (@MainActor (DengCustomSlot) -> AnyView?)?

  public init(
    _ app: DenguiApplication,
    resolveText: ((String, [String: String]) -> String)? = nil,
    customSlot: (@MainActor (DengCustomSlot) -> AnyView?)? = nil
  ) {
    self.init(app, resolveText: resolveText, initialSheetID: nil, customSlot: customSlot)
  }

  init(
    _ app: DenguiApplication,
    resolveText: ((String, [String: String]) -> String)? = nil,
    initialSheetID: String?,
    customSlot: (@MainActor (DengCustomSlot) -> AnyView?)? = nil
  ) {
    core = app.core
    _screenBox = ObservedObject(wrappedValue: app.screenBox)
    self.initialSheetID = initialSheetID
    self.customSlot = customSlot
    self.resolveText = resolveText ?? { key, _ in
      switch key {
      case "app.done": "Done"
      case "app.retry": "Retry"
      case "app.cancel": "Cancel"
      case "app.search": "Search"
      default: key
      }
    }
  }

  public var body: some View {
    DengSemanticScreenView(
      screen: screenBox.screen,
      resolveText: resolveText,
      dispatchJSON: core.dispatchJSON,
      rowProvider: core,
      initialSheetID: initialSheetID
    )
    .environment(\.dengSlots, screenBox.slots)
    .environment(\.dengCustomSlot, customSlot.map(DengCustomSlotBox.init))
    .dengHost(core)
  }
}

struct DengSemanticScreenView: View {
  let screen: DengUiScreen
  let resolveText: (String, [String: String]) -> String
  let dispatchJSON: (String) -> Void
  var bottomContentInset: CGFloat = 0
  var avatarView: ((String, DengUiIcon?) -> AnyView)? = nil
  var rowProvider: (any DengRowProvider)? = nil
  var initialSheetID: String? = nil

  var body: some View {
    // Styled pages lay out their own title. Native lists and modal sheets
    // still need a navigation context for the platform title and toolbar.
    if screen.style != nil {
      content
    } else if screen.id.isEmpty {
      Color.clear
    } else {
      NavigationStack { content }
    }
  }

  private var content: some View {
    DengSemanticListView(
      screen: screen,
      resolveText: resolveText,
      dispatchJSON: dispatchJSON,
      bottomContentInset: bottomContentInset,
      avatarView: avatarView,
      rowProvider: rowProvider,
      activeSheetId: screen.requestedSheet ?? initialSheetID
    )
    .environment(\.dengLabels, screen.labels)
    .environment(\.dengResolveText, DengResolveBox(resolveText))
    .transformEnvironment(\.dengMotionTheme) { if let theme = screen.motionTheme { $0 = theme } }
  }
}

struct DengSemanticListView: View {
  let screen: DengUiScreen
  let resolveText: (String, [String: String]) -> String
  let dispatchJSON: (String) -> Void
  var bottomContentInset: CGFloat = 0
  var avatarView: ((String, DengUiIcon?) -> AnyView)? = nil
  var onDismissSheet: ((_ hasEvent: Bool) -> Void)? = nil
  var onOpenSheet: ((String) -> Void)? = nil
  var rowProvider: (any DengRowProvider)? = nil
  var listRows: DengPagedSource? = nil
  // A native modal supplies its own navigation bar. The content uses
  // the same cards, list and palette as the inline detail.
  var isModalSheet = false

  @State var activeSheetId: String?
  @State private var currentPresentation: DengUiPresentation?
  @State private var presentedRows: DengPagedSource?
  @State private var pageRows: DengPagedSource?
  @State private var rowActions = DengRowActions()
  @State private var gate = DengActionGate()
  @State private var showingConfirmation = false
  @State private var dismissedToastId: String? = nil
  @StateObject private var focusRelay = DengFocusRelay()
  @Environment(\.dengLabels) private var labels
  #if (DENGUI_IOS_CAPTURE && targetEnvironment(simulator)) || (DENGUI_SEMANTIC_PROBE && os(macOS))
  @Environment(\.locale) private var captureLocale
  @Environment(\.layoutDirection) private var captureDirection
  #endif
  @Environment(\.colorScheme) private var scheme
  @Environment(\.dengReduceMotion) private var reduceMotion
  @DengFontScale private var scale: CGFloat

  private var presentedSheet: DengUiSheet? {
    guard let sid = activeSheetId else { return nil }
    return screen.sheets.first(where: { $0.id == sid })
  }

  private var split: Bool {
    if let id = activeSheetId { return id == screen.inlineDetail }
    return false
  }

  private func dismissSheet(_ id: String?, hasEvent: Bool = false) {
    // A late binding write from a modal that moved inline isn't a user close.
    guard let id, activeSheetId == id, currentPresentation == screen.presentation else { return }
    // Clear first. A second binding write after a toolbar dismissal must
    // not send a second event or clear a replacement detail.
    activeSheetId = nil
    if !hasEvent, let json = screen.dismissalEvent(for: id) { dispatchJSON(json) }
  }

  private var pageRequest: DengRowRequest? {
    guard let key = screen.rowSource, !key.isEmpty, let rowProvider else { return nil }
    return DengRowRequest(key: key, owner: screen.id, provider: ObjectIdentifier(rowProvider))
  }

  private var rowRequest: DengRowRequest? {
    guard let sheet = presentedSheet, let key = screen.sheetRows?[sheet.id],
          let rowProvider else { return nil }
    return DengRowRequest(key: key, owner: sheet.id, provider: ObjectIdentifier(rowProvider))
  }

  // A compact native confirmation popover can omit the cancel button.
  // Use an alert when the app supplies a meaningful alternative label.
  private func confirmationPresented(alert: Bool) -> Binding<Bool> {
    Binding(
      get: {
        guard showingConfirmation, let dialog = gate.pending?.confirm else { return false }
        return (dialog.cancelLabel != nil || labels != nil) == alert
      },
      set: { if !$0 { showingConfirmation = false } }
    )
  }

  @ViewBuilder private var confirmationButtons: some View {
    if let staged = gate.pending, let cfg = staged.confirm {
      Button(cfg.confirmLabel.resolve(resolveText), role: cfg.destructive ? .destructive : nil) {
        guard gate.pending == staged else { return }
        if let action = gate.accept() { execute(action) }
      }
      Button(cfg.cancelLabel?.resolve(resolveText) ?? labels?.cancel ?? resolveText("app.cancel", [:]), role: .cancel) {
        if gate.pending == staged { gate.cancel() }
      }
    }
  }

  var body: some View {
    Group {
      if let style = screen.style {
        let palette = scheme == .dark ? style.dark : style.light
        styledBody(style, palette)
          .environment(\.dengButtonPalette, palette)
          .foregroundStyle(Color(rgb: palette.ink))
          .background(Color(rgb: palette.page).ignoresSafeArea())
          .tint(Color(rgb: palette.accent))
          #if os(iOS)
          .toolbar(isModalSheet ? .visible : .hidden, for: .navigationBar)
          #endif
      } else {
        styledListBody
          .modifier(DengSlotNavigationTitleModifier(fallback: screen.title, resolveText: resolveText))
          #if os(iOS)
          .navigationBarTitleDisplayMode(screen.titleMode == .large ? .large : .inline)
          #endif
      }
    }
      .environment(\.dengFocusRelay, focusRelay)
      .onChange(of: screen.focus, initial: true) { _, next in
        focusRelay.request(next)
      }
      .onReceive(rowActions.events, perform: handleAction)
      #if (DENGUI_IOS_CAPTURE && targetEnvironment(simulator)) || (DENGUI_SEMANTIC_PROBE && os(macOS))
      .onChange(of: DengCapturePresentation(
        sheet: presentedSheet?.id, split: split,
        locale: captureLocale.identifier(.bcp47), rtl: captureDirection == .rightToLeft,
        fontScale: scale, reduceMotion: reduceMotion
      ), initial: true) { _, state in
        if onDismissSheet == nil { dengCapturePresentation.send(state) }
      }
      #endif
      .contentMargins(.bottom, bottomContentInset, for: .scrollContent)
      .onChange(of: pageRequest, initial: true) { _, request in
        pageRows?.close()
        cancelRowConfirmation()
        if let request, let rowProvider {
          pageRows = DengPagedSource(key: request.key, provider: rowProvider)
        } else {
          pageRows = nil
        }
      }
      .onChange(of: rowRequest, initial: true) { _, request in
        presentedRows?.close()
        if let request, let rowProvider {
          presentedRows = DengPagedSource(key: request.key, provider: rowProvider)
        } else {
          presentedRows = nil
        }
      }
      .onChange(of: screen) { previous, next in
        showingConfirmation = false
        gate.cancel()
        if next.id != previous.id || next.presentation != previous.presentation {
          activeSheetId = next.requestedSheet
        } else if !next.sheets.contains(where: { $0.id == activeSheetId }) {
          activeSheetId = nil
        }
      }
      .onChange(of: screen.presentation, initial: true) { _, next in
        currentPresentation = next
      }
      .onChange(of: showingConfirmation) { _, visible in
        if !visible { gate.cancel() }
      }
      .onChange(of: listRows.map(ObjectIdentifier.init)) { _, _ in cancelRowConfirmation() }
      .alert(
        gate.pending?.confirm?.title.resolve(resolveText) ?? "",
        isPresented: confirmationPresented(alert: true)
      ) {
        confirmationButtons
      } message: {
        if let body = gate.pending?.confirm?.body { Text(body.resolve(resolveText)) }
      }
      .confirmationDialog(
        gate.pending?.confirm?.title.resolve(resolveText) ?? "",
        isPresented: confirmationPresented(alert: false),
        titleVisibility: .visible
      ) {
        confirmationButtons
      } message: {
        if let body = gate.pending?.confirm?.body { Text(body.resolve(resolveText)) }
      }
      .sheet(item: Binding(
        get: { split ? nil : presentedSheet },
        set: { [presented = activeSheetId] next in
          guard !split, currentPresentation == screen.presentation else { return }
          if let next { activeSheetId = next.id } else { dismissSheet(presented) }
        }
      )) { sheet in
        let palette = screen.style.map { scheme == .dark ? $0.dark : $0.light }
        NavigationStack {
          detailContent(sheet, inline: false)
          .navigationTitle(sheet.title.resolve(resolveText))
          #if os(iOS)
          .navigationBarTitleDisplayMode(.inline)
          #endif
          .toolbar {
            ToolbarItem(placement: .confirmationAction) {
              Button(labels?.done ?? resolveText("app.done", [:])) {
                dismissSheet(sheet.id)
              }
              #if os(macOS)
              .keyboardShortcut(.cancelAction)
              #endif
            }
          }
        }
        #if os(macOS)
        .frame(minWidth: 320, idealWidth: 440, minHeight: 340, idealHeight: 520)
        #if DENGUI_SEMANTIC_PROBE
        .background(DengSheetFrame(id: sheet.id).allowsHitTesting(false))
        #endif
        #endif
        .tint(palette.map { Color(rgb: $0.accent) })
      }
      .overlay(alignment: .bottom) {
        if !isModalSheet, let toast = screen.toast, dismissedToastId != toast.id {
          toastOverlay(toast)
            .padding(.horizontal, 16)
            .padding(.bottom, max(16, bottomContentInset + 12))
            .transition(reduceMotion ? .identity : .move(edge: .bottom).combined(with: .opacity))
        }
      }
      .animation(reduceMotion ? nil : .snappy(duration: 0.22), value: screen.toast?.id)
      .task(id: screen.toast?.id) {
        guard !isModalSheet, let toast = screen.toast else { return }
        if dismissedToastId != toast.id { dismissedToastId = nil }
        guard toast.durationMs > 0 else { return }
        try? await Task.sleep(for: .milliseconds(toast.durationMs))
        guard !Task.isCancelled, screen.toast?.id == toast.id, dismissedToastId != toast.id else { return }
        dismissedToastId = toast.id
        if let onDismiss = toast.onDismiss { handleAction(onDismiss) }
      }
      .background { shortcutLayer }
  }

  private static func shortcutBinding(_ sc: DengUiShortcut) -> (KeyEquivalent, EventModifiers)? {
    let equiv: KeyEquivalent? = switch sc.key {
    case "enter": .return
    case "escape": .escape
    case "slash": KeyEquivalent("/")
    case "backspace": .delete
    case "tab": .tab
    default:
      sc.key.count == 1 ? sc.key.first.map { KeyEquivalent($0) } : nil
    }
    guard let equiv else { return nil }
    var mods: EventModifiers = []
    for m in sc.modifiers {
      switch m {
      case .primary: mods.insert(.command)
      case .shift: mods.insert(.shift)
      case .alt: mods.insert(.option)
      }
    }
    return (equiv, mods)
  }

  @ViewBuilder
  private var shortcutLayer: some View {
    if !isModalSheet, presentedSheet == nil, !showingConfirmation, !screen.shortcuts.isEmpty {
      ZStack {
        ForEach(screen.shortcuts) { sc in
          if let (equiv, mods) = Self.shortcutBinding(sc),
             !(sc.modifiers.isEmpty && !sc.allowInInput && focusRelay.isAnyInputFocused) {
            Button("") {
              handleAction(sc.action)
            }
            .keyboardShortcut(equiv, modifiers: mods)
            .opacity(0)
            .frame(width: 0, height: 0)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
          }
        }
      }
      .frame(width: 0, height: 0)
    }
  }

  @ViewBuilder
  private func toastOverlay(_ toast: DengUiToast) -> some View {
    let iconName: String = switch toast.tone {
    case .positive: "checkmark.circle.fill"
    case .warning: "exclamationmark.triangle.fill"
    case .destructive: "exclamationmark.circle.fill"
    case .default, .secondary, .accent: "info.circle.fill"
    }
    let palette = screen.style.map { scheme == .dark ? $0.dark : $0.light }
    let tint: Color = switch toast.tone {
    case .positive: .green
    case .warning: .orange
    case .destructive: .red
    case .default, .secondary, .accent: palette.map { Color(rgb: $0.accent) } ?? .accentColor
    }
    HStack(spacing: 10) {
      Image(systemName: iconName)
        .foregroundStyle(tint)
        .font(.body.weight(.semibold))
      Text(verbatim: toast.message.resolve(resolveText))
        .font(.subheadline.weight(.medium))
        .lineLimit(3)
      Spacer(minLength: 8)
      if let btn = toast.action {
        Button(btn.label.resolve(resolveText)) {
          dismissedToastId = toast.id
          handleAction(btn.action)
        }
        .buttonStyle(.borderedProminent)
        .controlSize(.small)
        .disabled(btn.disabled)
      }
      Button {
        dismissedToastId = toast.id
        if let onDismiss = toast.onDismiss { handleAction(onDismiss) }
      } label: {
        Image(systemName: "xmark")
          .font(.caption.weight(.bold))
          .foregroundStyle(.secondary)
          .padding(4)
      }
      .buttonStyle(.plain)
      .accessibilityLabel(labels?.done ?? resolveText("app.done", [:]))
    }
    .padding(.horizontal, 14)
    .padding(.vertical, 10)
    .frame(maxWidth: 480)
    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    .overlay {
      RoundedRectangle(cornerRadius: 14, style: .continuous)
        .strokeBorder(Color.primary.opacity(scheme == .dark ? 0.16 : 0.08), lineWidth: 1)
    }
    .shadow(color: Color.black.opacity(scheme == .dark ? 0.36 : 0.14), radius: 12, x: 0, y: 4)
  }

  @ViewBuilder
  private func styledBody(_ style: DengUiStyle, _ palette: DengUiPalette) -> some View {
    let panes = HStack(alignment: .top, spacing: CGFloat(style.gap)) {
      cards(style, palette)
      if split, let detail = presentedSheet {
        detailContent(detail, inline: true)
          .id(detail.id)
      }
    }
    if let bars = screen.barPlacement {
      DengPageBars(bars: bars, palette: palette, resolve: resolveText, trigger: handleAction) { panes }
    } else if let routes = screen.destinations {
      let controls = DengNavigationView(
        routes: routes, style: style, palette: palette, scale: scale,
        resolveText: resolveText, onTrigger: handleAction,
        accessory: { item in AnyView(semanticRow(item, palette: palette, motion: nil)) }
      )
      // The same page subtree stays mounted through bar/rail changes.
      VStack(spacing: 0) {
        if routes.top { controls }
        HStack(spacing: 0) {
          if routes.rail { controls }
          if screen.route != nil {
            panes
          } else {
            panes.id(routes.spec.selected)
          }
        }
        if !routes.rail && !routes.top { controls }
      }
    } else {
      panes
    }
  }

  private func detailContent(_ sheet: DengUiSheet, inline: Bool) -> DengSemanticListView {
    DengSemanticListView(
      screen: DengUiScreen(
        id: sheet.id, title: sheet.title, titleMode: .inline,
        sections: sheet.sections, sheets: [], style: screen.style
      ),
      resolveText: resolveText,
      dispatchJSON: { value in
        if activeSheetId == sheet.id && currentPresentation == screen.presentation {
          dispatchJSON(value)
        }
      },
      avatarView: avatarView,
      onDismissSheet: { hasEvent in dismissSheet(sheet.id, hasEvent: hasEvent) },
      onOpenSheet: { activeSheetId = $0 },
      rowProvider: rowProvider,
      listRows: presentedRows,
      isModalSheet: !inline
    )
  }

  private func cards(_ style: DengUiStyle, _ palette: DengUiPalette) -> some View {
    let gap = CGFloat(style.gap)
    return GeometryReader { proxy in
      let groups = screen.groups(width: proxy.size.width, scale: scale, reduceMotion: reduceMotion)
      let scrollBody = Group {
        let header = VStack(alignment: .leading, spacing: gap) {
          if !isModalSheet {
            HStack {
              DengSlotTitleTextView(fallback: screen.title, resolveText: resolveText)
                .font(.system(screen.titleMode == .large ? .largeTitle : .title2,
                              design: style.serif ? .serif : .default, weight: .medium))
                .accessibilityAddTraits(.isHeader)
              if let refresh = screen.refresh, refresh.refreshing {
                ProgressView()
                  .controlSize(.small)
              }
              if let onDismissSheet {
                Spacer()
                Button(labels?.done ?? resolveText("app.done", [:])) { onDismissSheet(false) }
                  .buttonStyle(.bordered)
                  #if os(macOS)
                  .keyboardShortcut(.cancelAction)
                  #endif
              } else if let refresh = screen.refresh {
                Spacer()
                Button {
                  handleAction(refresh.action)
                } label: {
                  Image(systemName: "arrow.clockwise")
                }
                .disabled(refresh.refreshing)
                .buttonStyle(.borderless)
                .accessibilityLabel(resolveText("app.refresh", [:]))
                .dengControlID("$refresh", disabled: refresh.refreshing)
              }
            }
            if let search = screen.search {
              DengSearchBar(
                search: search,
                palette: palette,
                resolveText: resolveText,
                onEdit: { next in if let act = search.edit(next) { handleAction(act) } },
                onSubmit: { handleAction($0) }
              )
            }
          }
          ForEach(groups) { group in
            if group.columns == 1 && group.sections.contains(where: { $0.isStickyHeader && $0.header != nil }) {
              LazyVStack(alignment: .leading, spacing: gap, pinnedViews: [.sectionHeaders]) {
                ForEach(group.sections) { section in
                  if section.isStickyHeader, let hdr = section.header {
                    Section {
                      card(section, style: style, palette: palette, motion: group.motion, showHeader: false)
                    } header: {
                      Text(hdr.resolve(resolveText))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color(rgb: palette.muted))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 6)
                        .background(Color(rgb: palette.page))
                        .accessibilityAddTraits(.isHeader)
                    }
                  } else {
                    card(section, style: style, palette: palette, motion: group.motion)
                  }
                }
              }
              .transition(group.motion.map { $0.effect.animation($0.animation) } ?? .identity)
            } else {
              LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: gap, alignment: .top),
                                       count: group.columns), alignment: .leading, spacing: gap) {
                ForEach(group.sections) { section in
                  card(section, style: style, palette: palette, motion: group.motion)
                }
              }
              .transition(group.motion.map { $0.effect.animation($0.animation) } ?? .identity)
            }
          }
        }
        // The grid and all indexed rows share the native scroll view.
        // Preserve a stable hierarchy while the first descriptor arrives.
        Group {
          if screen.rowSource != nil || listRows != nil {
            LazyVStack(alignment: .leading, spacing: gap) {
              header
              if let pageRows = listRows ?? pageRows {
                pagedRows(pageRows, palette: palette, radius: CGFloat(style.radius))
              }
            }
          } else {
            header
          }
        }
        .padding(CGFloat(style.inset))
        .frame(maxWidth: CGFloat(style.max_width), alignment: .leading)
        .frame(maxWidth: .infinity)
      }
      if !isModalSheet, let route = screen.route, route.valid {
        applyRefresh(
          DengRouteScrollView(
            DengRouteFrame(route, allowsExit: screen.allowsExit == true),
            background: Color(rgb: palette.page)
          ) {
            scrollBody
          }
        )
      } else {
        applyRefresh(
          ScrollView {
            scrollBody
          }
        )
      }
    }
  }

  @ViewBuilder
  private func applyRefresh<Content: View>(_ view: Content) -> some View {
    if let refresh = screen.refresh {
      view.refreshable {
        handleAction(refresh.action)
      }
    } else {
      view
    }
  }

  private func card(_ section: DengUiSection, style: DengUiStyle,
                    palette: DengUiPalette, motion: DengUiMotion?, showHeader: Bool = true) -> some View {
    let rows = section.rows
    return VStack(alignment: .leading, spacing: 8) {
      if showHeader, let header = section.header {
        Text(header.resolve(resolveText)).font(.subheadline.weight(.semibold))
          .foregroundStyle(Color(rgb: palette.muted)).padding(.horizontal, 6)
          .accessibilityAddTraits(.isHeader)
      }
      if let tree = section.checkedComposition {
        DengNodeView(node: tree, items: section.items, resolve: resolveText, activate: handleAction) { item in
          AnyView(semanticRow(item, palette: palette, motion: motion))
        }
      } else if section.isReorderable {
        DengReorderableSectionList(
          section: section,
          palette: palette,
          radius: CGFloat(style.radius),
          onReorder: handleAction
        ) { item in
          AnyView(semanticRow(item, palette: palette, motion: motion))
        }
      } else {
        VStack(spacing: 0) {
          ForEach(rows, id: \.key) { _, index, item in
            if index > 0 { Divider().padding(.horizontal, 16) }
            semanticRow(item, palette: palette, motion: motion)
              .frame(maxWidth: .infinity, alignment: .leading)
              .padding(.horizontal, item.drawsRowInsets ? 0 : 16)
              .padding(.vertical, item.drawsRowInsets ? 0 : 14)
              .clipped()
              .transition(motion?.effect ?? .identity)
          }
        }
        .background(Color(rgb: palette.surface))
        .clipShape(RoundedRectangle(cornerRadius: CGFloat(style.radius), style: .continuous))
        // Only animate structural changes here. Live text has an independent
        // timeline and must not animate the surrounding button layout.
        .modifier(DengRowMotion(ids: rows.map(\.key), motion: motion))
      }
      if let footer = section.footer {
        Text(footer.resolve(resolveText)).font(.footnote)
          .foregroundStyle(Color(rgb: palette.muted)).padding(.horizontal, 6)
      }
    }
  }

  @ViewBuilder
  private func semanticRow(_ item: DengUiItem, palette: DengUiPalette?, motion: DengUiMotion?) -> some View {
    if let input = DengRowInput(item, resolve: resolveText) {
      DengResolvedRow(input: input, palette: palette, actions: rowActions).equatable()
    } else {
      DengSemanticItemRow(item: item, resolveText: resolveText, avatarView: avatarView,
                          onTrigger: handleAction, palette: palette, motion: motion, isCard: palette != nil)
    }
  }

  private func pagedRows(_ rows: DengPagedSource, palette: DengUiPalette?,
                         radius: CGFloat? = nil) -> some View {
    DengPagedRows(rows: rows, palette: palette, resolveText: resolveText,
                  avatarView: avatarView, onTrigger: { action, row in
                    if presentedSheet == nil || split { request(action, row: row) }
                  }, onChangeSource: cancelRowConfirmation, cardRadius: radius, selectedRow: screen.selectedRow)
      .id(ObjectIdentifier(rows))
  }

  @ViewBuilder
  private var styledListBody: some View {
    if screen.sections.contains(where: { $0.isStickyHeader }) {
      listBody.listStyle(.plain)
    } else {
      listBody
        #if os(iOS)
        .listStyle(.insetGrouped)
        #endif
    }
  }

  private var listBody: some View {
    let pinHeaders = screen.sections.contains(where: { $0.isStickyHeader })
    return applyRefresh(
      List {
        if !isModalSheet, let search = screen.search {
          Section {
            DengSearchBar(
              search: search,
              palette: nil,
              resolveText: resolveText,
              onEdit: { next in if let act = search.edit(next) { handleAction(act) } },
              onSubmit: { handleAction($0) }
            )
          }
        }
        ForEach(screen.sections) { section in
          Section {
            if pinHeaders, !section.isStickyHeader, let hdr = section.header {
              Text(hdr.resolve(resolveText)).font(.subheadline.weight(.semibold))
                .accessibilityAddTraits(.isHeader)
            }
            if let tree = section.checkedComposition {
              DengNodeView(node: tree, items: section.items, resolve: resolveText, activate: handleAction) { item in
                AnyView(semanticRow(item, palette: nil, motion: nil))
              }
            } else if section.isReorderable {
              DengReorderableSectionList(section: section, palette: nil, radius: 0, onReorder: handleAction) { item in
                AnyView(semanticRow(item, palette: nil, motion: nil))
              }
            } else {
              ForEach(Array(section.items.enumerated()), id: \.offset) { _, item in
                semanticRow(item, palette: nil, motion: nil)
              }
            }
          } header: {
            if !pinHeaders || section.isStickyHeader, let hdr = section.header {
              Text(hdr.resolve(resolveText))
            }
          } footer: {
            if let ftr = section.footer {
              Text(ftr.resolve(resolveText))
            }
          }
        }
        if let source = listRows ?? pageRows {
          Section {
            pagedRows(source, palette: nil)
          }
        }
      }
    )
  }

  private func handleAction(_ action: DengUiAction) {
    request(action, row: nil)
  }

  private func cancelRowConfirmation() {
    guard gate.row != nil else { return }
    gate.cancel()
    showingConfirmation = false
  }

  private func request(_ action: DengUiAction, row: DengPendingRow?) {
    #if DENGUI_SEMANTIC_PROBE
    DengSemanticProbe.actionRequests += 1
    #elseif DENGUI_IOS_CAPTURE && targetEnvironment(simulator)
    dengCapturedActions.value += 1
    #endif
    if let ready = gate.request(action, row: row) {
      execute(ready)
    } else {
      showingConfirmation = true
    }
  }

  private func execute(_ action: DengUiAction) {
    if let jsonStr = action.encodedEventString() {
      dispatchJSON(jsonStr)
    }
    if action.dismissSheet {
      onDismissSheet?(action.eventJson != nil && action.eventJson != .null)
    }
    if let sid = action.openSheet {
      if let onOpenSheet { onOpenSheet(sid) } else { activeSheetId = sid }
    }
  }
}

extension View {
  func dengControlID(_ id: String, disabled: Bool = false, takesTap: Bool = true) -> some View {
    #if DENGUI_IOS_CAPTURE && targetEnvironment(simulator)
    accessibilityIdentifier((takesTap ? "dengui:" : "dengui-input:") + id)
    #else
    accessibilityIdentifier(id)
      #if DENGUI_SEMANTIC_PROBE && os(macOS)
      .background(DengControlFrame(id: id, disabled: disabled, takesTap: takesTap).allowsHitTesting(false))
      #endif
    #endif
  }
}

private struct DengNavigationView: View {
  let routes: DengUiDestinations
  let style: DengUiStyle
  let palette: DengUiPalette
  let scale: CGFloat
  let resolveText: (String, [String: String]) -> String
  let onTrigger: (DengUiAction) -> Void
  @Environment(\.dengReduceMotion) private var reduceMotion

  let accessory: (DengUiItem) -> AnyView
  @State private var expanded = false

  @ViewBuilder private var custom: some View {
    if let tree = routes.section.checkedComposition {
      DengNodeView(node: tree, items: routes.section.items, resolve: resolveText,
                   activate: { expanded = false; onTrigger($0) }, selectedRoute: routes.spec.selected) { item in
        if case .button(let button) = item, routes.spec.destinations?.contains(button.id) == true {
          return AnyView(destination(button))
        }
        return accessory(item)
      }
    }
  }

  var body: some View {
    if routes.spec.style == "menu" {
      Button(routes.title.resolve(resolveText)) { expanded.toggle() }
        .frame(minHeight: 44)
        .popover(isPresented: $expanded) {
          ScrollView {
            if routes.section.composition != nil {
              custom
            } else {
              VStack { ForEach(routes.buttons, id: \.id) { destination($0) } }
            }
          }
          .frame(idealWidth: 320, idealHeight: 360).padding()
        }
    } else {
      bar
    }
  }

  private var bar: some View {
    ScrollViewReader { proxy in
      Group {
        if routes.section.composition != nil {
          if routes.rail {
            ScrollView { custom }.frame(width: CGFloat(routes.spec.railWidth))
          } else {
            custom.fixedSize(horizontal: false, vertical: true)
          }
        } else if routes.rail {
          ScrollView(.vertical) {
            VStack(spacing: 4) {
              ForEach(routes.buttons, id: \.id) { destination($0) }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, CGFloat(style.inset))
          }
          .frame(width: CGFloat(routes.spec.railWidth))
        } else {
          ScrollView(.horizontal) {
            HStack(spacing: 4) {
              ForEach(routes.buttons, id: \.id) { item in
                destination(item)
                  .containerRelativeFrame(.horizontal) { width, _ in
                    let count = CGFloat(routes.buttons.count)
                    return max(64 * max(scale, 1), (width - 4 * (count - 1)) / count)
                  }
              }
            }
          }
          .fixedSize(horizontal: false, vertical: true)
          .padding(.horizontal, 8)
          .padding(.vertical, 6)
        }
      }
      .scrollBounceBehavior(.basedOnSize)
      .background(Color(rgb: palette.surface))
      .accessibilityElement(children: .contain)
      .accessibilityLabel(routes.title.resolve(resolveText))
      .onChange(of: routes.spec.selected, initial: true) { _, id in
        proxy.scrollTo(id, anchor: .center)
      }
    }
  }

  private func destination(_ item: DengUiButton) -> some View {
    let selected = item.id == routes.spec.selected
    let title = item.label.resolve(resolveText)
    let rail = routes.spec.style != "rail" && (routes.rail || routes.spec.style == "top" || routes.spec.style == "menu")
    let layout = rail ? AnyLayout(HStackLayout(spacing: 10)) : AnyLayout(VStackLayout(spacing: 3))
    return Button {
      expanded = false
      onTrigger(item.action)
    } label: {
      layout {
        if let icon = item.icon {
          DengIconView(icon: icon, size: 18 * scale)
            .font(.body)
            .frame(width: 20 * scale, height: 20 * scale)
            .accessibilityHidden(true)
        }
        Text(title)
          .font(rail ? .body : .footnote)
          .fontWeight(selected ? .bold : .medium)
          .lineLimit(2)
          .multilineTextAlignment(rail ? .leading : .center)
          .fixedSize(horizontal: false, vertical: true)
      }
      .padding(.horizontal, rail ? 14 : 6)
      .padding(.vertical, rail ? 8 : 6)
      .frame(maxWidth: routes.section.composition == nil ? .infinity : nil,
             minHeight: rail ? 48 : 54, alignment: rail ? .leading : .center)
      .foregroundStyle(Color(rgb: selected ? palette.surface : palette.muted))
      .background(selected ? Color(rgb: palette.accent) : Color.clear,
                  in: RoundedRectangle(cornerRadius: min(16, CGFloat(style.radius))))
      .contentShape(Rectangle())
      .animation(reduceMotion || style.motion_ms == 0 ? nil :
        .easeOut(duration: Double(style.motion_ms) / 1000), value: selected)
    }
    .buttonStyle(.plain)
    .disabled(item.disabled)
    .accessibilityLabel(title)
    .accessibilityAddTraits(selected ? .isSelected : [])
    .dengControlID(item.id, disabled: item.disabled)
    .id(item.id)
  }
}

private struct DengSemanticActionControl<Label: View>: View {
  let action: DengUiAction
  let role: ButtonRole?
  let disabled: Bool
  let onTrigger: (DengUiAction) -> Void
  @ViewBuilder let label: () -> Label

  var body: some View {
    Button(role: role) {
      onTrigger(action)
    } label: {
      label()
    }
    .disabled(disabled)
  }
}

#if os(macOS)
// AppKit can replace the fill of a prominent button in an inactive
// window. Keep the app's foreground and fill paired for styled cards.
private struct DengPrimaryButtonStyle: ButtonStyle {
  let palette: DengUiPalette
  @Environment(\.isEnabled) private var enabled

  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .padding(.horizontal, 14)
      .frame(minHeight: 32)
      .background(Color(rgb: palette.accent), in: Capsule())
      .contentShape(Capsule())
      .opacity(!enabled ? 0.45 : configuration.isPressed ? 0.78 : 1)
  }
}
#endif

// Measure the styled control with an unconstrained height, then offer it
// the entire outer target. SwiftUI subtracts its own glass insets before
// proposing space to the flexible label.
private struct DengButtonLayout: Layout {
  let minimum: CGFloat?

  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    let natural = subviews[0].sizeThatFits(.init(width: proposal.width, height: nil))
    return CGSize(width: natural.width, height: max(minimum ?? 0, natural.height))
  }

  func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
    subviews[0].place(at: bounds.origin, anchor: .topLeading, proposal: ProposedViewSize(bounds.size))
  }
}

// Keep the original action, accessibility name and hit target even when
// a composition supplies a passive label or transparency is disabled.
struct DengThemedButton: View {
  let button: DengUiButton
  let look: DengButtonLook
  let resolve: (String, [String: String]) -> String
  let activate: (DengUiAction) -> Void
  var customLabel: AnyView? = nil
  @Environment(\.dengButtonPalette) private var palette
  @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

  private var supportsGlass: Bool {
    #if compiler(>=6.2)
    if #available(iOS 26.0, macOS 26.0, *) { return true }
    #endif
    return false
  }

  var body: some View {
    let surface = look.surface(role: button.role, supportsGlass: supportsGlass,
                               reduceTransparency: reduceTransparency)
    let title = button.label.resolve(resolve)
    let radius = CGFloat(min(512, max(0, look.radius ?? 512)))
    let minimum = look.min_height.map { CGFloat(min(512, max(44, $0))) }
    let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
    let accent = button.role == .destructive ? Color.red : palette.map { Color(rgb: $0.accent) } ?? Color.accentColor
    let onAccent = button.role == .destructive ? Color.white : palette.map { Color(rgb: $0.surface) } ?? Color.white
    let control = DengSemanticActionControl(action: button.action,
      role: button.role == .destructive ? .destructive : nil,
      disabled: button.disabled, onTrigger: activate) {
      Group {
        if let customLabel {
          customLabel
        } else {
          HStack(spacing: 6) {
            if let icon = button.icon { DengIconView(icon: icon, size: 16) }
            Text(verbatim: title)
          }
        }
      }
      .foregroundStyle(surface == .filled || surface == .glassProminent ? onAccent : accent)
      .lineLimit(nil)
      .fixedSize(horizontal: false, vertical: true)
      .frame(minWidth: 44, maxWidth: .infinity, maxHeight: .infinity)
      .contentShape(Rectangle())
    }
    .accessibilityLabel(Text(verbatim: title))
    .dengControlID(button.id, disabled: button.disabled)
    DengButtonLayout(minimum: minimum) {
      #if compiler(>=6.2)
      if #available(iOS 26.0, macOS 26.0, *), surface == .glassProminent {
        control.buttonStyle(.glassProminent).buttonBorderShape(.roundedRectangle(radius: radius))
      } else if #available(iOS 26.0, macOS 26.0, *), surface == .glass {
        control.buttonStyle(.glass).buttonBorderShape(.roundedRectangle(radius: radius))
      } else {
        solid(control, surface, shape, accent)
      }
      #else
      solid(control, surface, shape, accent)
      #endif
    }
    .tint(accent)
  }

  private func solid(_ control: some View, _ surface: DengButtonLook.Surface,
                     _ shape: RoundedRectangle, _ accent: Color) -> some View {
    control.buttonStyle(.plain)
      .frame(minHeight: 44)
      .background(surface == .filled ? accent : Color.clear, in: shape)
      .overlay { shape.strokeBorder(surface == .outlined ? accent : Color.clear) }
      .opacity(button.disabled ? 0.45 : 1)
  }
}

private struct DengSemanticButtonView: View {
  let button: DengUiButton
  let fullWidth: Bool
  let resolveText: (String, [String: String]) -> String
  let onTrigger: (DengUiAction) -> Void
  var palette: DengUiPalette? = nil

  private func labelColor(_ palette: DengUiPalette) -> Color {
    switch button.role {
    case .primary: return Color(rgb: palette.surface)
    case .secondary: return Color(rgb: palette.ink)
    case .plain: return Color(rgb: palette.accent)
    case .destructive: return .red
    }
  }

  // Borderless SwiftUI buttons otherwise shrink their hit region to the
  // text line, even inside a card with generous outer padding.
  private var borderlessMinimum: CGFloat {
    #if os(macOS)
    return 32
    #else
    return 48
    #endif
  }

  var body: some View {
    let role: ButtonRole? = button.role == .destructive ? .destructive : nil
    let control = DengSemanticActionControl(
      action: button.action,
      role: role,
      disabled: button.disabled,
      onTrigger: onTrigger
    ) {
      let label = HStack(spacing: 6) {
        if let icon = button.icon {
          DengIconView(icon: icon, size: 16)
        }
        Text(button.label.resolve(resolveText))
          .lineLimit(palette == nil ? 1 : nil)
          .multilineTextAlignment(.center)
      }
      .frame(maxWidth: fullWidth ? .infinity : nil)
      #if os(macOS)
      // Keep full-width card actions as easy to hit as their touch counterparts.
      // Inline controls retain AppKit's compact sizing.
      .frame(minHeight: palette != nil && fullWidth ? 44 : nil)
      #endif
      // A styled card sets a foreground higher in the view tree. Override
      // it here so the native prominent button keeps a legible label.
      if let palette {
        if button.role == .destructive || button.role == .plain {
          label
            .foregroundStyle(labelColor(palette))
            .frame(minWidth: borderlessMinimum, minHeight: borderlessMinimum)
            .contentShape(Rectangle())
        } else {
          label.foregroundStyle(labelColor(palette))
        }
      } else {
        label
      }
    }
    .dengControlID(button.id, disabled: button.disabled)

    switch button.role {
    case .primary:
      #if os(macOS)
      if let palette {
        control.buttonStyle(DengPrimaryButtonStyle(palette: palette))
      } else {
        control.buttonStyle(.borderedProminent).buttonBorderShape(.capsule).controlSize(.large)
      }
      #else
      control
        .buttonStyle(.borderedProminent)
        .buttonBorderShape(.capsule)
        .controlSize(.large)
      #endif
    case .secondary:
      control
        .buttonStyle(.bordered)
        .buttonBorderShape(.capsule)
        .controlSize(.large)
    case .destructive, .plain:
      if palette != nil {
        control
          .buttonStyle(.borderless)
          .controlSize(.large)
          .opacity(button.disabled ? 0.45 : 1)
      } else {
        control
      }
    }
  }
}

// Only compare resolved presentation data. A resolver can return different
// text for the same key after a locale change. Custom avatars and live values
// stay on the regular render path. Confirmation text is resolved by the parent.
struct DengRowInput: Equatable {
  let item: DengUiItem
  let labels: [DengUiText: String]

  init?(_ item: DengUiItem, resolve: (String, [String: String]) -> String) {
    var labels: [DengUiText: String] = [:]
    func include(_ text: DengUiText?) {
      guard let text, case .key(let key, let args) = text, labels[text] == nil else { return }
      labels[text] = resolve(key, args)
    }
    switch item {
    case .row(_, let title, let subtitle, let value, _, _, let accessory, _, _, let actions):
      include(title)
      include(subtitle)
      include(value)
      if case .badge(let badge) = accessory { include(badge) }
      for btn in actions { include(btn.label) }
    case .textField(_, let title, _, let placeholder, _, _, _, _, _, _, _, let error):
      include(title)
      include(placeholder)
      include(error)
    case .toggle(_, let title, let subtitle, _, _):
      include(title)
      include(subtitle)
    case .picker(_, let title, _, _, let options):
      include(title)
      for option in options { include(option.label) }
    case .slider(_, let title, _, _, _, _, let label, _):
      include(title)
      include(label)
    case .datePicker(_, let title, _, _, _, _, _):
      include(title)
    case .menu(_, let title, _, _, let actions):
      include(title)
      for btn in actions { include(btn.label) }
    case .searchPicker(_, let title, _, let options, let placeholder, _, _):
      include(title)
      include(placeholder)
      for opt in options {
        include(opt.label)
        include(opt.detail)
      }
    case .table(_, let title, let columns, let rows, _, _):
      include(title)
      for col in columns { include(col.title) }
      for row in rows {
        for cell in row.cells { include(cell) }
      }
    case .banner(let banner):
      include(banner.text)
      if banner.retryAction != nil { include(banner.retryLabel ?? .key("app.retry", [:])) }
    case .button(let button):
      include(button.label)
    case .progress, .graphic, .divider:
      return nil
    }
    self.item = item
    self.labels = labels
  }

  func resolve(_ key: String, _ args: [String: String]) -> String {
    labels[.key(key, args)] ?? key
  }
}

// Retain only the action channel, never a closure over a previous screen.
// The current presenter handles events and confirmation synchronously.
@MainActor
private final class DengRowActions: Equatable {
  let events = PassthroughSubject<DengUiAction, Never>()
  nonisolated static func == (lhs: DengRowActions, rhs: DengRowActions) -> Bool { lhs === rhs }
}

private struct DengResolvedRow: View, Equatable {
  let input: DengRowInput
  let palette: DengUiPalette?
  let actions: DengRowActions

  var body: some View {
    DengSemanticItemRow(item: input.item, resolveText: input.resolve, avatarView: nil,
                        onTrigger: actions.events.send, palette: palette, isCard: palette != nil)
  }
}

private extension DengUiItem {
  var drawsRowInsets: Bool {
    switch self {
    case .row: true
    default: false
    }
  }
}

private struct DengSlotNavigationTitleModifier: ViewModifier {
  let fallback: DengUiText
  let resolveText: (String, [String: String]) -> String
  @Environment(\.dengSlots) private var slots

  func body(content: Content) -> some View {
    let active = slots?.titleCell.title ?? fallback
    content.navigationTitle(active.resolve(resolveText))
  }
}

private struct DengSlotTitleTextView: View {
  let fallback: DengUiText
  let resolveText: (String, [String: String]) -> String
  @Environment(\.dengSlots) private var slots

  var body: some View {
    let active = slots?.titleCell.title ?? fallback
    Text(active.resolve(resolveText))
  }
}

private struct DengProgress: View {
  let id: String
  let title: String
  let fallbackLabel: DengUiText
  let fallbackCompleted: Int32?
  let total: Int32
  let resolveText: (String, [String: String]) -> String
  let motion: DengUiMotion?
  let palette: DengUiPalette?
  @Environment(\.dengReduceMotion) private var reduceMotion
  @Environment(\.dengSlots) private var slots
  @Environment(\.dengResolveText) private var envResolve

  var body: some View {
    let cell = slots?.cell(for: id)
    let activeCompleted: Int32? = slots != nil ? cell?.progressCompleted : fallbackCompleted
    let activeLabel = (cell?.progressLabel ?? fallbackLabel)
    let resolver = envResolve?.resolve ?? resolveText
    let label = activeLabel.resolve(resolver)
    let fraction = activeCompleted.map { Double($0) / Double(total) }
    let name = Text(title)
    let status = Text(label).monospacedDigit()
      .foregroundStyle(palette.map { Color(rgb: $0.muted) } ?? .secondary)
    VStack(alignment: .leading, spacing: 8) {
      ViewThatFits(in: .horizontal) {
        HStack(spacing: 12) {
          name.fixedSize()
          Spacer(minLength: 0)
          status.fixedSize()
        }
        VStack(alignment: .leading, spacing: 4) {
          name
          status
        }
      }
      if let fraction {
        ProgressView(value: fraction)
          .progressViewStyle(.linear)
          .animation(reduceMotion ? nil : motion?.animation, value: fraction)
      } else if reduceMotion || (palette != nil && motion == nil) {
        Capsule().fill(.tint.opacity(0.18)).frame(height: 5)
      } else {
        ProgressView().progressViewStyle(.linear)
      }
    }
    .accessibilityRepresentation {
      ProgressView(value: fraction) { Text(title) }
        .accessibilityIdentifier(id)
        .accessibilityValue(Text(label))
    }
  }
}

private struct DengFocusTargetModifier: ViewModifier {
  let id: String
  var focused: FocusState<Bool>.Binding
  let onBlur: (() -> Void)?
  @Environment(\.dengFocusRelay) private var focusRelay

  private func scheduleFocus() {
    Task { @MainActor in
      await Task.yield()
      focused.wrappedValue = true
    }
  }

  func body(content: Content) -> some View {
    content
      .onAppear {
        if focusRelay?.consumeIfMatching(id) == true {
          scheduleFocus()
        }
      }
      .onReceive(focusRelay?.requests ?? DengFocusRelay.noopRequests) { req in
        if req.id == id {
          focusRelay?.markConsumed(req)
          scheduleFocus()
        }
      }
      .onChange(of: focused.wrappedValue) { _, isFocused in
        focusRelay?.setFocused(id, isFocused)
        if !isFocused { onBlur?() }
      }
      .onDisappear {
        focusRelay?.setFocused(id, false)
      }
  }
}

private struct DengSearchBar: View {
  let search: DengUiSearch
  let palette: DengUiPalette?
  let resolveText: (String, [String: String]) -> String
  let onEdit: @MainActor (String) -> Void
  let onSubmit: @MainActor (DengUiAction) -> Void
  @FocusState private var focused: Bool
  @State private var draft: String?

  private var textBinding: Binding<String> {
    Binding(
      get: { draft ?? search.value },
      set: { next in
        let single = next.replacingOccurrences(of: "\r", with: "").replacingOccurrences(of: "\n", with: "")
        draft = single
        if single != search.value {
          onEdit(single)
        }
      }
    )
  }

  var body: some View {
    let prompt = (search.placeholder ?? .key("app.search", [:])).resolve(resolveText)
    let visible = draft ?? search.value
    let accent = palette.map { Color(rgb: $0.accent) } ?? .accentColor
    HStack(spacing: 8) {
      Image(systemName: "magnifyingglass")
        .foregroundStyle(palette.map { Color(rgb: $0.muted) } ?? .secondary)
        .accessibilityHidden(true)
      TextField(prompt, text: textBinding, prompt: Text(prompt))
        .labelsHidden()
        .textFieldStyle(.plain)
        .focused($focused)
        .disabled(search.disabled)
        .onSubmit {
          if let action = search.onSubmit, !search.disabled {
            onSubmit(action)
          }
        }
        .accessibilityLabel(Text(prompt))
        .dengControlID(search.id, disabled: search.disabled, takesTap: false)
        .modifier(DengFocusTargetModifier(id: search.id, focused: $focused) {
          draft = nil
        })
      if !visible.isEmpty && !search.disabled {
        Button {
          draft = ""
          onEdit("")
        } label: {
          Image(systemName: "xmark.circle.fill")
            .foregroundStyle(palette.map { Color(rgb: $0.muted) } ?? .secondary)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(resolveText("app.done", [:]))
      }
    }
    .padding(.horizontal, 12)
    .padding(.vertical, 9)
    .background {
      if let palette {
        RoundedRectangle(cornerRadius: 12, style: .continuous)
          .fill(Color(rgb: palette.surface))
      } else {
        RoundedRectangle(cornerRadius: 12, style: .continuous)
          .fill(Color.primary.opacity(0.06))
      }
    }
    .overlay {
      RoundedRectangle(cornerRadius: 12, style: .continuous)
        .strokeBorder(focused ? accent : Color.primary.opacity(0.12), lineWidth: focused ? 2 : 1)
        .allowsHitTesting(false)
    }
    .onChange(of: search.value) { _, _ in draft = nil }
  }
}

// Keep the native editor for selection, dictation and marked text. The
// surrounding fill also accepts a tap, including outside the text line.
private struct DengEditor: View {
  let id: String
  let label: String
  let placeholder: String?
  let minLines: Int
  let maxLines: Int
  let accent: Color
  var secure = false
  var keyboard: DengUiKeyboard = .default
  var submitLabel: DengUiSubmitLabel = .default
  var hasError = false
  var onSubmit: (@MainActor () -> Void)? = nil
  @Binding var value: String
  @FocusState private var focused: Bool
  @State private var draft: String?

  // SwiftUI can read the binding again before the next page snapshot
  // reaches this row. Echo the latest edit immediately in that interval.
  private var text: Binding<String> {
    Binding(
      get: { draft ?? value },
      set: { next in
        draft = next
        value = next
      }
    )
  }

  #if os(macOS)
  private var editorInset: CGFloat { 8 }
  private var placeholderInset: CGFloat { 0 }
  private var minimumHeight: CGFloat { minLines > 1 ? 48 : 32 }
  #else
  private var editorInset: CGFloat { 0 }
  private var placeholderInset: CGFloat { 8 }
  private var minimumHeight: CGFloat { minLines > 1 ? 64 : 48 }
  #endif

  @ViewBuilder private var input: some View {
    let visible = draft ?? value
    if maxLines > 1 {
      // TextEditor owns the whole hit region. Measure at the editor's
      // inset, including a trailing empty line, without an extra AX node.
      Text(verbatim: visible.isEmpty || visible.hasSuffix("\n") ? visible + " " : visible)
        .lineLimit(minLines...maxLines)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, minHeight: minimumHeight)
        .hidden().accessibilityHidden(true)
        .overlay {
          TextEditor(text: text)
            .scrollContentBackground(.hidden)
            .focused($focused)
            .accessibilityLabel(Text(label))
            .overlay(alignment: .topLeading) {
              if visible.isEmpty, let placeholder {
                Text(placeholder).lineLimit(1).foregroundStyle(.secondary)
                  .padding(.top, placeholderInset).padding(.horizontal, 5)
                  .allowsHitTesting(false).accessibilityHidden(true)
              }
            }
            .padding(.horizontal, 7)
            .padding(.vertical, editorInset)
        }
        .font(.body)
    } else if secure {
      SecureField(label, text: text, prompt: placeholder.map { Text($0) })
        .focused($focused)
        .labelsHidden()
        .accessibilityLabel(Text(label))
        .textFieldStyle(.plain)
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(minHeight: 48)
        .modifier(DengSubmitModifier(submitLabel: submitLabel, onSubmit: onSubmit))
    } else {
      TextField(label, text: text, prompt: placeholder.map { Text($0) })
        .focused($focused)
        .labelsHidden()
        .accessibilityLabel(Text(label))
        .textFieldStyle(.plain)
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(minHeight: 48)
        .modifier(DengKeyboardModifier(keyboard: keyboard))
        .modifier(DengSubmitModifier(submitLabel: submitLabel, onSubmit: onSubmit))
    }
  }

  private var styled: some View {
    input
      .background {
        RoundedRectangle(cornerRadius: 10)
          .fill(.primary.opacity(0.055))
          .contentShape(Rectangle())
          .onTapGesture { focused = true }
      }
      .overlay {
        RoundedRectangle(cornerRadius: 10)
          .strokeBorder(hasError ? Color.red : (focused ? accent : Color.primary.opacity(0.15)), lineWidth: (focused || hasError) ? 2 : 1)
          .allowsHitTesting(false)
      }
  }

  @ViewBuilder private var field: some View {
    #if os(macOS)
    if maxLines == 1 {
      if secure {
        SecureField(label, text: text, prompt: placeholder.map { Text($0) })
          .labelsHidden()
          .accessibilityLabel(Text(label))
          .textFieldStyle(.roundedBorder)
          .focused($focused)
          .modifier(DengSubmitModifier(submitLabel: submitLabel, onSubmit: onSubmit))
      } else {
        TextField(label, text: text, prompt: placeholder.map { Text($0) })
          .labelsHidden()
          .accessibilityLabel(Text(label))
          .textFieldStyle(.roundedBorder)
          .focused($focused)
          .modifier(DengSubmitModifier(submitLabel: submitLabel, onSubmit: onSubmit))
      }
    } else {
      styled
    }
    #else
    styled
    #endif
  }

  var body: some View {
    field
      .onChange(of: value) { draft = nil }
      .modifier(DengFocusTargetModifier(id: id, focused: $focused) {
        draft = nil
      })
  }
}

struct DengSemanticItemRow: View {
  let item: DengUiItem
  @Environment(\.dengLabels) private var labels
  let resolveText: (String, [String: String]) -> String
  let avatarView: ((String, DengUiIcon?) -> AnyView)?
  let onTrigger: (DengUiAction) -> Void
  var palette: DengUiPalette? = nil
  var motion: DengUiMotion? = nil
  var isCard = false

  @Environment(\.dynamicTypeSize) private var typeSize

  var body: some View {
    #if DENGUI_SEMANTIC_PROBE
    let _ = DengSemanticProbe.rowBodies[item.listIdentity, default: 0] += 1
    #endif
    switch item {
    case .row(let id, let title, let subtitle, let value, let icon, let tone, let accessory, let disabled, let action, let actions):
      let base = Group {
        if let action {
          DengSemanticActionControl(
            action: action,
            role: tone == .destructive ? .destructive : nil,
            disabled: disabled,
            onTrigger: onTrigger
          ) {
            rowLabel(id: id, title, subtitle, value, icon, tone, accessory)
              .contentShape(Rectangle())
          }
          .buttonStyle(.plain)
          .dengControlID(id, disabled: disabled)
        } else {
          rowLabel(id: id, title, subtitle, value, icon, tone, accessory == .empty ? nil : accessory)
        }
      }
      if !actions.isEmpty && !disabled {
        base
          .contextMenu { rowActionButtons(actions) }
          .swipeActions(edge: .trailing, allowsFullSwipe: false) { rowActionButtons(actions) }
      } else {
        base
      }

    case .textField(let id, let title, let value, let placeholder, let disabled, let minLines, let maxLines,
                        let secure, let keyboard, let submitLabel, let onSubmit, let error):
      DengSlotTextFieldLeaf(
        id: id,
        title: title,
        fallbackValue: value,
        placeholder: placeholder,
        disabled: disabled,
        minLines: minLines,
        maxLines: maxLines,
        secure: secure,
        keyboard: keyboard,
        submitLabel: submitLabel,
        fallbackError: error,
        accent: palette.map { Color(rgb: $0.accent) } ?? .accentColor,
        resolveText: resolveText,
        onCommit: { next in if let action = item.edit(next) { onTrigger(action) } },
        onSubmit: onSubmit.map { act in { @MainActor in onTrigger(act) } }
      )
    case .searchPicker(let id, let title, let selected, let options, let placeholder, let clearable, let disabled):
      DengSlotSearchPickerLeaf(
        id: id,
        title: title,
        fallbackSelected: selected,
        options: options,
        placeholder: placeholder,
        clearable: clearable,
        disabled: disabled,
        resolveText: resolveText,
        onSelect: { value in if let action = item.choiceEdit(value) { onTrigger(action) } }
      )
    case .table(let id, let title, let columns, let rows, let sort, let striped):
      DengDataTableView(
        id: id,
        title: title,
        columns: columns,
        rows: rows,
        sort: sort,
        striped: striped,
        resolveText: resolveText,
        onSort: { col, dir in if let act = item.sortEdit(column: col, direction: dir) { onTrigger(act) } },
        onRow: onTrigger
      )
    case .toggle(let id, let title, let subtitle, let checked, let action):
      DengSlotToggleLeaf(
        id: id,
        title: title,
        subtitle: subtitle,
        fallbackChecked: checked,
        resolveText: resolveText,
        onToggle: { onTrigger(action) }
      )

    case .picker(let id, let title, let style, let selected, let options):
      let selectionBinding = Binding<String>(
        get: { selected },
        set: { nextVal in
          if let opt = options.first(where: { $0.value == nextVal }), nextVal != selected {
            onTrigger(opt.action)
          }
        }
      )
      Group {
        let picker = Picker(title.resolve(resolveText), selection: selectionBinding) {
          ForEach(options, id: \.value) { opt in
            Text(opt.label.resolve(resolveText)).tag(opt.value)
          }
        }
        .dengControlID(id, takesTap: false)
        if style == .segmented && (!typeSize.isAccessibilitySize || palette == nil) {
          VStack(alignment: .leading, spacing: 8) {
            if palette != nil { Text(title.resolve(resolveText)).font(.body) }
            picker.pickerStyle(.segmented).labelsHidden()
          }
        } else if palette != nil {
          // Prefer one line only when both localized strings fit at their
          // natural width. Keep the same native picker for the stacked form.
          ViewThatFits(in: .horizontal) {
            if !typeSize.isAccessibilitySize {
              HStack {
                Text(title.resolve(resolveText)).fixedSize()
                Spacer()
                picker.pickerStyle(.menu).labelsHidden().fixedSize()
              }
            }
            VStack(alignment: .leading, spacing: 6) {
              Text(title.resolve(resolveText))
              picker.pickerStyle(.menu).labelsHidden()
            }
          }
        } else {
          picker.pickerStyle(.menu)
        }
      }

    case .banner(let banner):
      HStack(spacing: 8) {
        Label {
          Text(banner.text.resolve(resolveText))
        } icon: {
          if let icon = banner.icon {
            DengIconView(icon: icon, size: 15)
          }
        }
        .font(.footnote)
        .foregroundStyle(banner.tone.color(in: palette))
        Spacer(minLength: 8)
        if let retry = banner.retryAction {
          Button {
            onTrigger(retry)
          } label: {
            Text(banner.retryLabel?.resolve(resolveText) ?? labels?.retry ?? resolveText("app.retry", [:]))
              #if os(iOS)
              .frame(minWidth: 44, minHeight: 44)
              .contentShape(Rectangle())
              #endif
          }
          .dengControlID(banner.id)
          .font(.footnote.weight(.semibold))
        }
      }

    case .progress(let id, let title, let label, let completed, let total):
      DengProgress(id: id, title: title.resolve(resolveText), fallbackLabel: label,
                   fallbackCompleted: completed, total: total,
                   resolveText: resolveText, motion: motion, palette: palette)

    case .graphic(let g):
      DengGraphic(graphic: g, title: g.title.resolve(resolveText), summary: g.summary.resolve(resolveText),
                  muted: palette.map { Color(rgb: $0.muted) } ?? .secondary, motion: motion,
                  onTrigger: onTrigger)

    case .slider(let id, let title, let value, let minVal, let maxVal, let step, let label, let disabled):
      DengSliderControl(
        id: id,
        title: title,
        fallbackValue: value,
        minVal: minVal,
        maxVal: maxVal,
        step: step,
        fallbackLabel: label,
        disabled: disabled,
        palette: palette,
        resolveText: resolveText,
        onCommit: { next in if let action = item.sliderEdit(next) { onTrigger(action) } }
      )

    case .datePicker(let id, let title, let value, let mode, let minStr, let maxStr, let disabled):
      DengSlotDatePickerLeaf(
        id: id,
        title: title,
        fallbackValue: value,
        mode: mode,
        minStr: minStr,
        maxStr: maxStr,
        disabled: disabled,
        resolveText: resolveText,
        onCommit: { formatted in if let action = item.dateEdit(formatted) { onTrigger(action) } }
      )

    case .menu(let id, let title, let icon, let disabled, let actions):
      Menu {
        rowActionButtons(actions)
      } label: {
        HStack(spacing: 10) {
          if let icon {
            DengIconView(icon: icon, size: 18)
          }
          Text(title.resolve(resolveText))
          Spacer(minLength: 8)
          Image(systemName: "chevron.up.chevron.down")
            .font(.caption)
            .foregroundStyle(palette.map { Color(rgb: $0.muted) } ?? .secondary)
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .contentShape(Rectangle())
      }
      .disabled(disabled)
      .dengControlID(id, disabled: disabled)

    case .button(let btn):
      if let look = btn.look {
        DengThemedButton(button: btn, look: look, resolve: resolveText, activate: onTrigger)
      } else {
        DengSemanticButtonView(
          button: btn,
          fullWidth: palette != nil,
          resolveText: resolveText,
          onTrigger: onTrigger,
          palette: palette
        )
      }

    case .divider:
      Divider()
    }
  }

  @ViewBuilder
  private func rowActionButtons(_ actions: [DengUiButton]) -> some View {
    ForEach(actions, id: \.id) { btn in
      Button(role: btn.role == .destructive ? .destructive : nil) {
        onTrigger(btn.action)
      } label: {
        if let icon = btn.icon {
          Label { Text(btn.label.resolve(resolveText)) } icon: { DengIconView(icon: icon, size: 16) }
        } else {
          Text(btn.label.resolve(resolveText))
        }
      }
      .disabled(btn.disabled)
    }
  }

  fileprivate static func parseDate(_ raw: String, mode: DengUiDateMode) -> Date? {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.calendar = Calendar(identifier: .gregorian)
    formatter.dateFormat = switch mode {
    case .date: "yyyy-MM-dd"
    case .time: "HH:mm"
    case .dateTime: "yyyy-MM-dd'T'HH:mm"
    }
    return formatter.date(from: raw)
  }

  fileprivate static func formatDate(_ date: Date, mode: DengUiDateMode) -> String {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.calendar = Calendar(identifier: .gregorian)
    formatter.dateFormat = switch mode {
    case .date: "yyyy-MM-dd"
    case .time: "HH:mm"
    case .dateTime: "yyyy-MM-dd'T'HH:mm"
    }
    return formatter.string(from: date)
  }

  // Keep all the insets inside the button label. The same card has the
  // same hit target whether it lives in a grid or a paged list.
  private func rowLabel(id: String, _ title: DengUiText, _ subtitle: DengUiText?, _ value: DengUiText?,
                        _ icon: DengUiIcon?, _ tone: DengUiTone,
                        _ accessory: DengUiAccessory?) -> some View {
    let muted = palette.map { Color(rgb: $0.muted) } ?? Color.secondary
    return HStack(spacing: 12) {
      if let icon {
        DengIconView(icon: icon, size: 18)
          .font(.body)
          .foregroundStyle((tone == .default ? DengUiTone.accent : tone).color(in: palette))
          .frame(width: 36, height: 36)
          .background(Color.secondary.opacity(0.12), in: Circle())
      }
      DengSlotRowHeadingLeaf(
        id: id,
        fallbackTitle: title,
        fallbackSubtitle: subtitle,
        titleColor: tone.color(in: palette),
        mutedColor: muted,
        resolveText: resolveText
      )
      Spacer(minLength: 8)
      DengSlotRowValueLeaf(
        id: id,
        fallbackValue: value,
        mutedColor: muted,
        resolveText: resolveText
      )
      if let accessory { accessoryView(accessory) }
    }
    .padding(.horizontal, isCard ? 16 : 0)
    .padding(.vertical, isCard ? 14 : 0)
    .frame(minHeight: isCard ? 52 : nil)
  }

  @ViewBuilder
  private func accessoryView(_ accessory: DengUiAccessory) -> some View {
    switch accessory {
    case .empty:
      EmptyView()
    case .chevron:
      Image(systemName: "chevron.forward")
        .font(.footnote.weight(.semibold))
        .foregroundStyle(DengUiTone.secondary.color(in: palette))
    case .checkmark:
      Image(systemName: "checkmark.circle.fill")
        .foregroundStyle(DengUiTone.accent.color(in: palette))
    case .badge(let t):
      Text(t.resolve(resolveText))
        .font(.footnote.weight(.semibold))
        .foregroundStyle(palette.map { Color(rgb: $0.muted) } ?? .secondary)
    }
  }
}

private struct DengSlotRowHeadingLeaf: View {
  let id: String
  let fallbackTitle: DengUiText
  let fallbackSubtitle: DengUiText?
  let titleColor: Color
  let mutedColor: Color
  let resolveText: (String, [String: String]) -> String
  @Environment(\.dengSlots) private var slots
  @Environment(\.dengResolveText) private var envResolve

  var body: some View {
    let cell = slots?.cell(for: id)
    let resolver = envResolve?.resolve ?? resolveText
    let activeTitle = cell?.title ?? fallbackTitle
    let activeSub: DengUiText? = slots != nil ? cell?.subtitle : fallbackSubtitle
    VStack(alignment: .leading, spacing: 2) {
      Text(activeTitle.resolve(resolver))
        .foregroundStyle(titleColor)
      if let activeSub {
        Text(activeSub.resolve(resolver))
          .font(.subheadline)
          .foregroundStyle(mutedColor)
      }
    }
  }
}

private struct DengSlotRowValueLeaf: View {
  let id: String
  let fallbackValue: DengUiText?
  let mutedColor: Color
  let resolveText: (String, [String: String]) -> String
  @Environment(\.dengSlots) private var slots
  @Environment(\.dengResolveText) private var envResolve

  var body: some View {
    let cell = slots?.cell(for: id)
    let resolver = envResolve?.resolve ?? resolveText
    let activeValue: DengUiText? = slots != nil ? cell?.valueText : fallbackValue
    if let activeValue {
      Text(activeValue.resolve(resolver))
        .font(.subheadline)
        .foregroundStyle(mutedColor)
        .multilineTextAlignment(.trailing)
    }
  }
}

private struct DengKeyboardModifier: ViewModifier {
  let keyboard: DengUiKeyboard

  func body(content: Content) -> some View {
    #if os(iOS)
    switch keyboard {
    case .default: content
    case .email: content.keyboardType(.emailAddress).textInputAutocapitalization(.never).autocorrectionDisabled()
    case .number: content.keyboardType(.numberPad)
    case .decimal: content.keyboardType(.decimalPad)
    case .phone: content.keyboardType(.phonePad)
    case .url: content.keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
    }
    #else
    content
    #endif
  }
}

private struct DengSubmitModifier: ViewModifier {
  let submitLabel: DengUiSubmitLabel
  let onSubmit: (@MainActor () -> Void)?

  @ViewBuilder func body(content: Content) -> some View {
    let labeled: some View = Group {
      switch submitLabel {
      case .default: content
      case .done: content.submitLabel(.done)
      case .next: content.submitLabel(.next)
      case .go: content.submitLabel(.go)
      case .search: content.submitLabel(.search)
      case .send: content.submitLabel(.send)
      }
    }
    if let onSubmit {
      labeled.onSubmit { onSubmit() }
    } else {
      labeled
    }
  }
}

private struct DengSlotTextFieldLeaf: View {
  let id: String
  let title: DengUiText
  let fallbackValue: String
  let placeholder: DengUiText?
  let disabled: Bool
  let minLines: Int
  let maxLines: Int
  let secure: Bool
  let keyboard: DengUiKeyboard
  let submitLabel: DengUiSubmitLabel
  let fallbackError: DengUiText?
  let accent: Color
  let resolveText: (String, [String: String]) -> String
  let onCommit: @MainActor (String) -> Void
  let onSubmit: (@MainActor () -> Void)?
  @Environment(\.dengSlots) private var slots

  private var enabledSubmit: (@MainActor () -> Void)? {
    guard !disabled else { return nil }
    return self.onSubmit
  }

  var body: some View {
    let cell = slots?.cell(for: id)
    let activeValue = cell?.stringValue ?? fallbackValue
    let activeError: DengUiText? = (cell?.hasErrorText == true) ? cell?.errorText : fallbackError
    let label = title.resolve(resolveText)
    VStack(alignment: .leading, spacing: 6) {
      Text(label).font(.subheadline).accessibilityHidden(true)
      DengEditor(
        id: id,
        label: label,
        placeholder: placeholder?.resolve(resolveText),
        minLines: minLines,
        maxLines: maxLines,
        accent: accent,
        secure: secure,
        keyboard: keyboard,
        submitLabel: submitLabel,
        hasError: activeError != nil,
        onSubmit: enabledSubmit,
        value: Binding(get: { activeValue }, set: { next in onCommit(next) })
      )
      .disabled(disabled)
      .dengControlID(id, disabled: disabled, takesTap: false)
      if let activeError {
        Text(activeError.resolve(resolveText))
          .font(.caption)
          .foregroundStyle(.red)
          .accessibilityLabel(Text(activeError.resolve(resolveText)))
      }
    }
  }
}

private struct DengSlotSearchPickerLeaf: View {
  let id: String
  let title: DengUiText
  let fallbackSelected: String?
  let options: [DengUiChoice]
  let placeholder: DengUiText?
  let clearable: Bool
  let disabled: Bool
  let resolveText: (String, [String: String]) -> String
  let onSelect: @MainActor (String) -> Void
  @Environment(\.dengSlots) private var slots
  @State private var presented = false

  var body: some View {
    let cell = slots?.cell(for: id)
    let activeSelected: String? = (cell?.hasChoiceValue == true) ? cell?.choiceValue : fallbackSelected
    let selectedChoice = activeSelected.flatMap { sel in options.first { $0.value == sel } }
    let label = title.resolve(resolveText)
    let displayText: String = {
      if let c = selectedChoice {
        let base = c.label.resolve(resolveText)
        if let d = c.detail { return "\(base) · \(d.resolve(resolveText))" }
        return base
      }
      return placeholder?.resolve(resolveText) ?? ""
    }()
    HStack(spacing: 8) {
      Button {
        if !disabled { presented = true }
      } label: {
        HStack {
          Text(label).foregroundStyle(.primary)
          Spacer()
          Text(displayText.isEmpty ? "Select" : displayText)
            .foregroundStyle(selectedChoice == nil ? .secondary : .primary)
            .lineLimit(1)
          Image(systemName: "chevron.right")
            .font(.caption.weight(.semibold))
            .foregroundStyle(.tertiary)
        }
        .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      .disabled(disabled)
      .dengControlID(id, disabled: disabled)
      if clearable, activeSelected != nil, !disabled {
        Button {
          onSelect("")
        } label: {
          Image(systemName: "xmark.circle.fill")
            .foregroundStyle(.secondary)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("Clear"))
      }
    }
    .sheet(isPresented: $presented) {
      DengSearchPickerSheet(
        title: label,
        placeholder: placeholder?.resolve(resolveText) ?? label,
        selected: activeSelected,
        options: options,
        resolveText: resolveText,
        onSelect: { value in
          presented = false
          onSelect(value)
        },
        onClose: { presented = false }
      )
    }
  }
}

private struct DengSearchPickerSheet: View {
  let title: String
  let placeholder: String
  let selected: String?
  let options: [DengUiChoice]
  let resolveText: (String, [String: String]) -> String
  let onSelect: (String) -> Void
  let onClose: () -> Void
  @State private var query = ""

  private var filtered: [DengUiChoice] {
    let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    guard !q.isEmpty else { return options }
    return options.filter { opt in
      let lbl = opt.label.resolve(resolveText).lowercased()
      let dtl = opt.detail?.resolve(resolveText).lowercased() ?? ""
      return lbl.contains(q) || dtl.contains(q) || opt.value.lowercased().contains(q)
    }
  }

  var body: some View {
    NavigationStack {
      VStack(spacing: 0) {
        TextField(placeholder, text: $query)
          .textFieldStyle(.roundedBorder)
          .padding()
        List(filtered, id: \.value) { opt in
          Button {
            onSelect(opt.value)
          } label: {
            HStack(spacing: 10) {
              if let icon = opt.icon {
                DengIconView(icon: icon)
              }
              VStack(alignment: .leading, spacing: 2) {
                Text(opt.label.resolve(resolveText)).foregroundStyle(.primary)
                if let detail = opt.detail {
                  Text(detail.resolve(resolveText)).font(.caption).foregroundStyle(.secondary)
                }
              }
              Spacer()
              if opt.value == selected {
                Image(systemName: "checkmark").foregroundStyle(.tint)
              }
            }
          }
          .buttonStyle(.plain)
        }
      }
      .navigationTitle(title)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button("Done", action: onClose)
        }
      }
    }
    #if os(macOS)
    .frame(minWidth: 360, minHeight: 420)
    #endif
  }
}

private struct DengReorderableSectionList: View {
  let section: DengUiSection
  let palette: DengUiPalette?
  let radius: CGFloat
  let onReorder: (DengUiAction) -> Void
  let renderItem: (DengUiItem) -> AnyView
  @Namespace private var space
  @State private var bounds: [String: CGRect] = [:]
  @GestureState private var drag: (id: String, delta: CGFloat)?

  // Track the finger in section coordinates. The handle moves, but the
  // measured row slots stay fixed, including multiline rows and insets.
  private func reorder(_ id: String) -> some Gesture {
    DragGesture(minimumDistance: 0, coordinateSpace: .named(space))
      .updating($drag) { value, state, _ in
        state = (id, value.translation.height)
      }
      .onEnded { value in
        guard let source = bounds[id] else { return }
        let y = source.midY + value.translation.height
        guard let target = section.items.compactMap(\.itemID).first(where: { candidate in
          guard let rect = bounds[candidate] else { return false }
          return rect.minY <= y && y <= rect.maxY
        }), let action = section.moveAction(from: id, to: target) else { return }
        onReorder(action)
      }
  }

  var body: some View {
    VStack(spacing: 0) {
      ForEach(section.rows, id: \.key) { _, index, item in
        let itemId = item.itemID ?? "idx_\(index)"
        if index > 0 { Divider().padding(.horizontal, 16) }
        HStack(spacing: 8) {
          renderItem(item)
            .frame(maxWidth: .infinity, alignment: .leading)
          Image(systemName: "line.3.horizontal")
            .foregroundStyle(palette.map { Color(rgb: $0.muted) } ?? .secondary)
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
            .highPriorityGesture(reorder(itemId))
            .accessibilityIdentifier("reorder-\(itemId)")
        }
        .padding(.horizontal, item.drawsRowInsets ? 0 : 16)
        .padding(.vertical, item.drawsRowInsets ? 0 : 14)
        .background(palette.map { Color(rgb: $0.surface) } ?? Color.clear)
        .shadow(color: .black.opacity(drag?.id == itemId ? 0.16 : 0), radius: 5)
        .offset(y: drag?.id == itemId ? drag?.delta ?? 0 : 0)
        .zIndex(drag?.id == itemId ? 1 : 0)
        .onGeometryChange(for: CGRect.self) { [space] proxy in
          proxy.frame(in: .named(space))
        } action: { bounds[itemId] = $0 }
        .onDisappear { bounds[itemId] = nil }
      }
    }
    .coordinateSpace(name: space)
    .background(palette.map { Color(rgb: $0.surface) } ?? .clear)
    .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
  }
}

private struct DengDataTableView: View {
  let id: String
  let title: DengUiText
  let columns: [DengUiTableColumn]
  let rows: [DengUiTableRow]
  let sort: DengUiTableSort?
  let striped: Bool
  let resolveText: (String, [String: String]) -> String
  let onSort: (String, DengUiSortDirection) -> Void
  let onRow: (DengUiAction) -> Void

  private func alignment(_ col: DengUiTableColumn) -> Alignment {
    switch col.resolvedAlign {
    case .start: return .leading
    case .center: return .center
    case .end: return .trailing
    }
  }

  var body: some View {
    ScrollView(.horizontal, showsIndicators: true) {
      VStack(alignment: .leading, spacing: 0) {
        HStack(spacing: 0) {
          ForEach(columns, id: \.id) { col in
            let isActive = sort?.column == col.id
            let curDir = isActive ? sort?.direction : nil
            let nextDir: DengUiSortDirection = (curDir == .asc) ? .desc : .asc
            let label = HStack(spacing: 4) {
                Text(col.title.resolve(resolveText))
                if col.isSortable {
                  Image(systemName: curDir == .asc ? "chevron.up" : curDir == .desc ? "chevron.down" : "arrow.up.arrow.down")
                    .font(.caption2)
                }
              }
              .font(.caption.weight(.semibold))
              .foregroundStyle(.secondary)
              .frame(width: CGFloat(col.width ?? 100), alignment: alignment(col))
              .padding(.horizontal, 12)
              .padding(.vertical, 10)
              .frame(minHeight: 44)
              .contentShape(Rectangle())
            if col.isSortable {
              Button { onSort(col.id, nextDir) } label: { label }
                .buttonStyle(.plain)
            } else {
              label
            }
          }
        }
        .background(Color.primary.opacity(0.04))
        Divider()
        ForEach(Array(rows.enumerated()), id: \.element.id) { idx, row in
          let rowContent = HStack(spacing: 0) {
            ForEach(Array(columns.enumerated()), id: \.element.id) { ci, col in
              Text(row.cells[ci].resolve(resolveText))
                .font(.subheadline)
                .monospacedDigit()
                .frame(width: CGFloat(col.width ?? 100), alignment: alignment(col))
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
            }
          }
          .background(striped && idx % 2 == 1 ? Color.primary.opacity(0.025) : Color.clear)
          if let action = row.action {
            Button {
              onRow(action)
            } label: {
              rowContent.contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .dengControlID(row.id, disabled: false)
          } else {
            rowContent
          }
          if idx + 1 < rows.count { Divider() }
        }
      }
    }
    .accessibilityElement(children: .contain)
    .accessibilityLabel(Text(title.resolve(resolveText)))
    .dengControlID(id, disabled: false, takesTap: false)
  }
}

private struct DengSlotToggleLeaf: View {
  let id: String
  let title: DengUiText
  let subtitle: DengUiText?
  let fallbackChecked: Bool
  let resolveText: (String, [String: String]) -> String
  let onToggle: () -> Void
  @Environment(\.dengSlots) private var slots

  var body: some View {
    let activeChecked = slots?.cell(for: id).boolValue ?? fallbackChecked
    let binding = Binding(
      get: { activeChecked },
      set: { next in if next != activeChecked { onToggle() } }
    )
    let label = VStack(alignment: .leading, spacing: 2) {
      Text(title.resolve(resolveText))
      if let sub = subtitle {
        Text(sub.resolve(resolveText))
          .font(.caption)
          .foregroundStyle(.secondary)
      }
    }
    #if os(iOS)
    HStack(spacing: 12) {
      label
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .contentShape(Rectangle())
        .onTapGesture { onToggle() }
        .accessibilityHidden(true)
      Toggle(isOn: binding) { label }
        .labelsHidden()
        .fixedSize()
        .frame(minHeight: 44)
        .dengControlID(id)
    }
    #else
    Toggle(isOn: binding) { label }
      .dengControlID(id)
    #endif
  }
}

@MainActor
private final class DengSliderThrottleBox {
  var onSend: ((Double) -> Void)?
  var lastSynced: Double?
  lazy var throttle = DengSliderThrottle(intervalSeconds: 0.032) { [weak self] value in
    self?.onSend?(value)
  }
}

private struct DengSliderControl: View {
  let id: String
  let title: DengUiText
  let fallbackValue: Double
  let minVal: Double
  let maxVal: Double
  let step: Double
  let fallbackLabel: DengUiText?
  let disabled: Bool
  let palette: DengUiPalette?
  let resolveText: (String, [String: String]) -> String
  let onCommit: (Double) -> Void

  @Environment(\.dengSlots) private var slots
  @Environment(\.dengResolveText) private var envResolve
  @State private var dragging = false
  @State private var localValue: Double?
  @State private var throttleBox = DengSliderThrottleBox()

  var body: some View {
    let cell = slots?.cell(for: id)
    let resolver = envResolve?.resolve ?? resolveText
    let modelValue = cell?.numberValue ?? fallbackValue
    let activeLabel: DengUiText? = slots != nil ? cell?.labelText : fallbackLabel
    let activeValue = dragging ? (localValue ?? modelValue) : modelValue
    let displayValue = activeLabel?.resolve(resolver) ?? Self.formatNumber(activeValue)

    throttleBox.onSend = onCommit
    if !dragging, throttleBox.lastSynced != modelValue {
      throttleBox.lastSynced = modelValue
      throttleBox.throttle.syncExternal(modelValue)
    }

    let binding = Binding<Double>(
      get: { activeValue },
      set: { next in
        localValue = next
        throttleBox.onSend = onCommit
        if dragging {
          throttleBox.throttle.onInput(next)
        } else {
          throttleBox.throttle.flush(next)
        }
      }
    )

    return VStack(alignment: .leading, spacing: 6) {
      HStack {
        Text(title.resolve(resolver))
        Spacer(minLength: 8)
        Text(displayValue)
          .font(.subheadline.monospacedDigit())
          .foregroundStyle(palette.map { Color(rgb: $0.muted) } ?? .secondary)
      }
      if step > 0 && step <= (maxVal - minVal) {
        Slider(value: binding, in: minVal...maxVal, step: step) { editing in
          dragging = editing
          if !editing {
            if let v = localValue {
              throttleBox.onSend = onCommit
              throttleBox.throttle.flush(v)
            }
            localValue = nil
          }
        }
        .disabled(disabled)
        .dengControlID(id, disabled: disabled, takesTap: false)
      } else {
        Slider(value: binding, in: minVal...maxVal) { editing in
          dragging = editing
          if !editing {
            if let v = localValue {
              throttleBox.onSend = onCommit
              throttleBox.throttle.flush(v)
            }
            localValue = nil
          }
        }
        .disabled(disabled)
        .dengControlID(id, disabled: disabled, takesTap: false)
      }
    }
  }

  private static func formatNumber(_ value: Double) -> String {
    value.rounded(.towardZero) == value ? String(Int(value)) : String(format: "%g", value)
  }
}

private struct DengSlotDatePickerLeaf: View {
  let id: String
  let title: DengUiText
  let fallbackValue: String
  let mode: DengUiDateMode
  let minStr: String?
  let maxStr: String?
  let disabled: Bool
  let resolveText: (String, [String: String]) -> String
  let onCommit: (String) -> Void
  @Environment(\.dengSlots) private var slots

  var body: some View {
    let activeValue = slots?.cell(for: id).stringValue ?? fallbackValue
    let fallback = Date()
    let selection = Binding<Date>(
      get: { DengSemanticItemRow.parseDate(activeValue, mode: mode) ?? fallback },
      set: { next in
        let formatted = DengSemanticItemRow.formatDate(next, mode: mode)
        if formatted != activeValue {
          onCommit(formatted)
        }
      }
    )
    let components: DatePickerComponents = switch mode {
    case .date: .date
    case .time: .hourAndMinute
    case .dateTime: [.date, .hourAndMinute]
    }
    let minDate = minStr.flatMap { DengSemanticItemRow.parseDate($0, mode: mode) }
    let maxDate = maxStr.flatMap { DengSemanticItemRow.parseDate($0, mode: mode) }
    datePickerControl(
      title.resolve(resolveText),
      selection: selection,
      minDate: minDate,
      maxDate: maxDate,
      components: components
    )
    .disabled(disabled)
    .dengControlID(id, disabled: disabled, takesTap: false)
  }

  @ViewBuilder
  private func datePickerControl(
    _ title: String,
    selection: Binding<Date>,
    minDate: Date?,
    maxDate: Date?,
    components: DatePickerComponents
  ) -> some View {
    if let minDate, let maxDate, minDate <= maxDate {
      DatePicker(title, selection: selection, in: minDate...maxDate, displayedComponents: components)
    } else if let minDate {
      DatePicker(title, selection: selection, in: minDate..., displayedComponents: components)
    } else if let maxDate {
      DatePicker(title, selection: selection, in: ...maxDate, displayedComponents: components)
    } else {
      DatePicker(title, selection: selection, displayedComponents: components)
    }
  }
}
