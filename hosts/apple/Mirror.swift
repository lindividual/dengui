import SwiftUI
#if os(macOS)
import AppKit
#else
import UIKit
#endif

// Shared Apple semantic mirror. The backend consumes core/protocol-v0.1
// ops and mirrors them as native SwiftUI controls; MoonBit remains the
// owner of model, update, effects and handler identity.
//
// Platform hosts provide sendUIEvent/sendKey/sendInputFocused. macOS calls
// the FFI directly on the main thread; iOS marshals them to its runtime
// thread. Everything below those functions is platform-independent.

// MARK: - MoonBit string interop

func utf16String(_ ptr: UnsafePointer<UInt16>?) -> String {
  guard let ptr else { return "" }
  return String(utf16CodeUnits: ptr, count: moonbitStringLen(ptr))
}

func takeMoonbitString(_ ptr: UnsafePointer<UInt16>?) -> String {
  guard let ptr else { return "" }
  let s = utf16String(ptr)
  moonbit_decref(UnsafeMutablePointer(mutating: ptr))
  return s
}

func makeMoonbitString(_ s: String) -> moonbit_string_t? {
  let units = Array(s.utf16)
  guard let ptr = moonbit_make_string_raw(Int32(units.count)) else { return nil }
  for (i, u) in units.enumerated() { ptr[i] = u }
  return ptr
}

// MARK: - Bundle images

func imageResourceCandidates(_ name: String) -> [(base: String, ext: String)] {
  let ns = name as NSString
  let ext = ns.pathExtension
  if !ext.isEmpty {
    return [(ns.deletingPathExtension, ext)]
  }
  return ["png", "jpg", "jpeg", "heic"].map { (name, $0) }
}

#if os(macOS)
func mirrorBundleImage(named name: String) -> NSImage? {
  if let image = NSImage(named: name) { return image }
  for candidate in imageResourceCandidates(name) {
    if let path = Bundle.main.path(forResource: candidate.base, ofType: candidate.ext),
       let image = NSImage(contentsOfFile: path) {
      return image
    }
  }
  return nil
}
#else
func mirrorBundleImage(named name: String) -> UIImage? {
  if let image = UIImage(named: name) { return image }
  for candidate in imageResourceCandidates(name) {
    if let path = Bundle.main.path(forResource: candidate.base, ofType: candidate.ext),
       let image = UIImage(contentsOfFile: path) {
      return image
    }
  }
  return nil
}
#endif

// MARK: - Mirror tree

// Mirror objects are mutable by design because they decode incremental op
// batches. They are only read and mutated on the main thread.
final class MirrorNode: Identifiable {
  let id: Int32
  var parentId: Int32
  var kind: String
  var key: String
  var props: [[String: Any]]
  var text: String
  var raster: RasterSpecModel?
  var on: [String: Int32]
  var appliedInputSeq: Int64 = 0
  var children: [MirrorNode] = []

  init(id: Int32, parentId: Int32, kind: String, key: String, props: [[String: Any]], text: String, raster: RasterSpecModel?, on: [String: Int32]) {
    self.id = id
    self.parentId = parentId
    self.kind = kind
    self.key = key
    self.props = props
    self.text = text
    self.raster = raster
    self.on = on
  }

  func prop(_ type: String) -> [String: Any]? {
    props.first { ($0["type"] as? String) == type }
  }

  func numberProp(_ type: String, default fallback: Double = 0) -> Double {
    optionalNumberProp(type) ?? fallback
  }

  func optionalNumberProp(_ type: String) -> Double? {
    (prop(type)?["value"] as? NSNumber)?.doubleValue
  }

  func boolProp(_ type: String) -> Bool {
    (prop(type)?["value"] as? NSNumber)?.boolValue ?? false
  }

  func optionalBoolProp(_ type: String) -> Bool? {
    (prop(type)?["value"] as? NSNumber)?.boolValue
  }

  func stringProp(_ type: String) -> String {
    (prop(type)?["value"] as? String) ?? ""
  }

  func colorProp(_ type: String) -> Int32? {
    (prop(type)?["value"] as? NSNumber)?.int32Value
  }

  func sizeProp(_ type: String) -> (String, Double)? {
    guard let size = prop(type)?["size"] as? [String: Any],
          let kind = size["type"] as? String else { return nil }
    return (kind, (size["value"] as? NSNumber)?.doubleValue ?? 0)
  }

  func edgeInsets() -> EdgeInsets {
    let uniform = (prop("padding")?["value"] as? NSNumber)?.doubleValue ?? 0
    func edge(_ type: String) -> CGFloat {
      CGFloat((prop(type)?["value"] as? NSNumber)?.doubleValue ?? uniform)
    }
    return EdgeInsets(
      top: edge("padding-top"),
      leading: edge("padding-leading"),
      bottom: edge("padding-bottom"),
      trailing: edge("padding-trailing")
    )
  }

  func hasPadding() -> Bool {
    prop("padding") != nil || prop("padding-top") != nil ||
      prop("padding-leading") != nil || prop("padding-bottom") != nil ||
      prop("padding-trailing") != nil
  }

  func offsetValue() -> (Double, Double)? {
    guard let value = prop("offset") else { return nil }
    return (
      (value["x"] as? NSNumber)?.doubleValue ?? 0,
      (value["y"] as? NSNumber)?.doubleValue ?? 0
    )
  }
}

private var mirrorInputSequence: Int64 = 0

func nextMirrorInputSequence() -> Int64 {
  mirrorInputSequence += 1
  return mirrorInputSequence
}

// Apply/pull closures cross the iOS runtime boundary before dispatching back
// to the main thread; all MirrorStore state itself remains main-thread confined.
final class MirrorStore: ObservableObject, @unchecked Sendable {
  @Published var revision = 0
  var roots: [MirrorNode] = []
  var nodes: [Int32: MirrorNode] = [:]
  var nativeFrames: [String: CGRect] = [:]
  var nativeFrameRevision = 0
  var nativeFramesViewRevision = 0
  var geometryViewRevision = 0
  var geometryFlushedOutputSeq: Int64 = 0
  var revisionOutputSeqs: [Int: Int64] = [:]
  var onGeometryFlush: ((Int64, Int64) -> Void)?

