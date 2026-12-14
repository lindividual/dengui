import Foundation
import SwiftUI

/// Payload-free projection of dengui/navigation. A SwiftUI stack omits the
/// root from its binding. The reducer owns pushes and validates every pop.
public struct DengRoutePath: Equatable, Codable, Sendable {
  public let version: Int
  public let tab: Int
  public let path: [Int]
  public let retained: [Int]
  public let presented: Bool

  public init(version: Int, tab: Int, path: [Int], retained: [Int], presented: Bool) {
    self.version = version
    self.tab = tab
    self.path = path
    self.retained = retained
    self.presented = presented
  }

  public var current: Int? { path.last }
  public var canGoBack: Bool { presented || path.count > 1 }

  public func popTarget(for destinations: [Int]) -> Int? {
    let old = path.dropFirst()
    guard !presented, destinations.count < old.count, old.starts(with: destinations)
    else { return nil }
    return destinations.last ?? path.first
  }

  @MainActor public func binding(
    onPop: @escaping (_ ancestor: Int, _ expected: Int) -> Void
  ) -> Binding<[Int]> {
    Binding(get: { Array(path.dropFirst()) }, set: { newPath in
      if let target = popTarget(for: newPath) { onPop(target, version) }
    })
  }

  @MainActor public func presentation(
    onDismiss: @escaping (_ expected: Int) -> Void
  ) -> Binding<Bool> {
    Binding(get: { presented }, set: { value in
      if presented && !value { onDismiss(version) }
    })
  }
}

// Embedded surfaces share the device preference, even inside native sheets.
private enum DengMotionPreference: EnvironmentKey {
  static let defaultValue = true
}

extension EnvironmentValues {
  public var dengMotionEnabled: Bool {
    get { self[DengMotionPreference.self] && !dengReduceMotion }
    set { self[DengMotionPreference.self] = newValue }
  }
}

/// A press never delays activation, changes layout or replaces the button's action.
public struct DengPressStyle: ButtonStyle {
  @Environment(\.dengMotionEnabled) private var enabled
  let scale: CGFloat

  public init(scale: CGFloat = 0.96) {
    self.scale = scale.isFinite ? min(1, max(0.9, scale)) : 1
  }

  public func makeBody(configuration: Configuration) -> some View {
    let down = configuration.isPressed
    configuration.label
      .opacity(down ? 0.76 : 1)
      .scaleEffect(enabled && down ? scale : 1)
      .animation(enabled ? (down ? .easeOut(duration: 0.075)
        : .spring(response: 0.32, dampingFraction: 0.72)) : nil, value: down)
  }
}

/// Animate the new content in place. No outgoing action, focus target or
/// accessibility subtree is retained, and the trigger is not a view identity.
public enum DengArrival: Sendable {
  case page, detail, returning, reply
  /// Origin in the destination viewport's coordinates, in points.
  case expand(from: CGRect)

  var start: (x: CGFloat, y: CGFloat, scale: CGFloat, opacity: Double) {
    switch self {
    case .page: (0, 21, 0.975, 0.32)
    case .detail: (34, 5, 0.954, 0.3)
    case .returning: (-26, 0, 0.985, 0.5)
    case .reply: (0, 12, 1, 0.15)
    case .expand: (0, 0, 0.94, 0.45)
    }
  }

  func aperture(in bounds: CGRect, amount: CGFloat) -> CGRect {
    guard case .expand(let source) = self, amount > 0,
          source.width.isFinite, source.height.isFinite,
          source.midX.isFinite, source.midY.isFinite else { return bounds }
    let frame = source.intersection(bounds)
    guard !frame.isEmpty else { return bounds }
    let t = min(1, amount)
    return CGRect(x: bounds.minX + (frame.minX - bounds.minX) * t,
                  y: bounds.minY + (frame.minY - bounds.minY) * t,
                  width: bounds.width + (frame.width - bounds.width) * t,
                  height: bounds.height + (frame.height - bounds.height) * t)
  }
}

private struct DengAperture: Shape {
  let style: DengArrival
  let amount: CGFloat
  func path(in rect: CGRect) -> Path {
    let window = style.aperture(in: rect, amount: amount)
    return Path(roundedRect: window, cornerRadius: window == rect ? 0 : 22 * amount)
  }
}

private struct DengArrivalModifier<Key: Equatable & Sendable>: ViewModifier {
  let key: Key
  let style: DengArrival
  var play = true
  @Environment(\.dengMotionEnabled) var enabled
  @Environment(\.layoutDirection) var direction

