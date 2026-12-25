import Foundation
#if canImport(SwiftUI)
import SwiftUI
#endif

public enum DengV3TreeError: Error, Equatable, Sendable {
  case unsupportedVersion(Int)
  case staleRevision(received: Int, current: Int)
  case unknownOp(String)
  case unknownPrimitive(String)
  case reservedRootId
  case duplicateNode(Int)
  case unknownNode(Int)
  case unknownParent(Int)
  case indexOutOfRange(Int)
  case cycleMove(node: Int, parent: Int)
  case invalidPayload(String)
}

public struct DengV3SpringConfig: Codable, Equatable, Hashable, Sendable {
  public let stiffness: Double
  public let damping: Double
  public let mass: Double

  public init(stiffness: Double = 320.0, damping: Double = 28.0, mass: Double = 1.0) {
    self.stiffness = stiffness > 0 ? stiffness : 320.0
    self.damping = damping >= 0 ? damping : 28.0
    self.mass = mass > 0 ? mass : 1.0
  }

  /// Closed-form damped harmonic oscillator matching MoonBit `SpringConfig::evaluate`.
  public func evaluate(from: Double, to: Double, elapsedSec: Double) -> Double {
    if elapsedSec <= 0 { return from }
    let x0 = from - to
    if x0 == 0 { return to }
    let omega0 = sqrt(stiffness / mass)
    let zeta = damping / (2.0 * sqrt(stiffness * mass))
    let displacement: Double
    if zeta < 1.0 {
      let omegaD = omega0 * sqrt(1.0 - zeta * zeta)
      let decay = exp(-zeta * omega0 * elapsedSec)
      displacement = x0 * decay * (cos(omegaD * elapsedSec) + (zeta * omega0 / omegaD) * sin(omegaD * elapsedSec))
    } else if zeta == 1.0 {
      let decay = exp(-omega0 * elapsedSec)
      displacement = x0 * decay * (1.0 + omega0 * elapsedSec)
    } else {
      let root = sqrt(zeta * zeta - 1.0)
      let r1 = -omega0 * (zeta - root)
      let r2 = -omega0 * (zeta + root)
      let c2 = (r1 * x0) / (r1 - r2)
      let c1 = x0 - c2
      displacement = c1 * exp(r1 * elapsedSec) + c2 * exp(r2 * elapsedSec)
    }
    return to + displacement
  }
}

public struct DengV3Semantics: Codable, Equatable, Hashable, Sendable {
  public let role: DengV3SemanticRole
  public let label: String?
  public let hint: String?
  public let value: String?
  public let liveRegion: DengV3LiveRegion
  public let disabled: Bool

  private enum CodingKeys: String, CodingKey {
    case role, label, hint, value
    case liveRegion = "live_region"
    case disabled
  }

  public init(
    role: DengV3SemanticRole = .none,
    label: String? = nil,
    hint: String? = nil,
    value: String? = nil,
    liveRegion: DengV3LiveRegion = .off,
    disabled: Bool = false
  ) {
    self.role = role
    self.label = label
    self.hint = hint
    self.value = value
    self.liveRegion = liveRegion
    self.disabled = disabled
  }

  public init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    self.role = try c.decodeIfPresent(DengV3SemanticRole.self, forKey: .role) ?? .none
    self.label = try c.decodeIfPresent(String.self, forKey: .label)
    self.hint = try c.decodeIfPresent(String.self, forKey: .hint)
    self.value = try c.decodeIfPresent(String.self, forKey: .value)
    self.liveRegion = try c.decodeIfPresent(DengV3LiveRegion.self, forKey: .liveRegion) ?? .off
    self.disabled = try c.decodeIfPresent(Bool.self, forKey: .disabled) ?? false
  }
}

public struct DengV3ContextMenuItem: Codable, Equatable, Hashable, Sendable {
  public let label: String
  public let action: String
  public let destructive: Bool

  public init(label: String, action: String, destructive: Bool = false) {
    self.label = label
    self.action = action
    self.destructive = destructive
  }

  public init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    self.label = try c.decode(String.self, forKey: .label)
    self.action = try c.decode(String.self, forKey: .action)
    self.destructive = try c.decodeIfPresent(Bool.self, forKey: .destructive) ?? false
  }
}

public enum DengV3Modifier: Equatable, Hashable, Sendable, Decodable {
  case padding(top: Double, right: Double, bottom: Double, left: Double)
  case gap(Double)
  case alignItems(DengV3Align)
  case justifyContent(DengV3Justify)
  case width(Double)
  case height(Double)
  case minWidth(Double)
  case maxWidth(Double)
  case flex(Double)
  case background(String)
  case foreground(String)
  case cornerRadius(Double)
  case opacity(Double)
  case fontSize(Double)
  case fontWeight(DengV3FontWeight)
  case maxLines(Int)
  case textAlign(DengV3TextAlign)
  case lineHeight(Double)
  case border(width: Double, color: String)
  case spring(prop: DengV3SpringProp, target: Double, config: DengV3SpringConfig)
  case a11y(DengV3Semantics)
  case testId(String)
  case gradient(angle: Double, colors: [String])
  case material(DengV3MaterialStyle)
  case shadow(elevation: Int)
  case clipCircle
  case clipBounds
  case aspectRatio(Double)
  case imageFit(DengV3ImageFit)
  case safeAreaInset(top: Bool, right: Bool, bottom: Bool, left: Bool)
  case onTap(String)
  case hoverStyle(background: String?, scale: Double?, opacity: Double?, rotate: Double?)
  case pressStyle(scale: Double?, opacity: Double?, rotate: Double?)
  case rotate(Double)
  case presentation(style: DengV3ModalStyle, anchorId: String?)
  case matchedId(String)
  case contextMenu([DengV3ContextMenuItem])
  case draggable(String)
  case dropTarget(String)

  private enum CodingKeys: String, CodingKey {
    case kind, top, right, bottom, left, value, color, width, prop, target, config, semantics, id
    case angle, colors, elevation, action, background, scale, opacity, payload
    case degrees, rotate, style, items
    case anchorId = "anchor_id"
  }

  public init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    let kind = try c.decode(String.self, forKey: .kind)
    switch kind {
    case "padding":
      self = .padding(
        top: try c.decode(Double.self, forKey: .top),
        right: try c.decode(Double.self, forKey: .right),
        bottom: try c.decode(Double.self, forKey: .bottom),
        left: try c.decode(Double.self, forKey: .left)
      )
    case "gap":
      self = .gap(try c.decode(Double.self, forKey: .value))
    case "align_items":
      self = .alignItems(try c.decode(DengV3Align.self, forKey: .value))
    case "justify_content":
      self = .justifyContent(try c.decode(DengV3Justify.self, forKey: .value))
    case "width":
      self = .width(try c.decode(Double.self, forKey: .value))
    case "height":
      self = .height(try c.decode(Double.self, forKey: .value))
    case "min_width":
      self = .minWidth(try c.decode(Double.self, forKey: .value))
    case "max_width":
      self = .maxWidth(try c.decode(Double.self, forKey: .value))
    case "flex":
      self = .flex(try c.decode(Double.self, forKey: .value))
    case "background":
      self = .background(try c.decode(String.self, forKey: .color))
    case "foreground":
      self = .foreground(try c.decode(String.self, forKey: .color))
    case "corner_radius":
      self = .cornerRadius(try c.decode(Double.self, forKey: .value))
    case "opacity":
      self = .opacity(try c.decode(Double.self, forKey: .value))
    case "font_size":
      self = .fontSize(try c.decode(Double.self, forKey: .value))
    case "font_weight":
      self = .fontWeight(try c.decode(DengV3FontWeight.self, forKey: .value))
    case "max_lines":
      self = .maxLines(Int(try c.decode(Double.self, forKey: .value)))
    case "text_align":
      self = .textAlign(try c.decode(DengV3TextAlign.self, forKey: .value))
    case "line_height":
      self = .lineHeight(try c.decode(Double.self, forKey: .value))
    case "border":
      self = .border(
        width: try c.decode(Double.self, forKey: .width),
        color: try c.decode(String.self, forKey: .color)
      )
    case "spring":
      self = .spring(
        prop: try c.decode(DengV3SpringProp.self, forKey: .prop),
        target: try c.decode(Double.self, forKey: .target),
        config: try c.decode(DengV3SpringConfig.self, forKey: .config)
      )
    case "a11y":
      self = .a11y(try c.decode(DengV3Semantics.self, forKey: .semantics))
    case "test_id":
      self = .testId(try c.decode(String.self, forKey: .id))
    case "gradient":
      self = .gradient(
        angle: try c.decodeIfPresent(Double.self, forKey: .angle) ?? 135.0,
        colors: try c.decode([String].self, forKey: .colors)
      )
    case "material":
      self = .material(try c.decode(DengV3MaterialStyle.self, forKey: .value))
    case "shadow":
      self = .shadow(elevation: try c.decode(Int.self, forKey: .elevation))
    case "clip_circle":
      self = .clipCircle
    case "clip_bounds":
      self = .clipBounds
    case "aspect_ratio":
      self = .aspectRatio(try c.decode(Double.self, forKey: .value))
    case "image_fit":
      self = .imageFit(try c.decode(DengV3ImageFit.self, forKey: .value))
    case "safe_area_inset":
      self = .safeAreaInset(
        top: try c.decodeIfPresent(Bool.self, forKey: .top) ?? false,
        right: try c.decodeIfPresent(Bool.self, forKey: .right) ?? false,
        bottom: try c.decodeIfPresent(Bool.self, forKey: .bottom) ?? false,
        left: try c.decodeIfPresent(Bool.self, forKey: .left) ?? false
      )
    case "on_tap":
      self = .onTap(try c.decode(String.self, forKey: .action))
    case "hover_style":
      self = .hoverStyle(
        background: try c.decodeIfPresent(String.self, forKey: .background),
        scale: try c.decodeIfPresent(Double.self, forKey: .scale),
        opacity: try c.decodeIfPresent(Double.self, forKey: .opacity),
        rotate: try c.decodeIfPresent(Double.self, forKey: .rotate)
      )
    case "press_style":
      self = .pressStyle(
        scale: try c.decodeIfPresent(Double.self, forKey: .scale),
        opacity: try c.decodeIfPresent(Double.self, forKey: .opacity),
        rotate: try c.decodeIfPresent(Double.self, forKey: .rotate)
      )
    case "rotate":
      self = .rotate(try c.decode(Double.self, forKey: .degrees))
    case "presentation":
      self = .presentation(
        style: try c.decodeIfPresent(DengV3ModalStyle.self, forKey: .style) ?? .center,
        anchorId: try c.decodeIfPresent(String.self, forKey: .anchorId)
      )
    case "matched_id":
      self = .matchedId(try c.decode(String.self, forKey: .id))
    case "context_menu":
      self = .contextMenu(try c.decodeIfPresent([DengV3ContextMenuItem].self, forKey: .items) ?? [])
    case "draggable":
      self = .draggable(try c.decode(String.self, forKey: .payload))
    case "drop_target":
      self = .dropTarget(try c.decode(String.self, forKey: .action))
    default:
      throw DecodingError.dataCorruptedError(forKey: .kind, in: c, debugDescription: "Unknown modifier: \(kind)")
    }
  }
}