  private func parseEvents(_ value: Any?) -> [String: Int32] {
    var events: [String: Int32] = [:]
    guard let pairs = value as? [Any] else { return events }
    for pair in pairs {
      guard let parts = pair as? [Any], parts.count == 2,
            let name = parts[0] as? String,
            let id = (parts[1] as? NSNumber)?.int32Value else { continue }
      events[name] = id
    }
    return events
  }

  private func removeSubtree(_ node: MirrorNode) {
    for child in node.children { removeSubtree(child) }
    nodes[node.id] = nil
  }

  private func fadeEnabled(_ props: [[String: Any]]) -> Bool {
    props.contains {
      ($0["type"] as? String) == "fade-transition" &&
        (($0["value"] as? NSNumber)?.boolValue ?? false)
    }
  }

  @discardableResult
  func apply(_ json: String) -> Int64 {
    guard let data = json.data(using: .utf8),
          let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
          let ops = root["ops"] as? [[String: Any]] else { return 0 }
    guard (root["version"] as? NSNumber)?.intValue == 1 else { return 0 }

    var animatesFade = false
    for op in ops {
      guard let kind = op["op"] as? String,
            let id = (op["id"] as? NSNumber)?.int32Value else { continue }
      switch kind {
      case "create":
        let parentId = (op["parent"] as? NSNumber)?.int32Value ?? 0
        let index = max(0, (op["index"] as? NSNumber)?.intValue ?? 0)
        let node = MirrorNode(
          id: id,
          parentId: parentId,
          kind: (op["kind"] as? String) ?? "column",
          key: (op["key"] as? String) ?? "",
          props: (op["props"] as? [[String: Any]]) ?? [],
          text: (op["text"] as? String) ?? "",
          raster: parseRasterSpecModel(op["raster"]),
          on: parseEvents(op["on"])
        )
        nodes[id] = node
        animatesFade = animatesFade || fadeEnabled(node.props)
        if parentId == 0 {
          roots.insert(node, at: min(index, roots.count))
        } else if let parent = nodes[parentId] {
          parent.children.insert(node, at: min(index, parent.children.count))
        }
      case "update":
        guard let node = nodes[id] else { continue }
        node.props = (op["props"] as? [[String: Any]]) ?? []
        animatesFade = animatesFade || fadeEnabled(node.props)
        node.text = (op["text"] as? String) ?? ""
        node.raster = parseRasterSpecModel(op["raster"])
        node.on = parseEvents(op["on"])
      case "remove":
        guard let node = nodes[id] else { continue }
        animatesFade = animatesFade || fadeEnabled(node.props)
        if node.parentId == 0 {
          roots.removeAll { $0.id == id }
        } else if let parent = nodes[node.parentId] {
          parent.children.removeAll { $0.id == id }
        }
        removeSubtree(node)
      case "move":
        guard let node = nodes[id] else { continue }
        let parentId = (op["parent"] as? NSNumber)?.int32Value ?? node.parentId
        let index = max(0, (op["index"] as? NSNumber)?.intValue ?? 0)
        if node.parentId == 0 {
          roots.removeAll { $0.id == id }
        } else if let oldParent = nodes[node.parentId] {
          oldParent.children.removeAll { $0.id == id }
        }
        node.parentId = parentId
        if parentId == 0 {
          roots.insert(node, at: min(index, roots.count))
        } else if let parent = nodes[parentId] {
          parent.children.insert(node, at: min(index, parent.children.count))
        }
      default:
        // Backend contract: unknown ops are ignored, never fatal.
        break
      }
    }
    let batchInputSeq = (root["input_seq"] as? NSNumber)?.int64Value ?? mirrorInputSequence
    for node in nodes.values {
      node.appliedInputSeq = batchInputSeq
    }
    if animatesFade {
      withAnimation(.easeInOut(duration: 0.18)) {
        revision += 1
      }
    } else {
      revision += 1
    }
    let seq = (root["seq"] as? NSNumber)?.int64Value ?? 0
    revisionOutputSeqs[revision] = seq
    for oldRevision in revisionOutputSeqs.keys where oldRevision < revision - 32 {
      revisionOutputSeqs[oldRevision] = nil
    }
    return seq
  }

  func noteGeometryViewRevision(_ viewRevision: Int) {
    guard viewRevision > 0 else { return }
    geometryViewRevision = max(geometryViewRevision, viewRevision)
    guard let outputSeq = revisionOutputSeqs[viewRevision],
          outputSeq > geometryFlushedOutputSeq else { return }
    geometryFlushedOutputSeq = outputSeq
    onGeometryFlush?(outputSeq, Int64(nativeFrameRevision))
  }
}

struct TestIDFrameSnapshot: Equatable {
  let revision: Int
  let frame: CGRect
}

struct TestIDFramePreferenceKey: PreferenceKey {
  static let defaultValue: [String: TestIDFrameSnapshot] = [:]

  static func reduce(value: inout [String: TestIDFrameSnapshot], nextValue: () -> [String: TestIDFrameSnapshot]) {
    value.merge(nextValue()) { _, new in new }
  }
}

struct GeometryFlushPreferenceKey: PreferenceKey {
  static let defaultValue = 0

  static func reduce(value: inout Int, nextValue: () -> Int) {
    value = max(value, nextValue())
  }
}

struct ScrollOffsetPreferenceKey: PreferenceKey {
  static let defaultValue: [Int32: CGFloat] = [:]

  static func reduce(value: inout [Int32: CGFloat], nextValue: () -> [Int32: CGFloat]) {
    value.merge(nextValue()) { _, new in new }
  }
}

struct ScrollViewportPreferenceKey: PreferenceKey {
  static let defaultValue: [Int32: CGFloat] = [:]

  static func reduce(value: inout [Int32: CGFloat], nextValue: () -> [Int32: CGFloat]) {
    value.merge(nextValue()) { _, new in new }
  }
}

// MARK: - Style decoding