  func body(content: Content) -> some View {
    let start = style.start
    let effect = style
    let animate = enabled && play
    let sign: CGFloat = direction == .rightToLeft ? -1 : 1
    content.keyframeAnimator(initialValue: CGFloat.zero, trigger: key) { view, phase in
      let amount = animate ? phase : 0
      view
        .opacity(1 - Double(amount) * (1 - start.opacity))
        .scaleEffect(1 - amount * (1 - start.scale), anchor: .top)
        .offset(x: sign * start.x * amount, y: start.y * amount)
        .clipShape(DengAperture(style: effect, amount: amount))
    } keyframes: { _ in
      MoveKeyframe(CGFloat(1))
      CubicKeyframe(CGFloat.zero, duration: animate ? 0.32 : 0, startVelocity: -7, endVelocity: 0)
    }
  }
}

/// A stable route identity. Version and presentation changes alone don't move pages.
public struct DengRouteFrame: Equatable, Sendable {
  let tab: Int
  let path: [Int]
  let step: Int
  let presented: Bool
  let allowsExit: Bool

  public init(_ navigation: DengRoutePath, step: Int = 0, allowsExit: Bool = false) {
    tab = navigation.tab
    path = navigation.path
    self.step = step
    presented = navigation.presented
    self.allowsExit = allowsExit && !navigation.presented
  }

  enum Move: Equatable { case push, pop, tab(Int) }

  func movement(from old: Self) -> Move? {
    guard !old.path.isEmpty, !path.isEmpty else { return nil }
    if old.tab != tab { return .tab(tab > old.tab ? 1 : -1) }
    if path != old.path { return old.path.starts(with: path) ? .pop : .push }
    if step != old.step { return step < old.step ? .pop : .push }
    return nil
  }
}

#if os(iOS)
import UIKit

/// A transient, inert copy of the previously committed scroll surface.
/// Capture only the enclosing scroll view, never the window or sheet.
@MainActor private final class DengExitPlane: UIView {
  weak var source: UIScrollView?
  var previous: DengRouteFrame?
  private var exit: UIView?
  private let arrival = "ai.dengui.arrival"

  func clear() {
    exit?.removeFromSuperview()
    exit = nil
    source?.layer.removeAnimation(forKey: arrival)
  }

  func update(_ next: DengRouteFrame, enabled: Bool, sign: CGFloat,
              fill: UIColor, expand: Bool) {
    let old = previous
    previous = next
    guard enabled, !next.presented else { clear(); return }
    guard let old, !old.presented, let move = next.movement(from: old) else {
      if !next.allowsExit { exit?.removeFromSuperview(); exit = nil }
      return
    }
    clear()
    guard let source, window != nil, source.window === window,
          bounds.width > 0, bounds.height > 0 else { return }
    // An opt-out on either side keeps any pixels from a private visit out
    // of the transition. The new content can still animate in place.
    guard old.allowsExit, next.allowsExit,
          abs(source.bounds.width - bounds.width) < 2,
          abs(source.bounds.height - bounds.height) < 2,
          let image = source.snapshotView(afterScreenUpdates: false) else {
      let reveal = CABasicAnimation(keyPath: "opacity")
      reveal.fromValue = 0.36
      reveal.toValue = 1
      reveal.duration = 0.22
      reveal.timingFunction = CAMediaTimingFunction(name: .easeOut)
      source.layer.add(reveal, forKey: arrival)
      return
    }
    let plane = UIView(frame: bounds)
    plane.backgroundColor = fill
    plane.clipsToBounds = true
    plane.isUserInteractionEnabled = false
    plane.accessibilityElementsHidden = true
    image.frame = plane.bounds
    plane.addSubview(image)
    addSubview(plane)
    exit = plane

    let w = bounds.width * sign
    let entering: CGFloat, leaving: CGFloat, parallax: CGFloat, fade: CGFloat
    let duration: Double
    switch move {
    case .push where expand:
      (entering, leaving, parallax, fade, duration) = (0, 0, 0, 0, 0.22)
    case .push:
      (entering, leaving, parallax, fade, duration) = (w, -w, 0.74 * w, 0.78, 0.34)
    case .pop:
      (entering, leaving, parallax, fade, duration) = (-0.26 * w, w, 0, 1, 0.34)
    case .tab(let direction):
      let delta = 0.12 * w * CGFloat(direction)
      (entering, leaving, parallax, fade, duration) = (delta, -delta, 0, 0, 0.24)
    }
    if entering != 0 {
      let slide = CABasicAnimation(keyPath: "transform.translation.x")
      slide.fromValue = entering
      slide.toValue = 0
      slide.isAdditive = true
      slide.duration = duration
      slide.timingFunction = CAMediaTimingFunction(name: .easeOut)
      source.layer.add(slide, forKey: arrival)
    }
    UIView.animate(withDuration: duration, delay: 0, options: [.curveEaseOut, .allowUserInteraction]) {
      plane.transform = CGAffineTransform(translationX: leaving, y: 0)
      image.transform = CGAffineTransform(translationX: parallax, y: 0)
      if fade == 0 { plane.alpha = 0 } else { image.alpha = fade }
    } completion: { [weak self, weak plane] _ in
      if self?.exit === plane { plane?.removeFromSuperview(); self?.exit = nil }
    }
  }
}