public enum DengV3NodeSpec: Equatable, Hashable, Sendable, Decodable {
  case column
  case row
  case overlay
  case wrap
  case text(String)
  case button(label: String, action: String, disabled: Bool)
  case input(value: String, placeholder: String, action: String, inputKind: DengV3InputKind, disabled: Bool, onSubmit: String)
  case scroll(horizontal: Bool)
  case virtualList(horizontal: Bool, itemExtent: Double, overscan: Int)
  case image(src: String, alt: String)
  case path(d: String, color: String, strokeWidth: Double)
  case modal(open: Bool, onDismiss: String)
  case customSlot(slotKind: String, sliceKey: String)
  case slider(value: Double, min: Double, max: Double, action: String, disabled: Bool)

  private enum CodingKeys: String, CodingKey {
    case kind, text, label, action, disabled, value, placeholder, min, max
    case inputKind = "input_kind"
    case onSubmit = "on_submit"
    case horizontal, src, alt, d, color
    case itemExtent = "item_extent"
    case overscan
    case strokeWidth = "stroke_width"
    case open
    case onDismiss = "on_dismiss"
    case slotKind = "slot_kind"
    case sliceKey = "slice_key"
  }

  public init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    let kind = try c.decode(String.self, forKey: .kind)
    switch kind {
    case "column": self = .column
    case "row": self = .row
    case "overlay": self = .overlay
    case "wrap": self = .wrap
    case "text": self = .text(try c.decodeIfPresent(String.self, forKey: .text) ?? "")
    case "button":
      self = .button(
        label: try c.decodeIfPresent(String.self, forKey: .label) ?? "",
        action: try c.decode(String.self, forKey: .action),
        disabled: try c.decodeIfPresent(Bool.self, forKey: .disabled) ?? false
      )
    case "input":
      self = .input(
        value: try c.decodeIfPresent(String.self, forKey: .value) ?? "",
        placeholder: try c.decodeIfPresent(String.self, forKey: .placeholder) ?? "",
        action: try c.decode(String.self, forKey: .action),
        inputKind: try c.decodeIfPresent(DengV3InputKind.self, forKey: .inputKind) ?? .plain,
        disabled: try c.decodeIfPresent(Bool.self, forKey: .disabled) ?? false,
        onSubmit: try c.decodeIfPresent(String.self, forKey: .onSubmit) ?? ""
      )
    case "scroll":
      self = .scroll(horizontal: try c.decodeIfPresent(Bool.self, forKey: .horizontal) ?? false)
    case "virtual_list":
      self = .virtualList(
        horizontal: try c.decodeIfPresent(Bool.self, forKey: .horizontal) ?? false,
        itemExtent: try c.decodeIfPresent(Double.self, forKey: .itemExtent) ?? 48.0,
        overscan: try c.decodeIfPresent(Int.self, forKey: .overscan) ?? 4
      )
    case "image":
      self = .image(
        src: try c.decodeIfPresent(String.self, forKey: .src) ?? "",
        alt: try c.decodeIfPresent(String.self, forKey: .alt) ?? ""
      )
    case "path":
      self = .path(
        d: try c.decodeIfPresent(String.self, forKey: .d) ?? "",
        color: try c.decodeIfPresent(String.self, forKey: .color) ?? "currentColor",
        strokeWidth: try c.decodeIfPresent(Double.self, forKey: .strokeWidth) ?? 1.5
      )
    case "modal":
      self = .modal(
        open: try c.decodeIfPresent(Bool.self, forKey: .open) ?? false,
        onDismiss: try c.decodeIfPresent(String.self, forKey: .onDismiss) ?? ""
      )
    case "custom_slot":
      self = .customSlot(
        slotKind: try c.decode(String.self, forKey: .slotKind),
        sliceKey: try c.decode(String.self, forKey: .sliceKey)
      )
    case "slider":
      self = .slider(
        value: try c.decodeIfPresent(Double.self, forKey: .value) ?? 0.0,
        min: try c.decodeIfPresent(Double.self, forKey: .min) ?? 0.0,
        max: try c.decodeIfPresent(Double.self, forKey: .max) ?? 1.0,
        action: try c.decode(String.self, forKey: .action),
        disabled: try c.decodeIfPresent(Bool.self, forKey: .disabled) ?? false
      )
    default:
      throw DengV3TreeError.unknownPrimitive(kind)
    }
  }
}

public struct DengV3SnapshotNode: Equatable, Sendable, Decodable {
  public let spec: DengV3NodeSpec
  public let modifiers: [DengV3Modifier]
  public let children: [DengV3SnapshotNode]

  private enum CodingKeys: String, CodingKey {
    case spec, modifiers, children
  }

  public init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    self.spec = try c.decode(DengV3NodeSpec.self, forKey: .spec)
    self.modifiers = try c.decodeIfPresent([DengV3Modifier].self, forKey: .modifiers) ?? []
    self.children = try c.decodeIfPresent([DengV3SnapshotNode].self, forKey: .children) ?? []
  }
}

public enum DengV3TreeOp: Equatable, Sendable, Decodable {
  case mount(id: Int, parent: Int, index: Int, spec: DengV3NodeSpec, modifiers: [DengV3Modifier])
  case updateProps(id: Int, spec: DengV3NodeSpec, modifiers: [DengV3Modifier])
  case move(id: Int, parent: Int, index: Int)
  case remove(id: Int)
  case reset(root: DengV3SnapshotNode)

  private enum CodingKeys: String, CodingKey {
    case op, id, parent, index, spec, modifiers, root
  }

  public init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    let op = try c.decode(String.self, forKey: .op)
    switch op {
    case "mount":
      self = .mount(
        id: try c.decode(Int.self, forKey: .id),
        parent: try c.decode(Int.self, forKey: .parent),
        index: try c.decode(Int.self, forKey: .index),
        spec: try c.decode(DengV3NodeSpec.self, forKey: .spec),
        modifiers: try c.decodeIfPresent([DengV3Modifier].self, forKey: .modifiers) ?? []
      )
    case "update_props":
      self = .updateProps(
        id: try c.decode(Int.self, forKey: .id),
        spec: try c.decode(DengV3NodeSpec.self, forKey: .spec),
        modifiers: try c.decodeIfPresent([DengV3Modifier].self, forKey: .modifiers) ?? []
      )
    case "move":
      self = .move(
        id: try c.decode(Int.self, forKey: .id),
        parent: try c.decode(Int.self, forKey: .parent),
        index: try c.decode(Int.self, forKey: .index)
      )
    case "remove":
      self = .remove(id: try c.decode(Int.self, forKey: .id))
    case "reset":
      self = .reset(root: try c.decode(DengV3SnapshotNode.self, forKey: .root))
    default:
      throw DengV3TreeError.unknownOp(op)
    }
  }
}

enum DengV3AnyJSON: Equatable, Sendable, Decodable {
  case null
  case bool(Bool)
  case int(Int)
  case double(Double)
  case string(String)
  case array([DengV3AnyJSON])
  case object([String: DengV3AnyJSON])

  init(from decoder: Decoder) throws {
    let container = try decoder.singleValueContainer()
    if container.decodeNil() {
      self = .null
    } else if let b = try? container.decode(Bool.self) {
      self = .bool(b)
    } else if let i = try? container.decode(Int.self) {
      self = .int(i)
    } else if let d = try? container.decode(Double.self) {
      self = .double(d)
    } else if let s = try? container.decode(String.self) {
      self = .string(s)
    } else if let arr = try? container.decode([DengV3AnyJSON].self) {
      self = .array(arr)
    } else if let obj = try? container.decode([String: DengV3AnyJSON].self) {
      self = .object(obj)
    } else {
      throw DecodingError.dataCorruptedError(in: container, debugDescription: "Unsupported JSON value")
    }
  }

  func toFoundationObject() -> Any {
    switch self {
    case .null: return NSNull()
    case .bool(let b): return b
    case .int(let i): return i
    case .double(let d): return d
    case .string(let s): return s
    case .array(let arr): return arr.map { $0.toFoundationObject() }
    case .object(let obj):
      var dict: [String: Any] = [:]
      dict.reserveCapacity(obj.count)
      for (k, v) in obj { dict[k] = v.toFoundationObject() }
      return dict
    }
  }
}