func colorValue(_ argb: Int32) -> Color {
  let bits = UInt32(bitPattern: argb)
  return Color(
    .sRGB,
    red: Double((bits >> 16) & 0xff) / 255,
    green: Double((bits >> 8) & 0xff) / 255,
    blue: Double(bits & 0xff) / 255,
    opacity: Double((bits >> 24) & 0xff) / 255
  )
}

func colorAlpha(_ argb: Int32) -> Double {
  Double((UInt32(bitPattern: argb) >> 24) & 0xff) / 255
}

func fontSize(_ node: MirrorNode, default fallback: Double = 15) -> CGFloat {
  CGFloat(node.numberProp("font-size", default: fallback))
}

#if os(macOS)
func materialForBlur(_ radius: Double) -> Material {
  if radius < 8 { return .ultraThinMaterial }
  if radius < 16 { return .thinMaterial }
  if radius < 28 { return .regularMaterial }
  return .thickMaterial
}
#else
func uiContentSizeCategory(_ category: ContentSizeCategory) -> UIContentSizeCategory {
  switch category {
  case .extraSmall: return .extraSmall
  case .small: return .small
  case .medium: return .medium
  case .large: return .large
  case .extraLarge: return .extraLarge
  case .extraExtraLarge: return .extraExtraLarge
  case .extraExtraExtraLarge: return .extraExtraExtraLarge
  case .accessibilityMedium: return .accessibilityMedium
  case .accessibilityLarge: return .accessibilityLarge
  case .accessibilityExtraLarge: return .accessibilityExtraLarge
  case .accessibilityExtraExtraLarge: return .accessibilityExtraExtraLarge
  case .accessibilityExtraExtraExtraLarge: return .accessibilityExtraExtraExtraLarge
  default: return .large
  }
}

struct SemanticFont: ViewModifier {
  @Environment(\.sizeCategory) private var sizeCategory
  let baseSize: CGFloat
  let weight: Font.Weight

  func body(content: Content) -> some View {
    let traits = UITraitCollection(preferredContentSizeCategory: uiContentSizeCategory(sizeCategory))
    let size = UIFontMetrics(forTextStyle: .body).scaledValue(for: baseSize, compatibleWith: traits)
    content.font(.system(size: size, weight: weight))
  }
}

extension View {
  func semanticFont(size: CGFloat, weight: Font.Weight = .regular) -> some View {
    modifier(SemanticFont(baseSize: size, weight: weight))
  }
}
#endif

func horizontalAlignmentValue(_ node: MirrorNode) -> HorizontalAlignment {
  switch node.stringProp("vstack-alignment") {
  case "center": return .center
  case "trailing": return .trailing
  default: return .leading
  }
}

func verticalAlignmentValue(_ node: MirrorNode) -> VerticalAlignment {
  switch node.stringProp("hstack-alignment") {
  case "top": return .top
  case "bottom": return .bottom
  default: return .center
  }
}

func alignmentValue(_ value: String, default fallback: Alignment) -> Alignment {
  switch value {
  case "topLeading": return .topLeading
  case "top": return .top
  case "topTrailing": return .topTrailing
  case "leading": return .leading
  case "center": return .center
  case "trailing": return .trailing
  case "bottomLeading": return .bottomLeading
  case "bottom": return .bottom
  case "bottomTrailing": return .bottomTrailing
  default: return fallback
  }
}

func zstackAlignmentValue(_ node: MirrorNode) -> Alignment {
  alignmentValue(node.stringProp("zstack-alignment"), default: .center)
}

func frameAlignmentValue(_ node: MirrorNode) -> Alignment {
  alignmentValue(node.stringProp("frame-alignment"), default: .center)
}

func semanticRole(_ node: MirrorNode) -> String {
  let explicit = node.stringProp("semantic-role")
  if !explicit.isEmpty { return explicit }
  switch node.kind {
  case "button": return "button"
  case "text-input": return "text-input"
  case "text": return "text"
  case "scroll": return "scroll"
  case "image": return "image"
  default: return "container"
  }
}

func shapeViewportSize(_ node: MirrorNode) -> (CGFloat, CGFloat) {
  let square = CGFloat(node.numberProp("shape-viewport", default: 24))
  guard let rect = node.prop("shape-viewport-size"),
        let width = (rect["width"] as? NSNumber)?.doubleValue,
        let height = (rect["height"] as? NSNumber)?.doubleValue,
        width.isFinite, width > 0,
        height.isFinite, height > 0 else {
    return (square, square)
  }
  return (CGFloat(width), CGFloat(height))
}

func fractionSpan(_ value: Double) -> Int {
  let clamped = min(1, max(0, value))
  return Int((clamped * 1000).rounded())
}

func effectiveFrameMinimum(_ minimum: Double?, maximum: Double?) -> Double? {
  guard let minimum else { return nil }
  let lower = max(0, minimum)
  guard let maximum else { return lower }
  return min(lower, max(0, maximum))
}

func clampedFrameValue(_ value: Double, minimum: Double?, maximum: Double?) -> CGFloat {
  let positive = max(0, value)
  let upper = maximum.map { max(0, $0) }
  let lower = minimum.map { minValue -> Double in
    let raw = max(0, minValue)
    if let upper, raw > upper { return upper }
    return raw
  } ?? 0
  let atLeast = max(positive, lower)
  return CGFloat(upper.map { min(atLeast, $0) } ?? atLeast)
}