private final class DengScrollAnchor: UIView {
  weak var plane: DengExitPlane?
  override func didMoveToWindow() {
    super.didMoveToWindow()
    guard window != nil else { return }
    var node = superview
    while let ancestor = node {
      if let scroll = ancestor as? UIScrollView { plane?.source = scroll; return }
      node = ancestor.superview
    }
  }
}

private struct DengScrollProbe: UIViewRepresentable {
  let plane: DengExitPlane
  func makeUIView(context: Context) -> DengScrollAnchor {
    let anchor = DengScrollAnchor()
    anchor.plane = plane
    return anchor
  }
  func updateUIView(_ view: DengScrollAnchor, context: Context) {}
}

private struct DengExitOverlay: UIViewRepresentable {
  let plane: DengExitPlane
  let frame: DengRouteFrame
  let enabled: Bool
  let fill: Color
  let expand: Bool
  func makeUIView(context: Context) -> DengExitPlane {
    plane.isUserInteractionEnabled = false
    plane.accessibilityElementsHidden = true
    plane.clipsToBounds = true
    return plane
  }
  func updateUIView(_ view: DengExitPlane, context: Context) {
    view.update(frame, enabled: enabled,
      sign: context.environment.layoutDirection == .rightToLeft ? -1 : 1,
      fill: UIColor(fill), expand: expand)
  }
  static func dismantleUIView(_ view: DengExitPlane, coordinator: ()) { view.clear() }
}

/// Keep one live semantic tree. Opt in to exits only for public viewports.
public struct DengRouteScrollView<Content: View>: View {
  @Environment(\.dengMotionEnabled) private var motion
  @Environment(\.scenePhase) private var phase
  @State private var plane = DengExitPlane()
  private let frame: DengRouteFrame
  private let fill: Color
  private let origin: CGRect?
  private let content: Content

  public init(_ frame: DengRouteFrame, background: Color, expandFrom: CGRect? = nil,
              @ViewBuilder content: () -> Content) {
    self.frame = frame
    fill = background
    origin = expandFrom
    self.content = content()
  }

  public var body: some View {
    ScrollView {
      content.background(DengScrollProbe(plane: plane).allowsHitTesting(false))
    }
    .modifier(DengArrivalModifier(key: frame.path, style: .expand(from: origin ?? .null),
                                  play: origin != nil && phase == .active))
    .overlay {
      DengExitOverlay(plane: plane, frame: frame, enabled: motion && phase == .active,
                      fill: fill, expand: origin != nil)
        .allowsHitTesting(false).accessibilityHidden(true)
    }
  }
}
#endif

enum DengBackSwipe {
  static func commits(width: CGFloat, dx: CGFloat, dy: CGFloat, predicted: CGFloat) -> Bool {
    width > 0 && dx > abs(dy) * 1.4 &&
      (dx > min(width * 0.26, 112) || (dx > 38 && predicted > width * 0.55))
  }
}

private struct DengEdgeBack: ViewModifier {
  let enabled: Bool
  let inset: CGFloat
  let back: () -> Void
  @Environment(\.dengMotionEnabled) private var motion
  @Environment(\.layoutDirection) private var direction
  @GestureState(resetTransaction: Transaction(animation: .spring(response: 0.28, dampingFraction: 0.88)))
  private var offset: CGFloat = 0

  func body(content: Content) -> some View {
    let sign: CGFloat = direction == .rightToLeft ? -1 : 1
    content.offset(x: motion && enabled ? offset : 0)
      .overlay(alignment: .leading) {
        if enabled {
          GeometryReader { proxy in
            Color.clear.frame(width: min(24, max(0, inset)))
              .contentShape(Rectangle()).accessibilityHidden(true)
              .gesture(DragGesture(minimumDistance: 10, coordinateSpace: .global)
                .updating($offset) { value, shift, _ in
                  let dx = value.translation.width * sign
                  guard dx > abs(value.translation.height) else { return }
                  shift = sign * min(proxy.size.width * 0.32, dx * 0.64)
                }.onEnded { value in
                  if DengBackSwipe.commits(width: proxy.size.width,
                    dx: value.translation.width * sign, dy: value.translation.height,
                    predicted: value.predictedEndTranslation.width * sign) { back() }
                })
          }
        }
      }
  }
}