public struct DengV3WireMessage: Equatable, Sendable, Decodable {
  public let version: Int
  public let rev: Int
  public let ops: [DengV3TreeOp]
  let rawSlices: [String: DengV3AnyJSON]?
  let effects: [EffectRequestModel]?
  let subOps: [SubOpModel]?
  let cancelledEffects: [Int32]?

  private enum CodingKeys: String, CodingKey {
    case version, rev, ops, slices, effects
    case subOps = "sub_ops"
    case cancelledEffects = "cancelled_effects"
  }

  public init(version: Int, rev: Int, ops: [DengV3TreeOp]) {
    self.version = version
    self.rev = rev
    self.ops = ops
    self.rawSlices = nil
    self.effects = nil
    self.subOps = nil
    self.cancelledEffects = nil
  }

  public init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    self.version = try c.decode(Int.self, forKey: .version)
    self.rev = try c.decode(Int.self, forKey: .rev)
    self.ops = try c.decode([DengV3TreeOp].self, forKey: .ops)
    self.rawSlices = try c.decodeIfPresent([String: DengV3AnyJSON].self, forKey: .slices)
    self.effects = try c.decodeIfPresent([EffectRequestModel].self, forKey: .effects)
    self.subOps = try c.decodeIfPresent([SubOpModel].self, forKey: .subOps)
    self.cancelledEffects = try c.decodeIfPresent([Int32].self, forKey: .cancelledEffects)
  }
}

public struct DengV3NodeRecord: Equatable, Sendable {
  public let id: Int
  public var parent: Int?
  public var children: [Int]
  public var spec: DengV3NodeSpec
  public var modifiers: [DengV3Modifier]
}

@MainActor
final class DengV3NodeCell: ObservableObject {
  @Published var record: DengV3NodeRecord?
  init(_ record: DengV3NodeRecord?) {
    self.record = record
  }
}

@MainActor
public final class DengPrimitiveTreeStore: ObservableObject {
  @Published public private(set) var rev: Int = 0
  @Published public private(set) var nodes: [Int: DengV3NodeRecord] = [
    0: DengV3NodeRecord(id: 0, parent: nil, children: [], spec: .column, modifiers: [])
  ]
  @Published public private(set) var slicesJSON: [String: String] = [:]
  @Published public private(set) var lastHeroTransitionIds: Set<String> = []
  private var nodeCells: [Int: DengV3NodeCell] = [:]

  public var nodeCount: Int { max(0, nodes.count - 1) }

  public init() {}

  func cell(for id: Int) -> DengV3NodeCell {
    if let existing = nodeCells[id] { return existing }
    let created = DengV3NodeCell(nodes[id])
    nodeCells[id] = created
    return created
  }

  public func children(of id: Int = 0) -> [Int] {
    nodes[id]?.children ?? []
  }

  public func node(_ id: Int) -> DengV3NodeRecord? {
    nodes[id]
  }

  public func sliceJSON(_ key: String) -> String? {
    slicesJSON[key]
  }

  public func sliceDictionary(_ key: String) -> [String: Any]? {
    guard let raw = slicesJSON[key], let data = raw.data(using: .utf8) else { return nil }
    return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
  }

  @discardableResult
  public func applyJSON(_ data: Data) throws -> DengV3WireMessage {
    let message = try JSONDecoder().decode(DengV3WireMessage.self, from: data)
    try apply(message)
    if let rawSlices = message.rawSlices {
      var updated = slicesJSON
      var changed = false
      for (key, value) in rawSlices {
        let obj = value.toFoundationObject()
        guard JSONSerialization.isValidJSONObject(obj),
              let encoded = try? JSONSerialization.data(withJSONObject: obj, options: [.sortedKeys]),
              let str = String(data: encoded, encoding: .utf8) else {
          continue
        }
        if updated[key] != str {
          updated[key] = str
          changed = true
        }
      }
      if changed {
        slicesJSON = updated
      }
    }
    return message
  }

  private static func matchedId(in record: DengV3NodeRecord) -> String? {
    for mod in record.modifiers {
      if case .matchedId(let id) = mod, !id.isEmpty {
        return id
      }
    }
    return nil
  }

  public func apply(_ message: DengV3WireMessage) throws {
    guard message.version == DengWireV3Protocol.version else {
      throw DengV3TreeError.unsupportedVersion(message.version)
    }
    guard message.rev > rev else {
      throw DengV3TreeError.staleRevision(received: message.rev, current: rev)
    }

    var shadow = nodes
    for op in message.ops {
      try applyOp(op, to: &shadow)
    }
    let oldNodes = nodes
    var newlyMountedMatchedIds = Set<String>()
    var sourceMatchedIds = Set<String>()
    for (id, rec) in shadow where id != 0 && oldNodes[id] == nil {
      if let mid = Self.matchedId(in: rec) {
        newlyMountedMatchedIds.insert(mid)
      }
    }
    if !newlyMountedMatchedIds.isEmpty {
      for (id, rec) in oldNodes where id != 0 {
        if let mid = Self.matchedId(in: rec), newlyMountedMatchedIds.contains(mid) {
          sourceMatchedIds.insert(mid)
        }
      }
    }
    let heroIds = newlyMountedMatchedIds.intersection(sourceMatchedIds)
    lastHeroTransitionIds = heroIds

    nodes = shadow
    rev = message.rev
    let flushCells = {
      // Localized per-node notification: only cells whose record actually changed publish.
      for (id, cell) in self.nodeCells {
        let next = shadow[id]
        if oldNodes[id] != next {
          cell.record = next
        }
        if next == nil && id != 0 {
          self.nodeCells.removeValue(forKey: id)
        }
      }
    }
    #if canImport(SwiftUI)
    if !heroIds.isEmpty {
      withAnimation(.interpolatingSpring(stiffness: 320, damping: 28)) {
        flushCells()
      }
    } else {
      flushCells()
    }
    #else
    flushCells()
    #endif
  }

  private func applyOp(_ op: DengV3TreeOp, to map: inout [Int: DengV3NodeRecord]) throws {
    switch op {
    case .mount(let id, let parentId, let index, let spec, let modifiers):
      if id <= 0 { throw DengV3TreeError.reservedRootId }
      if map[id] != nil { throw DengV3TreeError.duplicateNode(id) }
      guard var parent = map[parentId] else { throw DengV3TreeError.unknownParent(parentId) }
      guard index >= 0 && index <= parent.children.count else {
        throw DengV3TreeError.indexOutOfRange(index)
      }
      map[id] = DengV3NodeRecord(id: id, parent: parentId, children: [], spec: spec, modifiers: modifiers)
      parent.children.insert(id, at: index)
      map[parentId] = parent

    case .updateProps(let id, let spec, let modifiers):
      if id <= 0 { throw DengV3TreeError.reservedRootId }
      guard var existing = map[id] else { throw DengV3TreeError.unknownNode(id) }
      existing.spec = spec
      existing.modifiers = modifiers
      map[id] = existing

    case .move(let id, let parentId, let index):
      if id <= 0 { throw DengV3TreeError.reservedRootId }
      guard var record = map[id], let oldParentId = record.parent else {
        throw DengV3TreeError.unknownNode(id)
      }
      guard map[parentId] != nil else { throw DengV3TreeError.unknownParent(parentId) }
      var cursor: Int? = parentId
      while let c = cursor, c != 0 {
        if c == id { throw DengV3TreeError.cycleMove(node: id, parent: parentId) }
        cursor = map[c]?.parent
      }
      guard var oldParent = map[oldParentId],
            let oldIdx = oldParent.children.firstIndex(of: id) else {
        throw DengV3TreeError.unknownNode(id)
      }
      oldParent.children.remove(at: oldIdx)
      map[oldParentId] = oldParent
      var targetParent = map[parentId]!
      guard index >= 0 && index <= targetParent.children.count else {
        throw DengV3TreeError.indexOutOfRange(index)
      }
      targetParent.children.insert(id, at: index)
      map[parentId] = targetParent
      record.parent = parentId
      map[id] = record

    case .remove(let id):
      if id <= 0 { throw DengV3TreeError.reservedRootId }
      guard let record = map[id], let parentId = record.parent else {
        throw DengV3TreeError.unknownNode(id)
      }
      if var parent = map[parentId], let idx = parent.children.firstIndex(of: id) {
        parent.children.remove(at: idx)
        map[parentId] = parent
      }
      var stack = [id]
      while let currentId = stack.popLast() {
        if let current = map.removeValue(forKey: currentId) {
          stack.append(contentsOf: current.children)
        }
      }

    case .reset(let rootNode):
      map = [0: DengV3NodeRecord(id: 0, parent: nil, children: [], spec: .column, modifiers: [])]
      var nextId = 1
      func mountSnapshot(_ snap: DengV3SnapshotNode, parentId: Int, index: Int) {
        let assignedId = nextId
        nextId += 1
        map[assignedId] = DengV3NodeRecord(
          id: assignedId,
          parent: parentId,
          children: [],
          spec: snap.spec,
          modifiers: snap.modifiers
        )
        var p = map[parentId]!
        p.children.insert(assignedId, at: index)
        map[parentId] = p
        for (i, child) in snap.children.enumerated() {
          mountSnapshot(child, parentId: assignedId, index: i)
        }
      }
      mountSnapshot(rootNode, parentId: 0, index: 0)
    }
  }
}