func commonView(_ base: AnyView, _ node: MirrorNode, materialBackdrop: Bool = true) -> AnyView {
  var view = base
  if node.hasPadding() {
    view = AnyView(view.padding(node.edgeInsets()))
  }

  var width: CGFloat? = nil
  var height: CGFloat? = nil
  var minWidth: CGFloat? = nil
  var maxWidth: CGFloat? = nil
  var minHeight: CGFloat? = nil
  var maxHeight: CGFloat? = nil
  let explicitMinWidth = node.optionalNumberProp("min-width")
  let explicitMaxWidth = node.optionalNumberProp("max-width")
  let explicitMinHeight = node.optionalNumberProp("min-height")
  let explicitMaxHeight = node.optionalNumberProp("max-height")
  var widthKind = ""
  var heightKind = ""
  if let (kind, value) = node.sizeProp("width") {
    widthKind = kind
    if kind == "px" {
      width = clampedFrameValue(value, minimum: explicitMinWidth, maximum: explicitMaxWidth)
    } else if kind == "fill" {
      maxWidth = explicitMaxWidth.map { CGFloat(max(0, $0)) } ?? .infinity
    }
  }
  if let (kind, value) = node.sizeProp("height") {
    heightKind = kind
    if kind == "px" {
      height = clampedFrameValue(value, minimum: explicitMinHeight, maximum: explicitMaxHeight)
    } else if kind == "fill" {
      maxHeight = explicitMaxHeight.map { CGFloat(max(0, $0)) } ?? .infinity
    }
  }
  if widthKind != "px", let effectiveMinWidth = effectiveFrameMinimum(explicitMinWidth, maximum: explicitMaxWidth) {
    // Fill is a maximum-driven frame in SwiftUI; a minimum still constrains it.
    minWidth = CGFloat(effectiveMinWidth)
  }
  if (widthKind == "" || widthKind == "auto" || widthKind == "fraction"), let explicitMaxWidth {
    maxWidth = CGFloat(max(0, explicitMaxWidth))
  }
  if heightKind != "px", let effectiveMinHeight = effectiveFrameMinimum(explicitMinHeight, maximum: explicitMaxHeight) {
    minHeight = CGFloat(effectiveMinHeight)
  }
  if (heightKind == "" || heightKind == "auto" || heightKind == "fraction"), let explicitMaxHeight {
    maxHeight = CGFloat(max(0, explicitMaxHeight))
  }
  if widthKind == "fraction", let (_, value) = node.sizeProp("width") {
    view = AnyView(
      view.containerRelativeFrame(
        .horizontal,
        count: 1000,
        span: fractionSpan(value),
        spacing: 0,
        alignment: frameAlignmentValue(node)
      )
    )
  }
  if heightKind == "fraction", let (_, value) = node.sizeProp("height") {
    view = AnyView(
      view.containerRelativeFrame(
        .vertical,
        count: 1000,
        span: fractionSpan(value),
        spacing: 0,
        alignment: frameAlignmentValue(node)
      )
    )
  }
  if width != nil || height != nil {
    view = AnyView(view.frame(width: width, height: height, alignment: frameAlignmentValue(node)))
  }
  if minWidth != nil || maxWidth != nil || minHeight != nil || maxHeight != nil {
    view = AnyView(
      view.frame(
        minWidth: minWidth,
        maxWidth: maxWidth,
        minHeight: minHeight,
        maxHeight: maxHeight,
        alignment: frameAlignmentValue(node)
      )
    )
  }

  #if os(macOS)
  // Inside an overlay the siblings behind are blurred directly (see
  // OverlayChildren); a Material would wash them out to flat gray.
  let blurRadius = materialBackdrop ? node.numberProp("backdrop-blur") : 0
  #else
  let blurRadius = 0.0
  #endif
  let explicitBackground = node.colorProp("background").flatMap { colorAlpha($0) > 0 ? $0 : nil }
  if blurRadius > 0 || explicitBackground != nil {
    let radius = CGFloat(node.numberProp("corner-radius"))
    let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
    var layers: [AnyView] = []
    #if os(macOS)
    if blurRadius > 0 {
      layers.append(AnyView(shape.fill(materialForBlur(blurRadius))))
    }
    #endif
    if let bg = explicitBackground {
      layers.append(AnyView(shape.fill(colorValue(bg))))
    }
    let background: AnyView
    if layers.count == 1 {
      background = layers[0]
    } else if layers.count > 1 {
      background = AnyView(ZStack {
        layers[0]
        layers[1]
      })
    } else {
      background = AnyView(EmptyView())
    }
    view = AnyView(view.background(background))
  }

  if let handler = node.on["hover"] {
    view = AnyView(
      view.onHover { inside in
        sendUIEvent(handler, inside ? "true" : "false")
      }
    )
  }

  // Container clicks are semantic hit areas in their own right, independent
  // of whether the container happens to have a visible fill. Child controls
  // still win hit testing because they are closer to the hit point.
  if node.kind != "button", let handler = node.on["click"] {
    view = AnyView(
      view
        .contentShape(Rectangle())
        .onTapGesture { sendUIEvent(handler, "") }
        .environment(\.denguiInteractive, true)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { sendUIEvent(handler, "") }
    )
  }

  let role = semanticRole(node)
  if role == "header" {
    view = AnyView(view.accessibilityAddTraits(.isHeader))
  }
  if node.stringProp("semantic-state") == "selected" {
    view = AnyView(view.accessibilityAddTraits(.isSelected))
  }

  let testId = node.stringProp("test-id")
  if !testId.isEmpty {
    view = AnyView(view.accessibilityIdentifier(testId))
  }
  let label = node.stringProp("accessibility-label")
  if !label.isEmpty {
    view = AnyView(view.accessibilityLabel(Text(label)))
  }
  let hint = node.stringProp("accessibility-hint")
  if !hint.isEmpty {
    view = AnyView(view.accessibilityHint(Text(hint)))
  }
  // Offset is a post-layout translation of the complete styled node. It does
  // not reserve space or move siblings.
  if let (dx, dy) = node.offsetValue(), dx != 0 || dy != 0 {
    view = AnyView(view.offset(x: CGFloat(dx), y: CGFloat(dy)))
  }
  return view
}

// MARK: - SwiftUI mirror renderer

// Interactive-region context: text inside a click-handled subtree must not
// be selection-hit-testable. On macOS a selection-enabled Text swallows
// clicks entirely (it hit-tests for drag-selection), which makes glyphs
// stacked inside tap areas — the music transport controls — unclickable
// with a real mouse even though the debug bridge's ui_tap still reaches the
// handler. Buttons in browsers behave the same way: their labels are not
// selectable text.
private struct DenguiInteractiveKey: EnvironmentKey {
  static let defaultValue = false
}