extension View {
  /// Reserve only the host's empty leading gutter. Keep a visible back control.
  public func dengEdgeBack(enabled: Bool, inset: CGFloat = 18,
                           perform back: @escaping () -> Void) -> some View {
    modifier(DengEdgeBack(enabled: enabled, inset: inset, back: back))
  }

  public func dengArrival<Key: Equatable & Sendable>(on key: Key, style: DengArrival = .page) -> some View {
    modifier(DengArrivalModifier(key: key, style: style))
  }
}

/// A non-scrolling screen inside a host view. The optional names refer
/// exclusively to local styles. All controls come from the semantic screen.
public struct DengInlinePage: Decodable, Equatable, Sendable {
  let screen: DengUiScreen
  let names: Names
  public var id: String { screen.id }

  struct Names: Decodable, Equatable, Sendable {
    let sections: [String: String]
    let items: [String: String]
    let wrap: Set<String>
  }
  private enum CodingKeys: String, CodingKey { case inline }

  public init(from decoder: Decoder) throws {
    screen = try DengUiScreen(from: decoder)
    let fields = try decoder.container(keyedBy: CodingKeys.self)
    names = try fields.decode(Names.self, forKey: .inline)
    guard screen.sheets.isEmpty, screen.rowSource == nil, screen.navigation == nil,
          screen.presentation == nil else {
      throw DecodingError.dataCorruptedError(forKey: .inline, in: fields,
        debugDescription: "Inline content needs a flat semantic screen")
    }
  }
}

/// Resolved control information for an optional local component. A theme
/// receives an invocation, never the raw event or its confirmation envelope.
@MainActor
public struct DengInlineControl {
  public struct Option: Identifiable {
    public let id: String
    public let label: String
    public let choose: () -> Void
  }
  public struct Metric {
    public let label: String
    public let value: String
  }
  public enum Kind {
    case label
    case metrics([Metric])
    case button(role: String, activate: () -> Void)
    case actionRow(activate: () -> Void)
    case picker(options: [Option])
    case toggle(checked: Bool, change: () -> Void)
    case field(multiline: Bool, edit: (String) -> Void)
  }
  public let id: String
  public let variant: String
  public let title: String
  public let kind: Kind
  public private(set) var subtitle: String?
  public private(set) var value: String?
  public private(set) var avatarSeed: String?
  public private(set) var icon: String?
  public private(set) var disabled = false

  init?(_ item: DengUiItem, page: DengInlinePage,
        resolve: (String, [String: String]) -> String, trigger: @escaping (DengUiAction) -> Void) {
    switch item {
    case let .metricStrip(name, metrics):
      id = name
      title = ""
      kind = .metrics(metrics.map {
        Metric(label: $0.label.resolve(resolve), value: $0.value.resolve(resolve))
      })
    case let .row(name, text, sub, detail, mark, seed, _):
      id = name
      title = text.resolve(resolve)
      subtitle = sub?.resolve(resolve)
      value = detail?.resolve(resolve)
      avatarSeed = seed
      icon = mark?.rawValue
      kind = .label
    case let .actionRow(name, text, sub, detail, mark, seed, _, _, off, action):
      id = name
      title = text.resolve(resolve)
      subtitle = sub?.resolve(resolve)
      value = detail?.resolve(resolve)
      avatarSeed = seed
      icon = mark?.rawValue
      disabled = off
      kind = .actionRow { if !off { trigger(action) } }
    case .button(let button):
      id = button.id
      title = button.label.resolve(resolve)
      icon = button.icon?.rawValue
      disabled = button.disabled
      kind = .button(role: button.role.rawValue) { if !button.disabled { trigger(button.action) } }
    case let .picker(name, text, _, selected, choices):
      id = name
      title = text.resolve(resolve)
      value = selected
      kind = .picker(options: choices.map { option in
        Option(id: option.value, label: option.label.resolve(resolve)) { trigger(option.action) }
      })
    case let .toggle(name, text, sub, checked, action):
      id = name
      title = text.resolve(resolve)
      subtitle = sub?.resolve(resolve)
      kind = .toggle(checked: checked) { trigger(action) }
    case let .textField(name, text, initial, placeholder, off, _, maxLines):
      id = name
      title = text.resolve(resolve)
      value = initial
      subtitle = placeholder?.resolve(resolve)
      disabled = off
      kind = .field(multiline: maxLines > 1) { next in
        if let edit = item.edit(next) { trigger(edit) }
      }
    default: return nil
    }
    variant = page.names.items[id] ?? ""
  }
}