#if canImport(SwiftUI)
private func parseHexColor(_ hex: String) -> Color? {
  let clean = hex.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "#", with: "")
  guard clean.count == 6, let val = UInt64(clean, radix: 16) else { return nil }
  let r = Double((val >> 16) & 0xFF) / 255.0
  let g = Double((val >> 8) & 0xFF) / 255.0
  let b = Double(val & 0xFF) / 255.0
  return Color(red: r, green: g, blue: b)
}

private func mapFontWeight(_ w: DengV3FontWeight) -> Font.Weight {
  switch w {
  case .regular: return .regular
  case .medium: return .medium
  case .semibold: return .semibold
  case .bold: return .bold
  }
}

private func mapNativeIconToSFSymbol(_ name: String) -> String {
  switch name {
  case "music.note": return "music.note"
  case "play", "play.fill": return "play.fill"
  case "pause", "pause.fill": return "pause.fill"
  case "heart": return "heart"
  case "heart.fill": return "heart.fill"
  case "queue", "list.plus": return "text.badge.plus"
  case "prev", "backward.fill": return "backward.fill"
  case "next", "forward.fill": return "forward.fill"
  case "search": return "magnifyingglass"
  case "shuffle": return "shuffle"
  case "repeat": return "repeat"
  case "repeat.1": return "repeat.1"
  case "plus": return "plus"
  case "close", "xmark": return "xmark"
  case "check": return "checkmark"
  case "star", "star.fill": return "star.fill"
  case "settings": return "gearshape.fill"
  case "home": return "house.fill"
  default: return name
  }
}

/// Native SwiftUI flow-wrap container matching CSS `display: flex; flex-wrap: wrap`.
private struct DengV3FlowLayout: Layout {
  let spacing: CGFloat

  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    let maxWidth = proposal.width ?? .infinity
    var x: CGFloat = 0
    var y: CGFloat = 0
    var rowHeight: CGFloat = 0
    var usedWidth: CGFloat = 0

    for subview in subviews {
      let size = subview.sizeThatFits(.unspecified)
      if x > 0 && x + spacing + size.width > maxWidth {
        y += rowHeight + spacing
        x = 0
        rowHeight = 0
      }
      if x > 0 { x += spacing }
      x += size.width
      rowHeight = max(rowHeight, size.height)
      usedWidth = max(usedWidth, x)
    }

    let finalWidth = maxWidth.isFinite ? min(maxWidth, max(usedWidth, 0)) : usedWidth
    return CGSize(width: finalWidth, height: y + rowHeight)
  }

  func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
    var x = bounds.minX
    var y = bounds.minY
    var rowHeight: CGFloat = 0

    for subview in subviews {
      let size = subview.sizeThatFits(.unspecified)
      if x > bounds.minX && x + spacing + size.width > bounds.maxX {
        y += rowHeight + spacing
        x = bounds.minX
        rowHeight = 0
      }
      if x > bounds.minX { x += spacing }
      subview.place(at: CGPoint(x: x, y: y), anchor: .topLeading, proposal: ProposedViewSize(size))
      x += size.width
      rowHeight = max(rowHeight, size.height)
    }
  }
}

private func gradientUnitPoints(angleDegrees: Double) -> (UnitPoint, UnitPoint) {
  let rad = (angleDegrees - 90.0) * .pi / 180.0
  let dx = cos(rad) * 0.5
  let dy = sin(rad) * 0.5
  return (UnitPoint(x: 0.5 - dx, y: 0.5 - dy), UnitPoint(x: 0.5 + dx, y: 0.5 + dy))
}

private struct DengV3HoverModifier: ViewModifier {
  let background: Color?
  let scale: CGFloat?
  let opacity: Double?
  let rotate: Double?
  let cornerRadius: CGFloat
  let clipCircle: Bool
  @State private var isHovered = false

  func body(content: Content) -> some View {
    content
      .overlay {
        if isHovered, let bg = background {
          if clipCircle {
            Circle().fill(bg.opacity(0.28)).allowsHitTesting(false)
          } else {
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
              .fill(bg.opacity(0.28))
              .allowsHitTesting(false)
          }
        }
      }
      .scaleEffect(isHovered ? (scale ?? 1.0) : 1.0)
      .opacity(isHovered ? (opacity ?? 1.0) : 1.0)
      .rotationEffect(.degrees(isHovered ? (rotate ?? 0.0) : 0.0))
      .animation(.easeOut(duration: 0.14), value: isHovered)
      .onHover { hovering in isHovered = hovering }
  }
}

private struct DengV3PressModifier: ViewModifier {
  let scale: CGFloat?
  let opacity: Double?
  let rotate: Double?
  @State private var isPressed = false

  func body(content: Content) -> some View {
    content
      .scaleEffect(isPressed ? (scale ?? 1.0) : 1.0)
      .opacity(isPressed ? (opacity ?? 1.0) : 1.0)
      .rotationEffect(.degrees(isPressed ? (rotate ?? 0.0) : 0.0))
      .animation(.easeOut(duration: 0.1), value: isPressed)
      .onLongPressGesture(minimumDuration: 0.5, pressing: { pressing in
        isPressed = pressing
      }, perform: {})
  }
}

/// Lightweight SVG `d` path parser supporting M/m, L/l, H/h, V/v, C/c, S/s, Q/q, Z/z
/// in direct point coordinates for stroked vector graphics and charts.
private struct DengV3SvgPathShape: Shape {
  let d: String

  func path(in rect: CGRect) -> Path {
    var p = Path()
    let sx: CGFloat = 1.0
    let sy: CGFloat = 1.0
    let chars = Array(d)
    var i = 0
    let n = chars.count

    func skipSep() {
      while i < n && (chars[i] == " " || chars[i] == "," || chars[i] == "\n" || chars[i] == "\t") {
        i += 1
      }
    }

    func readNumber() -> CGFloat? {
      skipSep()
      guard i < n else { return nil }
      let start = i
      if chars[i] == "+" || chars[i] == "-" { i += 1 }
      var hasDigits = false
      while i < n && chars[i].isNumber { i += 1; hasDigits = true }
      if i < n && chars[i] == "." {
        i += 1
        while i < n && chars[i].isNumber { i += 1; hasDigits = true }
      }
      if !hasDigits { i = start; return nil }
      if i < n && (chars[i] == "e" || chars[i] == "E") {
        i += 1
        if i < n && (chars[i] == "+" || chars[i] == "-") { i += 1 }
        while i < n && chars[i].isNumber { i += 1 }
      }
      return Double(String(chars[start..<i])).map { CGFloat($0) }
    }

    var cx: CGFloat = 0
    var cy: CGFloat = 0
    var startX: CGFloat = 0
    var startY: CGFloat = 0
    var cmd: Character = "M"
    var lastCubicCtrl: CGPoint? = nil

    while i < n {
      skipSep()
      guard i < n else { break }
      if chars[i].isLetter {
        cmd = chars[i]
        i += 1
      }
      switch cmd {
      case "M", "m":
        guard let x = readNumber(), let y = readNumber() else { return p }
        cx = cmd == "m" ? cx + x : x
        cy = cmd == "m" ? cy + y : y
        startX = cx; startY = cy
        p.move(to: CGPoint(x: rect.minX + cx * sx, y: rect.minY + cy * sy))
        cmd = cmd == "m" ? "l" : "L"
        lastCubicCtrl = nil
      case "L", "l":
        guard let x = readNumber(), let y = readNumber() else { return p }
        cx = cmd == "l" ? cx + x : x
        cy = cmd == "l" ? cy + y : y
        p.addLine(to: CGPoint(x: rect.minX + cx * sx, y: rect.minY + cy * sy))
        lastCubicCtrl = nil
      case "H", "h":
        guard let x = readNumber() else { return p }
        cx = cmd == "h" ? cx + x : x
        p.addLine(to: CGPoint(x: rect.minX + cx * sx, y: rect.minY + cy * sy))
        lastCubicCtrl = nil
      case "V", "v":
        guard let y = readNumber() else { return p }
        cy = cmd == "v" ? cy + y : y
        p.addLine(to: CGPoint(x: rect.minX + cx * sx, y: rect.minY + cy * sy))
        lastCubicCtrl = nil
      case "C", "c":
        guard let x1 = readNumber(), let y1 = readNumber(),
              let x2 = readNumber(), let y2 = readNumber(),
              let x = readNumber(), let y = readNumber() else { return p }
        let rel = cmd == "c"
        let c1x = rel ? cx + x1 : x1; let c1y = rel ? cy + y1 : y1
        let c2x = rel ? cx + x2 : x2; let c2y = rel ? cy + y2 : y2
        let ex = rel ? cx + x : x; let ey = rel ? cy + y : y
        p.addCurve(
          to: CGPoint(x: rect.minX + ex * sx, y: rect.minY + ey * sy),
          control1: CGPoint(x: rect.minX + c1x * sx, y: rect.minY + c1y * sy),
          control2: CGPoint(x: rect.minX + c2x * sx, y: rect.minY + c2y * sy)
        )
        cx = ex; cy = ey
        lastCubicCtrl = CGPoint(x: c2x, y: c2y)
      case "S", "s":
        guard let x2 = readNumber(), let y2 = readNumber(),
              let x = readNumber(), let y = readNumber() else { return p }
        let rel = cmd == "s"
        let c2x = rel ? cx + x2 : x2; let c2y = rel ? cy + y2 : y2
        let ex = rel ? cx + x : x; let ey = rel ? cy + y : y
        let c1x = lastCubicCtrl.map { 2 * cx - $0.x } ?? cx
        let c1y = lastCubicCtrl.map { 2 * cy - $0.y } ?? cy
        p.addCurve(
          to: CGPoint(x: rect.minX + ex * sx, y: rect.minY + ey * sy),
          control1: CGPoint(x: rect.minX + c1x * sx, y: rect.minY + c1y * sy),
          control2: CGPoint(x: rect.minX + c2x * sx, y: rect.minY + c2y * sy)
        )
        cx = ex; cy = ey
        lastCubicCtrl = CGPoint(x: c2x, y: c2y)
      case "Q", "q":
        guard let x1 = readNumber(), let y1 = readNumber(),
              let x = readNumber(), let y = readNumber() else { return p }
        let rel = cmd == "q"
        let c1x = rel ? cx + x1 : x1; let c1y = rel ? cy + y1 : y1
        let ex = rel ? cx + x : x; let ey = rel ? cy + y : y
        p.addQuadCurve(
          to: CGPoint(x: rect.minX + ex * sx, y: rect.minY + ey * sy),
          control: CGPoint(x: rect.minX + c1x * sx, y: rect.minY + c1y * sy)
        )
        cx = ex; cy = ey
        lastCubicCtrl = nil
      case "Z", "z":
        p.closeSubpath()
        cx = startX; cy = startY
        lastCubicCtrl = nil
      default:
        i += 1
      }
    }
    return p
  }
}