extension EnvironmentValues {
  var denguiInteractive: Bool {
    get { self[DenguiInteractiveKey.self] }
    set { self[DenguiInteractiveKey.self] = newValue }
  }
}

struct MirrorChildren: View {
  let node: MirrorNode
  let revision: Int

  var body: some View {
    ForEach(node.children) { child in
      MirrorNodeView(node: child, revision: revision)
    }
  }
}

#if os(macOS)
/// Overlay layers stack back to front; a layer with `backdrop-blur`
/// blurs every layer behind it, so the strength is the real radius.
struct OverlayChildren: View {
  let node: MirrorNode
  let revision: Int
  @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

  var body: some View {
    let children = node.children
    ForEach(Array(children.enumerated()), id: \.element.id) { index, child in
      MirrorNodeView(node: child, revision: revision, materialBackdrop: index == 0)
        .blur(radius: reduceTransparency ? 0 : backdropBlur(above: index, in: children))
    }
  }
}

func backdropBlur(above index: Int, in children: [MirrorNode]) -> CGFloat {
  CGFloat(children[(index + 1)...].map { $0.numberProp("backdrop-blur") }.max() ?? 0)
}
#endif

#if os(iOS)
func uiColorValue(_ argb: Int32) -> UIColor {
  let bits = UInt32(bitPattern: argb)
  return UIColor(
    red: CGFloat((bits >> 16) & 0xff) / 255,
    green: CGFloat((bits >> 8) & 0xff) / 255,
    blue: CGFloat(bits & 0xff) / 255,
    alpha: CGFloat((bits >> 24) & 0xff) / 255
  )
}

func uiKeyboardTypeValue(_ token: String) -> UIKeyboardType {
  switch token {
  case "email": return .emailAddress
  case "numeric": return .numberPad
  case "decimal": return .decimalPad
  case "tel", "phone": return .phonePad
  case "url": return .URL
  default: return .default
  }
}

func uiTextContentTypeValue(_ token: String) -> UITextContentType? {
  switch token {
  case "email": return .emailAddress
  case "username": return .username
  case "one-time-code": return .oneTimeCode
  case "current-password": return .password
  case "new-password": return .newPassword
  default: return nil
  }
}

func uiAutocapitalizationTypeValue(_ token: String) -> UITextAutocapitalizationType {
  switch token {
  case "none": return .none
  case "words": return .words
  case "characters": return .allCharacters
  default: return .sentences
  }
}

struct SemanticUITextField: UIViewRepresentable {
  @Binding var text: String
  let placeholder: String
  let baseSize: CGFloat
  let textColor: Int32?
  let inputMode: String
  let autoComplete: String
  let autoCorrect: Bool?
  let autoCapitalize: String
  let caretHidden: Bool
  let focusDesired: Bool
  let focusToken: Int
  let onInput: (String) -> Void
  let onSubmit: () -> Void
  let onFocus: () -> Void
  @Environment(\.sizeCategory) private var sizeCategory

  final class Coordinator: NSObject, UITextFieldDelegate {
    var parent: SemanticUITextField
    var appliedFocusToken = -1

    init(_ parent: SemanticUITextField) {
      self.parent = parent
    }

    @objc func editingChanged(_ field: UITextField) {
      // Marked text is transient IME state owned by UITextField. It must not
      // cross the semantic bridge as if it were committed user input.
      guard field.markedTextRange == nil else { return }
      let value = field.text ?? ""
      if parent.text != value { parent.text = value }
      parent.onInput(value)
    }

    func textFieldDidBeginEditing(_ field: UITextField) {
      parent.onFocus()
    }

    func textFieldShouldReturn(_ field: UITextField) -> Bool {
      parent.onSubmit()
      return false
    }
  }

  func makeCoordinator() -> Coordinator {
    Coordinator(self)
  }

  func makeUIView(context: Context) -> UITextField {
    let field = UITextField()
    field.borderStyle = .none
    field.delegate = context.coordinator
    field.addTarget(context.coordinator, action: #selector(Coordinator.editingChanged(_:)), for: .editingChanged)
    field.adjustsFontForContentSizeCategory = true
    field.setContentCompressionResistancePriority(.required, for: .vertical)
    return field
  }

  func updateUIView(_ field: UITextField, context: Context) {
    context.coordinator.parent = self
    if let textColor {
      let color = uiColorValue(textColor)
      field.textColor = color
      field.attributedPlaceholder = NSAttributedString(
        string: placeholder,
        attributes: [.foregroundColor: color.withAlphaComponent(CGFloat(colorAlpha(textColor)) * 0.55)]
      )
    } else {
      field.textColor = nil
      field.attributedPlaceholder = nil
      field.placeholder = placeholder
    }
    field.keyboardType = uiKeyboardTypeValue(inputMode)
    field.textContentType = uiTextContentTypeValue(autoComplete)
    field.autocorrectionType = autoCorrect.map { $0 ? .yes : .no } ?? .default
    field.autocapitalizationType = uiAutocapitalizationTypeValue(autoCapitalize)
    field.tintColor = caretHidden ? .clear : nil
    let traits = UITraitCollection(preferredContentSizeCategory: uiContentSizeCategory(sizeCategory))
    let font = UIFont.systemFont(ofSize: baseSize)
    field.font = UIFontMetrics(forTextStyle: .body).scaledFont(for: font, compatibleWith: traits)

    // Never rewrite a composition in progress. If an authoritative reset
    // arrives while IME marked text is active, the next committed value is
    // treated as fresh user input and reconciled through the normal echo path.
    if field.markedTextRange == nil, field.text != text {
      field.text = text
    }

    if context.coordinator.appliedFocusToken != focusToken {
      context.coordinator.appliedFocusToken = focusToken
      applyFocus(field, desired: focusDesired, retries: 20)
    }
  }

  private func applyFocus(_ field: UITextField, desired: Bool, retries: Int) {
    DispatchQueue.main.async {
      if desired == field.isFirstResponder { return }
      if desired && field.window == nil && retries > 0 {
        applyFocus(field, desired: desired, retries: retries - 1)
        return
      }
      if desired {
        field.becomeFirstResponder()
      } else {
        field.resignFirstResponder()
      }
    }
  }
}
#endif

struct InputEcho {
  let seq: Int64
  let text: String
}

struct SemanticTextField: View {
  let node: MirrorNode
  let revision: Int
  @State private var text = ""
  @State private var pendingEchoes: [InputEcho] = []
  @State private var lastAuthoritativeText: String? = nil
  #if os(macOS)
  @FocusState private var focused: Bool
  #else
  @State private var focusDesired = false
  @State private var focusToken = 0
  #endif