/// Embed a Dengui screen without installing navigation, padding, scrolling or
/// a second runtime. Return nil from control to use the normal semantic row.
public struct DengInlineContent: View {
  private let page: DengInlinePage
  private let spacing: CGFloat
  private let gap: CGFloat
  private let resolve: (String, [String: String]) -> String
  private let dispatch: (String) -> Void
  private let section: (String, AnyView) -> AnyView
  private let control: (DengInlineControl) -> AnyView?
  private let graphicCaption: ((String, String) -> AnyView)?
  @State private var gate = DengActionGate()
  @State private var showing = false

  public init(_ page: DengInlinePage, spacing: CGFloat = 16, gap: CGFloat = 8,
              resolveText: @escaping (String, [String: String]) -> String = { key, _ in key },
              dispatchJSON: @escaping (String) -> Void,
              graphicCaption: ((String, String) -> AnyView)? = nil,
              section: @escaping (String, AnyView) -> AnyView = { _, body in body },
              control: @escaping (DengInlineControl) -> AnyView? = { _ in nil }) {
    self.page = page
    self.spacing = spacing
    self.gap = gap
    self.resolve = resolveText
    self.dispatch = dispatchJSON
    self.graphicCaption = graphicCaption
    self.section = section
    self.control = control
  }

  private func perform(_ action: DengUiAction) {
    guard action.openSheet == nil, !action.dismissSheet,
          case .object = action.eventJson, let raw = action.encodedEventString() else { return }
    dispatch(raw)
  }

  private func trigger(_ action: DengUiAction) {
    if let accepted = gate.request(action) { perform(accepted) }
    else if gate.pending != nil { showing = true }
  }

  @ViewBuilder private func rows(_ group: DengUiSection) -> some View {
    ForEach(group.rows, id: \.key) { _, _, item in
      if let cell = DengInlineControl(item, page: page, resolve: resolve, trigger: trigger),
         let custom = control(cell) {
        switch cell.kind {
        case .label, .metrics: custom
        default: custom.disabled(cell.disabled).accessibilityIdentifier(cell.id)
        }
      } else if case .graphic(let g) = item, let graphicCaption {
        DengGraphic(graphic: g, title: g.title.resolve(resolve), summary: g.summary.resolve(resolve),
                    muted: .secondary, motion: nil, onTrigger: trigger, caption: graphicCaption)
      } else {
        DengSemanticItemRow(item: item, resolveText: resolve, avatarView: nil, onTrigger: trigger)
      }
    }
  }

  private func block(_ group: DengUiSection) -> some View {
    VStack(alignment: .leading, spacing: gap) {
      if let header = group.header {
        Text(verbatim: header.resolve(resolve)).font(.subheadline.weight(.semibold))
          .accessibilityAddTraits(.isHeader)
      }
      if page.names.wrap.contains(group.id) {
        ViewThatFits(in: .horizontal) {
          HStack(spacing: gap) { rows(group) }.fixedSize(horizontal: true, vertical: false)
          VStack(alignment: .leading, spacing: gap) { rows(group) }
        }
      } else { rows(group) }
      if let footer = group.footer {
        Text(verbatim: footer.resolve(resolve)).font(.footnote)
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }

  public var body: some View {
    VStack(alignment: .leading, spacing: spacing) {
      ForEach(page.screen.sections) { group in
        section(page.names.sections[group.id] ?? "", AnyView(block(group)))
      }
    }
    .onChange(of: page) { _, _ in
      showing = false
      gate.cancel()
    }
    .onChange(of: showing) { _, open in if !open { gate.cancel() } }
    .alert(gate.pending?.confirm?.title.resolve(resolve) ?? "", isPresented: $showing) {
      if let prompt = gate.pending?.confirm {
        Button(prompt.confirmLabel.resolve(resolve), role: prompt.destructive ? .destructive : nil) {
          if let next = gate.accept() { perform(next) }
        }
        Button(prompt.cancelLabel?.resolve(resolve) ?? "Cancel", role: .cancel) { gate.cancel() }
      }
    } message: {
      if let body = gate.pending?.confirm?.body { Text(verbatim: body.resolve(resolve)) }
    }
  }
}