private struct DengV3StyleProps {
  var padding: EdgeInsets? = nil
  var gap: CGFloat = 0
  var alignItems: DengV3Align? = nil
  var justifyContent: DengV3Justify? = nil
  var width: CGFloat? = nil
  var height: CGFloat? = nil
  var minWidth: CGFloat? = nil
  var maxWidth: CGFloat? = nil
  var flex: Double? = nil
  var background: Color? = nil
  var foreground: Color? = nil
  var cornerRadius: CGFloat? = nil
  var border: (width: CGFloat, color: Color)? = nil
  var opacity: Double? = nil
  var fontSize: CGFloat? = nil
  var fontWeight: Font.Weight? = nil
  var maxLines: Int? = nil
  var textAlign: TextAlignment? = nil
  var lineHeight: CGFloat? = nil
  var springOpacity: Double? = nil
  var springOffsetX: CGFloat = 0
  var springOffsetY: CGFloat = 0
  var springScale: CGFloat = 1
  var springConfig: DengV3SpringConfig? = nil
  var a11y: DengV3Semantics? = nil
  var testId: String? = nil
  var gradient: (angle: Double, colors: [Color])? = nil
  var material: DengV3MaterialStyle? = nil
  var shadowElevation: Int? = nil
  var clipCircle: Bool = false
  var clipBounds: Bool = false
  var aspectRatio: CGFloat? = nil
  var imageFit: DengV3ImageFit? = nil
  var safeAreaInset: (top: Bool, right: Bool, bottom: Bool, left: Bool)? = nil
  var onTapAction: String? = nil
  var hoverStyle: (background: Color?, scale: CGFloat?, opacity: Double?, rotate: Double?)? = nil
  var pressStyle: (scale: CGFloat?, opacity: Double?, rotate: Double?)? = nil
  var rotate: Double? = nil
  var presentation: (style: DengV3ModalStyle, anchorId: String?)? = nil
  var matchedId: String? = nil
  var contextMenuItems: [DengV3ContextMenuItem]? = nil
  var draggablePayload: String? = nil
  var dropTargetAction: String? = nil

  init(modifiers: [DengV3Modifier]) {
    for mod in modifiers {
      switch mod {
      case .padding(let top, let right, let bottom, let left):
        padding = EdgeInsets(top: top, leading: left, bottom: bottom, trailing: right)
      case .gap(let v):
        gap = CGFloat(v)
      case .alignItems(let a):
        alignItems = a
      case .justifyContent(let j):
        justifyContent = j
      case .width(let w):
        width = CGFloat(w)
      case .height(let h):
        height = CGFloat(h)
      case .minWidth(let w):
        minWidth = CGFloat(w)
      case .maxWidth(let w):
        maxWidth = CGFloat(w)
      case .flex(let f):
        flex = f
      case .background(let hex):
        background = parseHexColor(hex)
      case .foreground(let hex):
        foreground = parseHexColor(hex)
      case .cornerRadius(let r):
        cornerRadius = CGFloat(r)
      case .border(let w, let hex):
        if let c = parseHexColor(hex) {
          border = (CGFloat(w), c)
        }
      case .opacity(let o):
        opacity = o
      case .fontSize(let s):
        fontSize = CGFloat(s)
      case .fontWeight(let w):
        fontWeight = mapFontWeight(w)
      case .maxLines(let n):
        if n > 0 { maxLines = n }
      case .textAlign(let a):
        switch a {
        case .start: textAlign = .leading
        case .center: textAlign = .center
        case .end: textAlign = .trailing
        }
      case .lineHeight(let lh):
        if lh > 0 { lineHeight = CGFloat(lh) }
      case .spring(let prop, let target, let cfg):
        springConfig = cfg
        switch prop {
        case .opacity: springOpacity = target
        case .translateX: springOffsetX = CGFloat(target)
        case .translateY: springOffsetY = CGFloat(target)
        case .scale: springScale = CGFloat(target)
        }
      case .a11y(let sem):
        a11y = sem
      case .testId(let id):
        testId = id
      case .gradient(let angle, let hexes):
        let parsed = hexes.compactMap(parseHexColor)
        if !parsed.isEmpty { gradient = (angle, parsed) }
      case .material(let style):
        material = style
      case .shadow(let elevation):
        shadowElevation = elevation
      case .clipCircle:
        clipCircle = true
      case .clipBounds:
        clipBounds = true
      case .aspectRatio(let ratio):
        if ratio > 0 { aspectRatio = CGFloat(ratio) }
      case .imageFit(let fit):
        imageFit = fit
      case .safeAreaInset(let top, let right, let bottom, let left):
        safeAreaInset = (top, right, bottom, left)
      case .onTap(let action):
        onTapAction = action
      case .hoverStyle(let bg, let scale, let op, let deg):
        hoverStyle = (bg.flatMap(parseHexColor), scale.map { CGFloat($0) }, op, deg)
      case .pressStyle(let scale, let op, let deg):
        pressStyle = (scale.map { CGFloat($0) }, op, deg)
      case .rotate(let deg):
        rotate = deg
      case .presentation(let style, let anchorId):
        presentation = (style, anchorId)
      case .matchedId(let id):
        matchedId = id
      case .contextMenu(let items):
        contextMenuItems = items
      case .draggable(let payload):
        draggablePayload = payload
      case .dropTarget(let action):
        dropTargetAction = action
      }
    }
  }
}

private struct DengV3HeroNamespaceKey: EnvironmentKey {
  static let defaultValue: Namespace.ID? = nil
}

private extension EnvironmentValues {
  var dengV3HeroNamespace: Namespace.ID? {
    get { self[DengV3HeroNamespaceKey.self] }
    set { self[DengV3HeroNamespaceKey.self] = newValue }
  }
}

public struct DengPrimitiveTreeView: View {
  private let store: DengPrimitiveTreeStore
  private let onAction: (String, Int) -> Void
  private let onInput: (String, Int, String) -> Void
  private let customSlotBuilder: ((String, String) -> AnyView)?
  @Namespace private var heroNamespace

  public init(
    store: DengPrimitiveTreeStore,
    onAction: @escaping (String, Int) -> Void,
    onInput: @escaping (String, Int, String) -> Void,
    customSlotBuilder: ((String, String) -> AnyView)? = nil
  ) {
    self.store = store
    self.onAction = onAction
    self.onInput = onInput
    self.customSlotBuilder = customSlotBuilder
  }

  public var body: some View {
    DengV3NodeView(
      store: store,
      cell: store.cell(for: 0),
      inRow: false,
      isRoot: true,
      onAction: onAction,
      onInput: onInput,
      customSlotBuilder: customSlotBuilder
    )
    .environment(\.dengV3HeroNamespace, heroNamespace)
  }
}

private struct DengV3NodeView: View {
  let store: DengPrimitiveTreeStore
  @ObservedObject var cell: DengV3NodeCell
  let inRow: Bool
  let isRoot: Bool
  let onAction: (String, Int) -> Void
  let onInput: (String, Int, String) -> Void
  let customSlotBuilder: ((String, String) -> AnyView)?
  @Environment(\.dengV3HeroNamespace) private var heroNamespace