  private func handleInput(_ value: String) {
    if (value != node.text || !pendingEchoes.isEmpty), let handler = node.on["input"] {
      let seq = nextMirrorInputSequence()
      pendingEchoes.append(InputEcho(seq: seq, text: value))
      sendUIEvent(handler, value)
    }
  }

  private func syncAuthoritativeValue() {
    // node.text is mutable class state, so keying onChange directly to it is
    // unreliable. Each applied op batch is the authoritative sync point.
    let value = node.text
    let authoritativeChanged = lastAuthoritativeText != Optional(value)
    var reset = false
    if let latestProcessed = pendingEchoes.lastIndex(where: { $0.seq <= node.appliedInputSeq }) {
      if pendingEchoes[latestProcessed].text == value {
        // Acknowledged echo: discard it and every older in-flight echo.
        pendingEchoes.removeFirst(latestProcessed + 1)
      } else {
        reset = true
      }
    } else if authoritativeChanged {
      reset = true
    }
    if reset {
      // Not an acknowledgement of the newest processed echo, so this is an
      // authoritative rejection/reset/transform.
      pendingEchoes.removeAll()
      if value != text { text = value }
    }
    lastAuthoritativeText = value
  }

  var body: some View {
    #if os(macOS)
    TextField(node.stringProp("placeholder"), text: $text)
      .textFieldStyle(.plain)
      .font(.system(size: fontSize(node)))
      .foregroundStyle(node.colorProp("color").map(colorValue) ?? .primary)
      .tint(node.boolProp("caret-hidden") ? Color.clear : nil)
      .focused($focused)
      .onAppear {
        text = node.text
        lastAuthoritativeText = node.text
        focused = node.boolProp("focused")
      }
      .onSubmit {
        if let handler = node.on["submit"] { sendUIEvent(handler, "") }
      }
      .onChange(of: text) { _, value in
        handleInput(value)
      }
      .onChange(of: revision) { _, _ in
        syncAuthoritativeValue()
      }
      .onChange(of: node.boolProp("focused")) { _, desired in
        if desired != focused { focused = desired }
      }
      .onChange(of: focused) { _, isFocused in
        if isFocused { sendInputFocused() }
      }
    #else
    SemanticUITextField(
      text: $text,
      placeholder: node.stringProp("placeholder"),
      baseSize: fontSize(node),
      textColor: node.colorProp("color"),
      inputMode: node.stringProp("input-mode"),
      autoComplete: node.stringProp("auto-complete"),
      autoCorrect: node.optionalBoolProp("auto-correct"),
      autoCapitalize: node.stringProp("auto-capitalize"),
      caretHidden: node.boolProp("caret-hidden"),
      focusDesired: focusDesired,
      focusToken: focusToken,
      onInput: handleInput,
      onSubmit: {
        if let handler = node.on["submit"] { sendUIEvent(handler, "") }
      },
      onFocus: sendInputFocused
    )
    .frame(minHeight: 44)
    // UITextField is vertically flexible as a representable; without an
    // ideal-size constraint SwiftUI may give it the composer row's leftover
    // height instead of its native one-line height.
    .fixedSize(horizontal: false, vertical: true)
    .onAppear {
      text = node.text
      lastAuthoritativeText = node.text
      focusDesired = node.boolProp("focused")
      focusToken += 1
    }
    .onChange(of: revision) { _, _ in
      syncAuthoritativeValue()
    }
    .onChange(of: node.boolProp("focused")) { _, desired in
      focusDesired = desired
      focusToken += 1
    }
    #endif
  }
}

// MARK: - Raster leaves

// Raster commands reuse the core display-list vocabulary, but coordinates are
// relative to the leaf's own authoring viewport. The semantic mirror remains
// responsible for the leaf's frame; this painter never performs layout.
struct RasterCommandModel {
  let kind: String
  let x: Double
  let y: Double
  let w: Double
  let h: Double
  let color: Int32
  let radius: Double
  let text: String
  let size: Double
  let bold: Bool
  let maxW: Double
  let path: String
  let viewport: Double
  let viewportWidth: Double
  let viewportHeight: Double
}

struct RasterSpecModel {
  let viewportWidth: Double
  let viewportHeight: Double
  let commands: [RasterCommandModel]
}

func parseRasterSpecModel(_ value: Any?) -> RasterSpecModel? {
  guard let object = value as? [String: Any],
        let rawCommands = object["commands"] as? [[String: Any]] else { return nil }
  func d(_ v: Any?) -> Double { (v as? NSNumber)?.doubleValue ?? 0 }
  func s(_ v: Any?) -> String { (v as? String) ?? "" }
  let commands = rawCommands.map { command in
    RasterCommandModel(
      kind: s(command["cmd"]),
      x: d(command["x"]),
      y: d(command["y"]),
      w: d(command["w"]),
      h: d(command["h"]),
      color: (command["color"] as? NSNumber)?.int32Value ?? 0,
      radius: d(command["radius"]),
      text: s(command["text"]),
      size: d(command["size"]),
      bold: (command["bold"] as? NSNumber)?.boolValue ?? false,
      maxW: d(command["maxW"]),
      path: s(command["path"]),
      viewport: d(command["viewport"]),
      viewportWidth: d(command["viewport_width"]),
      viewportHeight: d(command["viewport_height"])
    )
  }
  return RasterSpecModel(
    viewportWidth: d(object["viewport_width"]),
    viewportHeight: d(object["viewport_height"]),
    commands: commands
  )
}

private func drawRasterText(_ command: RasterCommandModel, in context: inout GraphicsContext) {
  let weight: Font.Weight = command.bold ? .semibold : .regular
  let lines = command.text.split(separator: "\n", omittingEmptySubsequences: false)
  let lineHeight = max(1, command.size * 1.25)
  for (index, line) in lines.enumerated() {
    let text = Text(String(line))
      .font(.system(size: max(1, command.size), weight: weight))
      .foregroundColor(colorValue(command.color))
    context.draw(
      text,
      at: CGPoint(x: command.x, y: command.y + Double(index) * lineHeight),
      anchor: .topLeading
    )
  }
}

private func drawRasterCommand(_ command: RasterCommandModel, in context: inout GraphicsContext, stack: inout [GraphicsContext]) {
  switch command.kind {
  case "rect":
    let rect = CGRect(x: command.x, y: command.y, width: command.w, height: command.h)
    let radius = max(0, min(command.radius, min(command.w, command.h) / 2))
    context.fill(
      Path(roundedRect: rect, cornerRadius: radius),
      with: .color(colorValue(command.color))
    )
  case "text":
    // v0 raster text supports explicit newlines but not canvas-style word
    // wrapping; raster leaves are intended primarily for vector/pixel visuals.
    drawRasterText(command, in: &context)
  case "shape":
    let rect = CGRect(x: command.x, y: command.y, width: command.w, height: command.h)
    let legacyViewport = max(1, command.viewport)
    let viewportWidth = command.viewportWidth > 0 ? command.viewportWidth : legacyViewport
    let viewportHeight = command.viewportHeight > 0 ? command.viewportHeight : legacyViewport
    let path = VectorShape(
      pathData: command.path,
      viewportWidth: CGFloat(viewportWidth),
      viewportHeight: CGFloat(viewportHeight)
    ).path(in: rect)
    context.fill(path, with: .color(colorValue(command.color)))
  case "clipPush":
    stack.append(context)
    let rect = CGRect(x: command.x, y: command.y, width: command.w, height: command.h)
    context.clip(to: Path(rect))
  case "clipPop":
    if let previous = stack.popLast() { context = previous }
  default:
    break
  }
}

struct RasterLeafView: View {
  let spec: RasterSpecModel