  var body: some View {
    if isRoot {
      VStack(alignment: .leading, spacing: 0) {
        ForEach(cell.record?.children ?? [], id: \.self) { childId in
          DengV3NodeView(
            store: store,
            cell: store.cell(for: childId),
            inRow: false,
            isRoot: false,
            onAction: onAction,
            onInput: onInput,
            customSlotBuilder: customSlotBuilder
          )
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
    } else if let record = cell.record {
      renderRecord(record)
    }
  }

  private func horizontalAlignment(_ align: DengV3Align?) -> HorizontalAlignment {
    switch align {
    case .center: return .center
    case .end: return .trailing
    case .start, .stretch, .none: return .leading
    }
  }

  private func verticalAlignment(_ align: DengV3Align?) -> VerticalAlignment {
    switch align {
    case .center: return .center
    case .end: return .bottom
    case .start, .stretch, .none: return .top
    }
  }

  private func frameAlignment(_ align: DengV3Align?) -> Alignment {
    switch align {
    case .center: return .center
    case .end: return .trailing
    case .start, .stretch, .none: return .leading
    }
  }

  private func childView(_ cid: Int, inRow: Bool) -> DengV3NodeView {
    DengV3NodeView(
      store: store,
      cell: store.cell(for: cid),
      inRow: inRow,
      isRoot: false,
      onAction: onAction,
      onInput: onInput,
      customSlotBuilder: customSlotBuilder
    )
  }

  private func renderRecord(_ record: DengV3NodeRecord) -> AnyView {
    let id = record.id
    let props = DengV3StyleProps(modifiers: record.modifiers)
    let gap = props.gap

    let base: AnyView
    var fillParentWidth = false
    var isButton = false

    switch record.spec {
    case .column:
      let hAlign = horizontalAlignment(props.alignItems)
      base = AnyView(
        VStack(alignment: hAlign, spacing: gap) {
          ForEach(Array(record.children.enumerated()), id: \.element) { idx, cid in
            if idx > 0 && (props.justifyContent == .spaceBetween || props.justifyContent == .spaceAround) {
              Spacer(minLength: gap)
            }
            childView(cid, inRow: false)
          }
        }
      )
      fillParentWidth = !inRow && props.width == nil

    case .wrap:
      base = AnyView(
        DengV3FlowLayout(spacing: gap) {
          ForEach(record.children, id: \.self) { cid in
            childView(cid, inRow: true)
          }
        }
      )
      fillParentWidth = !inRow && props.width == nil

    case .row:
      let vAlign = verticalAlignment(props.alignItems)
      base = AnyView(
        HStack(alignment: vAlign, spacing: gap) {
          if props.justifyContent == .center || props.justifyContent == .end || props.justifyContent == .spaceAround {
            Spacer(minLength: 0)
          }
          ForEach(Array(record.children.enumerated()), id: \.element) { idx, cid in
            if idx > 0 && (props.justifyContent == .spaceBetween || props.justifyContent == .spaceAround) {
              Spacer(minLength: gap)
            }
            childView(cid, inRow: true)
          }
          if props.justifyContent == .center || props.justifyContent == .spaceAround {
            Spacer(minLength: 0)
          }
        }
      )
      fillParentWidth = !inRow && props.width == nil

    case .overlay:
      base = AnyView(
        ZStack {
          ForEach(record.children, id: \.self) { cid in childView(cid, inRow: false) }
        }
      )
      fillParentWidth = !inRow && props.width == nil

    case .scroll(let horizontal):
      base = AnyView(
        ScrollView(horizontal ? .horizontal : .vertical) {
          if horizontal {
            HStack(alignment: .center, spacing: gap) {
              ForEach(record.children, id: \.self) { cid in childView(cid, inRow: true) }
            }
          } else {
            VStack(alignment: .leading, spacing: gap) {
              ForEach(record.children, id: \.self) { cid in childView(cid, inRow: false) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
          }
        }
      )
      fillParentWidth = !inRow && props.width == nil

    case .virtualList(let horizontal, _, _):
      base = AnyView(
        ScrollView(horizontal ? .horizontal : .vertical) {
          if horizontal {
            LazyHStack(alignment: verticalAlignment(props.alignItems), spacing: gap) {
              ForEach(record.children, id: \.self) { cid in childView(cid, inRow: true) }
            }
          } else {
            LazyVStack(alignment: horizontalAlignment(props.alignItems), spacing: gap) {
              ForEach(record.children, id: \.self) { cid in childView(cid, inRow: false) }
            }
            .frame(maxWidth: .infinity, alignment: frameAlignment(props.alignItems))
          }
        }
      )
      fillParentWidth = !inRow && props.width == nil

    case .text(let content):
      let textView = Text(content)
        .multilineTextAlignment(props.textAlign ?? .leading)
        .lineSpacing(props.lineHeight.map { max(0, $0 - (props.fontSize ?? 14)) } ?? 0)
      if let maxL = props.maxLines {
        base = AnyView(
          textView
            .lineLimit(maxL)
            .truncationMode(.tail)
        )
      } else {
        base = AnyView(
          textView
            .fixedSize(horizontal: false, vertical: true)
        )
      }

    case .button(let label, let action, let disabled):
      isButton = true
      let pad = props.padding ?? EdgeInsets(top: 6, leading: 10, bottom: 6, trailing: 10)
      let bg = props.background ?? Color(red: 0.95, green: 0.96, blue: 0.97)
      let fg = props.foreground ?? Color(red: 0.07, green: 0.09, blue: 0.15)
      let radius = props.cornerRadius ?? 8
      let font = Font.system(size: props.fontSize ?? 13, weight: props.fontWeight ?? .medium)
      base = AnyView(
        Button(action: { onAction(action, id) }) {
          Text(label)
            .font(font)
            .foregroundStyle(fg)
            .lineLimit(1)
            .padding(pad)
            .frame(maxWidth: !inRow && props.width == nil ? .infinity : nil, alignment: .leading)
            .background(bg, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay {
              if let border = props.border {
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                  .stroke(border.color, lineWidth: border.width)
              }
            }
            .contentShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(disabled)
      )

    case .input(let value, let placeholder, let action, let inputKind, let disabled, let onSubmit):
      let binding = Binding<String>(
        get: { value },
        set: { onInput(action, id, $0) }
      )
      let handleSubmit = {
        if !onSubmit.isEmpty {
          onAction(onSubmit, id)
        }
      }
      if inputKind == .password {
        base = AnyView(
          SecureField(placeholder, text: binding)
            .textFieldStyle(.plain)
            .disabled(disabled)
            .submitLabel(.done)
            .onSubmit(handleSubmit)
        )
      } else {
        #if os(iOS)
        let kbType: UIKeyboardType = switch inputKind {
        case .email: .emailAddress
        case .number: .numberPad
        default: .default
        }
        base = AnyView(
          TextField(placeholder, text: binding)
            .textFieldStyle(.plain)
            .keyboardType(kbType)
            .disabled(disabled)
            .submitLabel(inputKind == .search ? .search : .done)
            .onSubmit(handleSubmit)
        )
        #else
        base = AnyView(
          TextField(placeholder, text: binding)
            .textFieldStyle(.plain)
            .disabled(disabled)
            .submitLabel(inputKind == .search ? .search : .done)
            .onSubmit(handleSubmit)
        )
        #endif
      }
      fillParentWidth = !inRow && props.width == nil

    case .image(let src, let alt):
      if src.hasPrefix("icon://") {
        let iconName = String(src.dropFirst("icon://".count))
        let sfName = mapNativeIconToSFSymbol(iconName)
        base = AnyView(
          Image(systemName: sfName)
            .resizable()
            .scaledToFit()
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
            .accessibilityLabel(alt.isEmpty ? iconName : alt)
        )
      } else if let url = URL(string: src) {
        let fit = props.imageFit ?? .contain
        base = AnyView(
          AsyncImage(url: url) { phase in
            if let image = phase.image {
              if fit == .cover {
                image.resizable().scaledToFill()
              } else {
                image.resizable().scaledToFit()
              }
            } else {
              Color.clear
            }
          }
          .accessibilityLabel(alt)
        )
      } else {
        base = AnyView(EmptyView())
      }

    case .path(let d, let color, let strokeWidth):
      let col = parseHexColor(color) ?? .accentColor
      let lineW = max(CGFloat(strokeWidth), 0.5)
      base = AnyView(
        DengV3SvgPathShape(d: d)
          .stroke(col, style: StrokeStyle(lineWidth: lineW, lineCap: .round, lineJoin: .round))
      )

    case .modal(let open, let onDismiss):
      let binding = Binding<Bool>(
        get: { open },
        set: { next in
          if !next && !onDismiss.isEmpty {
            onAction(onDismiss, id)
          }
        }
      )
      let modalContent = ScrollView {
        VStack(alignment: .leading, spacing: gap) {
          ForEach(record.children, id: \.self) { cid in childView(cid, inRow: false) }
        }
        .padding(props.padding ?? EdgeInsets(top: 16, leading: 16, bottom: 16, trailing: 16))
        .frame(maxWidth: .infinity, alignment: .leading)
      }
      let style = props.presentation?.style ?? .center
      switch style {
      case .fullscreen:
        #if os(iOS)
        return AnyView(
          Color.clear
            .frame(width: 0, height: 0)
            .fullScreenCover(isPresented: binding) { modalContent }
        )
        #else
        return AnyView(
          Color.clear
            .frame(width: 0, height: 0)
            .sheet(isPresented: binding) { modalContent }
        )
        #endif
      case .popover:
        return AnyView(
          Color.clear
            .frame(width: 0, height: 0)
            .popover(isPresented: binding) { modalContent }
        )
      case .sheet, .drawer, .center:
        if #available(iOS 16.0, macOS 13.0, *), style == .sheet {
          return AnyView(
            Color.clear
              .frame(width: 0, height: 0)
              .sheet(isPresented: binding) {
                modalContent.presentationDragIndicator(.visible)
              }
          )
        }
        return AnyView(
          Color.clear
            .frame(width: 0, height: 0)
            .sheet(isPresented: binding) { modalContent }
        )
      }

    case .customSlot(let slotKind, let sliceKey):
      base = customSlotBuilder?(slotKind, sliceKey) ?? AnyView(EmptyView())
      fillParentWidth = !inRow && props.width == nil

    case .slider(let value, let minVal, let maxVal, let action, let disabled):
      let safeMax = maxVal > minVal ? maxVal : minVal + 1.0
      let clamped = min(max(value, minVal), safeMax)
      let binding = Binding<Double>(
        get: { clamped },
        set: { next in onInput(action, id, String(format: "%.2f", next)) }
      )
      base = AnyView(
        Slider(value: binding, in: minVal...safeMax)
          .tint(Color(red: 0.98, green: 0.18, blue: 0.28))
          .disabled(disabled)
      )
      fillParentWidth = !inRow && props.width == nil
    }

    return applyModifiers(base, nodeId: id, props: props, fillParentWidth: fillParentWidth, isButton: isButton)
  }

  private func applyModifiers(
    _ view: AnyView,
    nodeId: Int,
    props: DengV3StyleProps,
    fillParentWidth: Bool,
    isButton: Bool
  ) -> AnyView {
    var out = view

    // 1. Typography & foreground (skipped for buttons since styled on label directly)
    if !isButton {
      if props.fontSize != nil || props.fontWeight != nil {
        out = AnyView(out.font(.system(size: props.fontSize ?? 14, weight: props.fontWeight ?? .regular)))
      }
      if let fg = props.foreground {
        out = AnyView(out.foregroundStyle(fg))
      }
    }

    // 2. Inner padding (inside background & border, matching CSS box model)
    if !isButton, let pad = props.padding {
      out = AnyView(out.padding(pad))
    }

    // 3. Explicit sizing, aspect ratio & flex expansion
    if let ratio = props.aspectRatio {
      out = AnyView(out.aspectRatio(ratio, contentMode: .fit))
    }
    if let w = props.width, let h = props.height {
      let boxAlign: Alignment =
        (props.alignItems == .center && props.justifyContent == .center)
        ? .center
        : (props.alignItems == .center ? .leading : .topLeading)
      out = AnyView(out.frame(width: w, height: h, alignment: boxAlign))
    } else if let w = props.width {
      out = AnyView(out.frame(width: w, alignment: .topLeading))
    } else if let h = props.height {
      if fillParentWidth || (props.flex ?? 0) > 0 {
        out = AnyView(out.frame(maxWidth: .infinity, minHeight: h, maxHeight: h, alignment: frameAlignment(props.alignItems)))
      } else {
        out = AnyView(out.frame(height: h))
      }
    } else if (props.flex ?? 0) > 0 {
      out = AnyView(
        out
          .frame(maxWidth: .infinity, alignment: frameAlignment(props.alignItems))
      )
    } else if fillParentWidth {
      out = AnyView(out.frame(maxWidth: .infinity, alignment: frameAlignment(props.alignItems)))
    }
    if props.minWidth != nil || props.maxWidth != nil {
      out = AnyView(out.frame(minWidth: props.minWidth, maxWidth: props.maxWidth, alignment: frameAlignment(props.alignItems)))
    }

    // 4. Background / Gradient / Material, corner radius / clip circle, border, shadow
    if !isButton {
      let radius = props.cornerRadius ?? 0
      if let grad = props.gradient {
        let (startPt, endPt) = gradientUnitPoints(angleDegrees: grad.angle)
        let linear = LinearGradient(colors: grad.colors, startPoint: startPt, endPoint: endPt)
        if props.clipCircle {
          out = AnyView(out.background(linear, in: Circle()))
        } else if radius > 0 {
          out = AnyView(out.background(linear, in: RoundedRectangle(cornerRadius: radius, style: .continuous)))
        } else {
          out = AnyView(out.background(linear))
        }
      } else if let mat = props.material {
        let swiftMat: Material = switch mat {
        case .thin: .ultraThinMaterial
        case .regular: .regularMaterial
        case .thick: .thickMaterial
        }
        // Web and Compose render material as dark translucent glass. SwiftUI's
        // system Material follows the light color scheme, so layer the same
        // dark tint underneath to keep white-on-material content readable.
        let tint: Color = switch mat {
        case .thin: Color(red: 28.0 / 255.0, green: 28.0 / 255.0, blue: 30.0 / 255.0).opacity(0.48)
        case .regular: Color(red: 28.0 / 255.0, green: 28.0 / 255.0, blue: 30.0 / 255.0).opacity(0.68)
        case .thick: Color(red: 28.0 / 255.0, green: 28.0 / 255.0, blue: 30.0 / 255.0).opacity(0.84)
        }
        if props.clipCircle {
          out = AnyView(out.background {
            ZStack { Rectangle().fill(swiftMat); tint }.clipShape(Circle())
          })
        } else if radius > 0 {
          let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
          out = AnyView(out.background {
            ZStack { Rectangle().fill(swiftMat); tint }.clipShape(shape)
          })
        } else {
          out = AnyView(out.background {
            ZStack { Rectangle().fill(swiftMat); tint }
          })
        }
      } else if let bg = props.background {
        if props.clipCircle {
          out = AnyView(out.background(bg, in: Circle()))
        } else if radius > 0 {
          out = AnyView(out.background(bg, in: RoundedRectangle(cornerRadius: radius, style: .continuous)))
        } else {
          out = AnyView(out.background(bg))
        }
      }
      if props.clipCircle {
        out = AnyView(out.clipShape(Circle()))
      } else if radius > 0 {
        out = AnyView(out.clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous)))
      } else if props.clipBounds {
        out = AnyView(out.clipped())
      }
      if let border = props.border {
        if props.clipCircle {
          out = AnyView(out.overlay(Circle().stroke(border.color, lineWidth: border.width)))
        } else {
          out = AnyView(
            out.overlay(
              RoundedRectangle(cornerRadius: radius, style: .continuous)
                .stroke(border.color, lineWidth: border.width)
            )
          )
        }
      }
    } else if props.clipCircle {
      out = AnyView(out.clipShape(Circle()))
    }

    if let elevation = props.shadowElevation, elevation > 0 {
      let clamped = min(max(elevation, 1), 3)
      let shadowRadius: CGFloat = clamped == 1 ? 4 : (clamped == 2 ? 10 : 18)
      let shadowY: CGFloat = clamped == 1 ? 2 : (clamped == 2 ? 4 : 8)
      let shadowAlpha: Double = clamped == 1 ? 0.14 : (clamped == 2 ? 0.22 : 0.30)
      out = AnyView(out.shadow(color: Color.black.opacity(shadowAlpha), radius: shadowRadius, x: 0, y: shadowY))
    }

    // 4b. Container tap gesture, context menu, hover & press feedback
    if !isButton, let tapAction = props.onTapAction {
      out = AnyView(
        out
          .contentShape(Rectangle())
          .onTapGesture { onAction(tapAction, nodeId) }
      )
    }
    if let items = props.contextMenuItems, !items.isEmpty {
      out = AnyView(
        out.contextMenu {
          ForEach(Array(items.enumerated()), id: \.offset) { _, item in
            Button(role: item.destructive ? .destructive : nil) {
              onAction(item.action, nodeId)
            } label: {
              Text(item.label)
            }
          }
        }
      )
    }
    if let hover = props.hoverStyle {
      out = AnyView(
        out.modifier(
          DengV3HoverModifier(
            background: hover.background,
            scale: hover.scale,
            opacity: hover.opacity,
            rotate: hover.rotate,
            cornerRadius: props.cornerRadius ?? 0,
            clipCircle: props.clipCircle
          )
        )
      )
    }
    if let press = props.pressStyle {
      out = AnyView(
        out.modifier(
          DengV3PressModifier(
            scale: press.scale,
            opacity: press.opacity,
            rotate: press.rotate
          )
        )
      )
    }
    if #available(macOS 13.0, iOS 16.0, *) {
      if let payload = props.draggablePayload {
        out = AnyView(out.draggable(payload))
      }
      if let dropAction = props.dropTargetAction {
        out = AnyView(
          out.dropDestination(for: String.self) { items, _ in
            guard let first = items.first else { return false }
            onInput(dropAction, nodeId, first)
            return true
          }
        )
      }
    }

    // 5. Opacity, rotation & analytic spring transforms
    if let deg = props.rotate {
      out = AnyView(out.rotationEffect(.degrees(deg)))
    }
    if let op = props.opacity {
      out = AnyView(out.opacity(op))
    }
    if let cfg = props.springConfig {
      let anim = Animation.interpolatingSpring(mass: cfg.mass, stiffness: cfg.stiffness, damping: cfg.damping)
      if let op = props.springOpacity { out = AnyView(out.opacity(op).animation(anim, value: op)) }
      if props.springOffsetX != 0 || props.springOffsetY != 0 {
        out = AnyView(
          out
            .offset(x: props.springOffsetX, y: props.springOffsetY)
            .animation(anim, value: CGSize(width: props.springOffsetX, height: props.springOffsetY))
        )
      }
      if props.springScale != 1 {
        out = AnyView(out.scaleEffect(props.springScale).animation(anim, value: props.springScale))
      }
    }

    // 6. Accessibility & test identifiers
    if let sem = props.a11y {
      if let lbl = sem.label { out = AnyView(out.accessibilityLabel(lbl)) }
      if let hint = sem.hint { out = AnyView(out.accessibilityHint(hint)) }
      if let val = sem.value { out = AnyView(out.accessibilityValue(val)) }
      if sem.role == .heading { out = AnyView(out.accessibilityAddTraits(.isHeader)) }
    }
    if let tid = props.testId {
      out = AnyView(out.accessibilityIdentifier(tid))
    }
    if let mid = props.matchedId, let ns = heroNamespace {
      out = AnyView(out.matchedGeometryEffect(id: mid, in: ns, properties: .frame))
    }
    if let inset = props.safeAreaInset {
      var edges: Edge.Set = []
      if inset.top { edges.insert(.top) }
      if inset.right { edges.insert(.trailing) }
      if inset.bottom { edges.insert(.bottom) }
      if inset.left { edges.insert(.leading) }
      if !edges.isEmpty {
        if #available(iOS 17.0, macOS 14.0, *) {
          out = AnyView(out.safeAreaPadding(edges))
        }
      }
    }
    return out
  }
}

/// Bridges a MoonBit Wire v3 JSON entrypoint (`v3_snapshot` / `v3_dispatch` /
/// `v3_resolve` / `v3_set_env` / `v3_reset`) to `DengPrimitiveTreeStore`,
/// `EffectRuntime`, `SubscriptionRuntime`, and SwiftUI.
@MainActor
public final class DengV3BridgeHost: ObservableObject {
  public let store: DengPrimitiveTreeStore
  @Published public private(set) var lastError: String?