  var body: some View {
    Canvas { context, size in
      guard spec.viewportWidth > 0, spec.viewportHeight > 0 else { return }
      let factor = min(size.width / spec.viewportWidth, size.height / spec.viewportHeight)
      let paintedW = spec.viewportWidth * factor
      let paintedH = spec.viewportHeight * factor
      var raster = context
      raster.clip(to: Path(CGRect(origin: .zero, size: size)))
      raster.translateBy(x: (size.width - paintedW) / 2, y: (size.height - paintedH) / 2)
      raster.scaleBy(x: factor, y: factor)
      var clipStack: [GraphicsContext] = []
      for command in spec.commands {
        drawRasterCommand(command, in: &raster, stack: &clipStack)
      }
    }
  }
}

// The styled text mirror. Selection is a parameter rather than a chained
// modifier because Swift's selectability types are distinct generic
// instances — `.textSelection(.enabled)` cannot be conditional in-line.
func mirrorText(_ node: MirrorNode, selectable: Bool) -> AnyView {
  #if os(macOS)
  let styled = Text(node.text)
    .font(.system(size: fontSize(node), weight: node.boolProp("bold") ? .semibold : .regular))
    .strikethrough(node.boolProp("strikethrough"))
    .foregroundStyle(node.colorProp("color").map(colorValue) ?? .primary)
    .fixedSize(horizontal: false, vertical: true)
  #else
  let styled = Text(node.text)
    .semanticFont(size: fontSize(node), weight: node.boolProp("bold") ? .semibold : .regular)
    .strikethrough(node.boolProp("strikethrough"))
    .foregroundStyle(node.colorProp("color").map(colorValue) ?? .primary)
    .fixedSize(horizontal: false, vertical: true)
  #endif
  if selectable { return AnyView(styled.textSelection(.enabled)) }
  return AnyView(styled)
}

struct MirrorNodeView: View {
  let node: MirrorNode
  let revision: Int
  var materialBackdrop = true
  @Environment(\.denguiInteractive) private var interactive