  private let snapshotFn: () -> String
  private let dispatchFn: (String) -> String
  private let resolveFn: ((Int32, String) -> String)?
  private let setEnvFn: ((String) -> String)?
  private let resetFn: (() -> String)?
  private let effectRuntime: EffectRuntime?
  private let subscriptionRuntime: SubscriptionRuntime?
  private let coreQueue: DispatchQueue?
  private var inFlightEffects: [Int32: Task<Void, Never>] = [:]
  private var pendingFrames: [Data] = []
  private var flushScheduled = false
  private var resyncPending = false

  public convenience init(
    store: DengPrimitiveTreeStore? = nil,
    snapshot: @escaping () -> String,
    dispatch: @escaping (String) -> String,
    resolve: ((Int32, String) -> String)? = nil,
    setEnv: ((String) -> String)? = nil,
    reset: (() -> String)? = nil,
    offMainThread: Bool = false,
    coreQueue: DispatchQueue? = nil
  ) {
    self.init(
      store: store,
      snapshot: snapshot,
      dispatch: dispatch,
      resolve: resolve,
      setEnv: setEnv,
      reset: reset,
      effectRuntime: nil,
      subscriptionRuntime: nil,
      offMainThread: offMainThread,
      coreQueue: coreQueue
    )
  }

  init(
    store: DengPrimitiveTreeStore? = nil,
    snapshot: @escaping () -> String,
    dispatch: @escaping (String) -> String,
    resolve: ((Int32, String) -> String)? = nil,
    setEnv: ((String) -> String)? = nil,
    reset: (() -> String)? = nil,
    effectRuntime: EffectRuntime? = nil,
    subscriptionRuntime: SubscriptionRuntime? = nil,
    offMainThread: Bool = false,
    coreQueue: DispatchQueue? = nil
  ) {
    self.store = store ?? DengPrimitiveTreeStore()
    self.snapshotFn = snapshot
    self.dispatchFn = dispatch
    self.resolveFn = resolve
    self.setEnvFn = setEnv
    self.resetFn = reset
    self.effectRuntime = effectRuntime
    self.subscriptionRuntime = subscriptionRuntime
    if let eff = effectRuntime, let subs = subscriptionRuntime {
      eff.subscriptionRuntime = subs
    }
    self.coreQueue = offMainThread
      ? (coreQueue ?? DispatchQueue(label: "ai.dengui.v3.core", qos: .userInitiated))
      : nil
  }