  private var content: AnyView {
    switch node.kind {
    case "column":
      return AnyView(VStack(alignment: horizontalAlignmentValue(node), spacing: CGFloat(node.numberProp("gap"))) {
        MirrorChildren(node: node, revision: revision)
      })
    case "row":
      return AnyView(HStack(alignment: verticalAlignmentValue(node), spacing: CGFloat(node.numberProp("gap"))) {
        MirrorChildren(node: node, revision: revision)
      })
    case "overlay":
      return AnyView(ZStack(alignment: zstackAlignmentValue(node)) {
        #if os(macOS)
        OverlayChildren(node: node, revision: revision)
        #else
        MirrorChildren(node: node, revision: revision)
        #endif
      })
    case "scroll":
      let anchored = node.boolProp("anchor-bottom")
      let horizontal = node.stringProp("scroll-axis") == "horizontal"
      let scrollSpace = "denguiScroll\(node.id)"
      var scroll = AnyView(
        ScrollView(horizontal ? .horizontal : .vertical) {
          if horizontal {
            HStack(alignment: .top, spacing: CGFloat(node.numberProp("gap"))) {
              MirrorChildren(node: node, revision: revision)
            }
            .frame(maxHeight: .infinity, alignment: .top)
            .background(
              GeometryReader { proxy in
                Color.clear.preference(
                  key: ScrollOffsetPreferenceKey.self,
                  value: [node.id: max(0, -proxy.frame(in: .named(scrollSpace)).minX)]
                )
              }
            )
          } else {
            VStack(alignment: .leading, spacing: 0) {
              // Bottom anchoring is meaningful both before and after overflow:
              // the zero-length spacer hugs short content to the bottom, while
              // defaultScrollAnchor keeps an overflowing scroller pinned there.
              if anchored { Spacer(minLength: 0) }
              MirrorChildren(node: node, revision: revision)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
              GeometryReader { proxy in
                Color.clear.preference(
                  key: ScrollOffsetPreferenceKey.self,
                  value: [node.id: max(0, -proxy.frame(in: .named(scrollSpace)).minY)]
                )
              }
            )
          }
        }
        .coordinateSpace(name: scrollSpace)
      )
      if anchored && !horizontal {
        scroll = AnyView(scroll.defaultScrollAnchor(.bottom))
      }
      return AnyView(
        scroll
          .background(
            GeometryReader { proxy in
              // Viewport fact is visible height on both axes, never the
              // horizontal main-axis width.
              Color.clear.preference(
                key: ScrollViewportPreferenceKey.self,
                value: [node.id: proxy.size.height]
              )
            }
          )
          .onPreferenceChange(ScrollViewportPreferenceKey.self) { heights in
            guard let handler = node.on["viewport"], let height = heights[node.id], height > 0 else { return }
            sendUIEvent(handler, String(Double(height)))
          }
          .onPreferenceChange(ScrollOffsetPreferenceKey.self) { offsets in
            guard let handler = node.on["scroll"], let offset = offsets[node.id] else { return }
            sendUIEvent(handler, String(Double(offset)))
          }
      )
    case "text":
      return mirrorText(node, selectable: !interactive)
    case "button":
      let explicit = node.colorProp("background")
      let transparent = explicit.map { colorAlpha($0) == 0 } ?? false
      let background = explicit.flatMap { colorAlpha($0) > 0 ? colorValue($0) : nil } ?? Color.accentColor
      #if os(macOS)
      return AnyView(
        Button(node.text) {
          if let handler = node.on["click"] { sendUIEvent(handler, "") }
        }
        .buttonStyle(.plain)
        .font(.system(size: 14))
        .foregroundStyle(transparent ? Color.primary : Color.white)
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(transparent ? Color.clear : background)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
      )
      #else
      return AnyView(
        Button(node.text) {
          if let handler = node.on["click"] { sendUIEvent(handler, "") }
        }
        .buttonStyle(.plain)
        .semanticFont(size: 14, weight: .medium)
        .foregroundStyle(transparent ? Color.primary : Color.white)
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(minHeight: 44)
        .background(transparent ? Color.clear : background)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
      )
      #endif
    case "text-input":
      return AnyView(SemanticTextField(node: node, revision: revision))
    case "shape":
      let (viewportWidth, viewportHeight) = shapeViewportSize(node)
      let fill = node.colorProp("color").map(colorValue) ?? Color.primary
      return AnyView(
        VectorShape(
          pathData: node.text,
          viewportWidth: viewportWidth,
          viewportHeight: viewportHeight
        )
        .fill(fill)
      )
    case "raster":
      if let spec = node.raster {
        return AnyView(RasterLeafView(spec: spec))
      }
      return AnyView(Color.clear)
    case "spacer":
      return AnyView(Spacer())
    case "image":
      #if os(macOS)
      if let image = mirrorBundleImage(named: node.text) {
        return AnyView(GeometryReader { proxy in
          Image(nsImage: image)
            .resizable()
            .scaledToFill()
            .frame(width: proxy.size.width, height: proxy.size.height)
            .clipped()
        })
      }
      #else
      if let image = mirrorBundleImage(named: node.text) {
        return AnyView(GeometryReader { proxy in
          Image(uiImage: image)
            .resizable()
            .scaledToFill()
            .frame(width: proxy.size.width, height: proxy.size.height)
            .clipped()
        })
      }
      #endif
      return AnyView(Image(systemName: "photo").frame(width: 40, height: 40))
    default:
      return AnyView(
        Text(node.text.isEmpty ? node.kind : node.text)
          .foregroundStyle(.secondary)
          .frame(maxWidth: .infinity, minHeight: 40)
      )
    }
  }

  var body: some View {
    var view = commonView(content, node, materialBackdrop: materialBackdrop)
    if node.boolProp("fade-transition") {
      view = AnyView(view.transition(.opacity))
    }
    let testId = node.stringProp("test-id")
    if !testId.isEmpty {
      view = AnyView(
        view.background(
          GeometryReader { proxy in
            Color.clear.preference(
              key: TestIDFramePreferenceKey.self,
              value: [testId: TestIDFrameSnapshot(revision: revision, frame: proxy.frame(in: .named("denguiRoot")))]
            )
          }
        )
      )
    }
    return view
  }
}

struct SemanticRootView: View {
  @ObservedObject var store: MirrorStore

  private var rootBackground: Color {
    for root in store.roots {
      if let background = root.colorProp("background"), colorAlpha(background) > 0 {
        return colorValue(background)
      }
    }
    #if os(macOS)
    return Color(nsColor: .windowBackgroundColor)
    #else
    return Color(uiColor: .systemBackground)
    #endif
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      ForEach(store.roots) { node in
        MirrorNodeView(node: node, revision: store.revision)
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    .coordinateSpace(name: "denguiRoot")
    .preference(key: GeometryFlushPreferenceKey.self, value: store.revision)
    .onPreferenceChange(GeometryFlushPreferenceKey.self) { viewRevision in
      store.noteGeometryViewRevision(viewRevision)
    }
    .onPreferenceChange(TestIDFramePreferenceKey.self) { frames in
      store.nativeFrames = frames.mapValues { $0.frame }
      store.nativeFrameRevision += 1
      if let viewRevision = frames.values.map({ $0.revision }).max() {
        store.nativeFramesViewRevision = max(store.nativeFramesViewRevision, viewRevision)
        store.noteGeometryViewRevision(viewRevision)
      }
    }
    #if os(macOS)
    .background(rootBackground)
    #else
    // The content itself remains inside the safe area; only the root fill
    // extends underneath system bars. Without this split an opaque app fill
    // letterboxes differently in light and dark appearances.
    .background(rootBackground.ignoresSafeArea())
    #endif
    .onKeyPress(.escape) {
      sendKey("escape")
      return .handled
    }
    .onKeyPress(phases: .down) { press in
      if press.key == KeyEquivalent("k") && press.modifiers.contains(.command) {
        sendKey("cmd+k")
        return .handled
      }
      return .ignored
    }
  }
}