  public func start() throws {
    if let queue = coreQueue {
      let snap = snapshotFn
      queue.async { [weak self] in
        self?.handleRawFrameOnWorker(snap())
      }
      return
    }
    try applyFrame(snapshotFn())
  }

  public func sendAction(_ action: String, nodeId: Int) throws {
    let payload: [String: Any] = [
      "type": "dengui.action",
      "action": action,
      "node": nodeId
    ]
    try dispatchPayload(payload)
  }

  public func sendInput(_ action: String, nodeId: Int, value: String) throws {
    let payload: [String: Any] = [
      "type": "dengui.input",
      "action": action,
      "node": nodeId,
      "value": value
    ]
    try dispatchPayload(payload)
  }

  public func resolveEffect(_ effectId: Int32, resultJSON: String) throws {
    guard let resolveFn else { return }
    if let queue = coreQueue {
      queue.async { [weak self] in
        self?.handleRawFrameOnWorker(resolveFn(effectId, resultJSON))
      }
      return
    }
    try applyFrame(resolveFn(effectId, resultJSON))
  }

  public func stop() {
    for (_, task) in inFlightEffects {
      task.cancel()
    }
    inFlightEffects.removeAll()
    subscriptionRuntime?.stopAll()
  }

  public func setEnv(
    viewportWidth: Int,
    viewportHeight: Int,
    horizontalSizeClass: String,
    colorScheme: String? = nil,
    reduceMotion: Bool? = nil,
    locale: String? = nil
  ) throws {
    guard let setEnvFn else { return }
    var payload: [String: Any] = [
      "viewport_width": viewportWidth,
      "viewport_height": viewportHeight,
      "horizontal_size_class": horizontalSizeClass
    ]
    if let colorScheme { payload["color_scheme"] = colorScheme }
    if let reduceMotion { payload["reduce_motion"] = reduceMotion }
    if let locale { payload["locale"] = locale }
    let data = try JSONSerialization.data(withJSONObject: payload)
    let json = String(decoding: data, as: UTF8.self)
    if let queue = coreQueue {
      queue.async { [weak self] in
        self?.handleRawFrameOnWorker(setEnvFn(json))
      }
      return
    }
    try applyFrame(setEnvFn(json))
  }

  public func reset() throws {
    guard let resetFn else { return }
    if let queue = coreQueue {
      pendingFrames.removeAll()
      queue.async { [weak self] in
        self?.handleRawFrameOnWorker(resetFn())
      }
      return
    }
    try applyFrame(resetFn())
  }

  private func dispatchPayload(_ payload: [String: Any]) throws {
    let data = try JSONSerialization.data(withJSONObject: payload)
    let json = String(decoding: data, as: UTF8.self)
    if let queue = coreQueue {
      let disp = dispatchFn
      queue.async { [weak self] in
        self?.handleRawFrameOnWorker(disp(json))
      }
      return
    }
    try applyFrame(dispatchFn(json))
  }

  nonisolated private func handleRawFrameOnWorker(_ raw: String) {
    let data = Data(raw.utf8)
    guard let message = try? JSONDecoder().decode(DengV3WireMessage.self, from: data) else {
      if let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
         let err = obj["error"] as? String {
        Task { @MainActor [weak self] in
          self?.lastError = err
        }
      }
      return
    }
    let hasReset = message.ops.contains {
      if case .reset = $0 { return true }
      return false
    }
    Task { @MainActor [weak self] in
      guard let self else { return }
      if hasReset {
        self.pendingFrames = [data]
      } else {
        self.pendingFrames.append(data)
      }
      guard !self.flushScheduled else { return }
      self.flushScheduled = true
      Task { @MainActor [weak self] in
        guard let self else { return }
        self.flushScheduled = false
        let batch = self.pendingFrames
        self.pendingFrames.removeAll()
        for frameData in batch {
          if !self.flushPendingFrame(frameData) {
            break
          }
        }
      }
    }
  }

  private func flushPendingFrame(_ data: Data) -> Bool {
    guard let message = try? JSONDecoder().decode(DengV3WireMessage.self, from: data) else {
      lastError = "Failed to decode Wire v3 frame"
      return true
    }
    let hasReset = message.ops.contains {
      if case .reset = $0 { return true }
      return false
    }
    if message.rev <= store.rev {
      return true
    }
    if !hasReset && message.rev != store.rev + 1 {
      requestResync()
      return false
    }
    do {
      let applied = try store.applyJSON(data)
      lastError = nil
      resyncPending = false
      processSideEffects(from: applied)
    } catch {
      lastError = error.localizedDescription
    }
    return true
  }

  private func requestResync() {
    guard !resyncPending else { return }
    resyncPending = true
    guard let resetFn, let queue = coreQueue else {
      lastError = "Skipped Wire v3 revisions require reset() for resync"
      return
    }
    queue.async { [weak self] in
      self?.handleRawFrameOnWorker(resetFn())
    }
  }

  private func processSideEffects(from message: DengV3WireMessage) {
    if let cancelled = message.cancelledEffects {
      for id in cancelled {
        if let task = inFlightEffects.removeValue(forKey: id) {
          task.cancel()
        }
      }
    }
    if let subOps = message.subOps, !subOps.isEmpty, let subs = subscriptionRuntime {
      subs.apply(subOps) { [weak self] id, value in
        let encoded = Self.encodeJSONValue(value)
        Task { @MainActor [weak self] in
          try? self?.resolveEffect(id, resultJSON: encoded)
        }
      }
    }
    if let effects = message.effects, !effects.isEmpty, let runtime = effectRuntime {
      for eff in effects {
        let task = Task { [weak self] in
          let result = await runtime.run(eff)
          guard !Task.isCancelled else { return }
          let encoded = Self.encodeJSONValue(result)
          await MainActor.run { [weak self] in
            guard let self else { return }
            self.inFlightEffects.removeValue(forKey: eff.id)
            if eff.expectsResult {
              try? self.resolveEffect(eff.id, resultJSON: encoded)
            }
          }
        }
        inFlightEffects[eff.id] = task
      }
    }
  }

  nonisolated private static func encodeJSONValue(_ value: JSONValue) -> String {
    guard let data = try? JSONEncoder().encode(value) else { return "null" }
    return String(decoding: data, as: UTF8.self)
  }

  private func applyFrame(_ raw: String) throws {
    let data = Data(raw.utf8)
    if let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
       let err = obj["error"] as? String {
      lastError = err
      throw DengV3TreeError.invalidPayload(err)
    }
    let applied = try store.applyJSON(data)
    lastError = nil
    processSideEffects(from: applied)
  }
}

public struct DengV3HostView: View {
  @ObservedObject private var host: DengV3BridgeHost
  private let customSlotBuilder: ((String, String) -> AnyView)?

  public init(
    host: DengV3BridgeHost,
    customSlotBuilder: ((String, String) -> AnyView)? = nil
  ) {
    self.host = host
    self.customSlotBuilder = customSlotBuilder
  }

  public var body: some View {
    DengPrimitiveTreeView(
      store: host.store,
      onAction: { action, nodeId in
        try? host.sendAction(action, nodeId: nodeId)
      },
      onInput: { action, nodeId, value in
        try? host.sendInput(action, nodeId: nodeId, value: value)
      },
      customSlotBuilder: customSlotBuilder
    )
  }
}
#endif
