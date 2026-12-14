import SwiftUI

/// Portable tokens from dengui/navigation.MotionTheme. Unknown keys are ignored.
public struct DengMotionTheme: Equatable, Sendable {
  public let route, tab, card, fade, press, release: Double
  public let pressScale, parallax, corner: CGFloat

  public init(_ values: [String: Int] = [:]) {
    func token(_ key: String, _ fallback: Int, _ range: ClosedRange<Int> = 80...800) -> Int {
      min(range.upperBound, max(range.lowerBound, values[key] ?? fallback))
    }
    route = Double(token("route_ms", 340)) / 1000
    tab = Double(token("tab_ms", 240)) / 1000
    card = Double(token("card_ms", 420)) / 1000
    fade = Double(token("fade_ms", 220)) / 1000
    press = Double(token("press_ms", 75, 30...200)) / 1000
    release = Double(token("release_ms", 320)) / 1000
    pressScale = CGFloat(token("press_percent", 96, 90...100)) / 100
    parallax = CGFloat(token("parallax_percent", 26, 0...50)) / 100
    corner = CGFloat(token("corner", 22, 0...64))
  }
}

private enum DengThemeKey: EnvironmentKey {
  static let defaultValue = DengMotionTheme()
}

extension EnvironmentValues {
  public var dengMotionTheme: DengMotionTheme {
    get { self[DengThemeKey.self] }
    set { self[DengThemeKey.self] = newValue }
  }
}

/// A stable route identity. Version and presentation changes alone don't move pages.
public struct DengRouteFrame: Equatable, Sendable {
  let tab: Int
  let path: [Int]
  let step: Int
  let card: String?
  let presented: Bool
  let allowsExit: Bool

  public init(_ navigation: DengRoutePath, step: Int = 0, allowsExit: Bool = false, card: String? = nil) {
    tab = navigation.tab
    path = navigation.path
    self.step = step
    self.card = card
    presented = navigation.presented
    self.allowsExit = allowsExit && !navigation.presented
  }

  /// Resolve geometry on the parent side of a direct push/pop. Never
  /// reuse a rectangle for a different visit or across a sheet.
  func cardRect(from old: Self, previous: [String: CGRect], current: [String: CGRect],
                viewport: CGRect) -> CGRect? {
    guard allowsExit, old.allowsExit, tab == old.tab else { return nil }
    let target: CGRect?
    if path.count == old.path.count + 1 && path.starts(with: old.path) {
      target = card.flatMap { previous[$0] }
    } else if old.path.count == path.count + 1 && old.path.starts(with: path) {
      target = old.card.flatMap { current[$0] }
    } else { return nil }
    guard let target, !target.isEmpty, target.width.isFinite, target.height.isFinite,
          target.midX.isFinite, target.midY.isFinite else { return nil }
    let visible = viewport.intersection(target)
    return visible.width >= 8 && visible.height >= 8 ? visible : nil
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

private struct DengMark {
  let id: String
  let anchor: Anchor<CGRect>
  let artwork: AnyView?
}

private enum DengMarks: PreferenceKey {
  static var defaultValue: [DengMark] { [] }
  static func reduce(value: inout [DengMark], nextValue: () -> [DengMark]) {
    value.append(contentsOf: nextValue())
  }
}

private enum DengLiftsArtwork: EnvironmentKey {
  static let defaultValue = false
}

extension EnvironmentValues {
  fileprivate var dengLiftsArtwork: Bool {
    get { self[DengLiftsArtwork.self] }
    set { self[DengLiftsArtwork.self] = newValue }
  }
}

private struct DengSharedArtwork<Artwork: View>: View {
  let id: String
  @Environment(\.dengLiftsArtwork) private var lift
  let artwork: Artwork
  var body: some View {
    artwork.opacity(lift && !id.isEmpty ? 0 : 1)
      .anchorPreference(key: DengMarks.self, value: .bounds) { anchor in
        lift && !id.isEmpty ? [DengMark(id: id, anchor: anchor, artwork: AnyView(artwork))] : []
      }
  }
}

extension View {
  /// The parent card's local identity, also supplied by its child route.
  public func dengCardSource(_ id: String) -> some View {
    transformAnchorPreference(key: DengMarks.self, value: .bounds) { marks, anchor in
      marks.append(DengMark(id: id, anchor: anchor, artwork: nil))
    }
  }

  /// Apply to a decorative, resizable view with no controls or side effects.
  public func dengSharedElement(_ id: String) -> some View {
    DengSharedArtwork(id: id, artwork: self)
  }
}

/// Same ID, same overlay identity. Ordinary scrolling tracks the anchors
/// immediately. Only a visit or step change starts interpolation.
private struct DengArtworkLayer: View {
  let marks: [DengMark]
  let geometry: GeometryProxy
  let frame: DengRouteFrame
  let duration: Double

  var body: some View {
    let grouped = Dictionary(grouping: marks.filter { $0.artwork != nil }, by: \.id)
    ForEach(grouped.keys.sorted(), id: \.self) { key in
      let items = grouped[key] ?? []
      ForEach(items.indices, id: \.self) { index in
        let item = items[index]
        let box = geometry[item.anchor]
        if box.intersects(CGRect(origin: .zero, size: geometry.size)) {
          item.artwork
            .frame(width: box.width, height: box.height)
            .position(x: box.midX, y: box.midY)
            .animation(items.count == 1 ? .timingCurve(0.22, 0.78, 0.2, 1, duration: duration) : nil,
                       value: frame.path + [frame.step])
        }
      }
    }
  }
}


/// A transient, inert copy of the previously committed scroll surface.
/// Capture only the enclosing scroll view, never the window or sheet.
@MainActor private final class DengExitPlane: UIView {
  weak var source: UIScrollView?
  var previous: DengRouteFrame?
  private var cards: [String: CGRect] = [:]
  private var exit: UIView?
  private let arrival = "ai.dengui.arrival"

  func clear() {
    exit?.removeFromSuperview()
    exit = nil
    source?.layer.removeAnimation(forKey: arrival)
  }

  func update(_ next: DengRouteFrame, enabled: Bool, sign: CGFloat,
              fill: UIColor, expand: Bool, marks: [String: CGRect], theme: DengMotionTheme) {
    let prior = cards
    cards = enabled && next.allowsExit ? marks : [:]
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
      reveal.duration = theme.fade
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

    if let rect = next.cardRect(from: old, previous: prior, current: cards, viewport: bounds) {
      animateCard(plane, rect: rect, opening: move == .push, theme: theme)
      return
    }
    let w = bounds.width * sign
    let entering: CGFloat, leaving: CGFloat, parallax: CGFloat, fade: CGFloat
    let duration: Double
    switch move {
    case .push where expand:
      (entering, leaving, parallax, fade, duration) = (0, 0, 0, 0, theme.fade)
    case .push:
      (entering, leaving, parallax, fade, duration) = (w, -w, (1 - theme.parallax) * w, 0.78, theme.route)
    case .pop:
      (entering, leaving, parallax, fade, duration) = (-theme.parallax * w, w, 0, 1, theme.route)
    case .tab(let direction):
      let delta = 0.12 * w * CGFloat(direction)
      (entering, leaving, parallax, fade, duration) = (delta, -delta, 0, 0, theme.tab)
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

  /// Open a window through the old surface on push. On pop the same
  /// rounded window clips the old detail to the new card's live bounds.
  private func animateCard(_ plane: UIView, rect: CGRect, opening: Bool, theme: DengMotionTheme) {
    let bounds = plane.bounds
    func outline(_ box: CGRect, radius: CGFloat) -> CGPath {
      let path = UIBezierPath()
      if opening { path.append(UIBezierPath(rect: bounds)) }
      path.append(UIBezierPath(roundedRect: box, cornerRadius: radius))
      return path.cgPath
    }
    let small = outline(rect, radius: min(theme.corner, min(rect.height, rect.width) / 2))
    let full = outline(bounds, radius: 0.1)
    let mask = CAShapeLayer()
    mask.frame = bounds
    mask.fillRule = .evenOdd
    mask.path = opening ? full : small
    plane.layer.mask = mask
    let reveal = CABasicAnimation(keyPath: "path")
    reveal.fromValue = opening ? small : full
    reveal.toValue = mask.path
    reveal.timingFunction = CAMediaTimingFunction(controlPoints: 0.22, 0.78, 0.2, 1)
    reveal.duration = theme.card
    mask.add(reveal, forKey: "aperture")
    UIView.animate(withDuration: theme.card * 0.36, delay: theme.card * 0.64,
                   options: [.curveEaseOut, .allowUserInteraction]) {
      plane.alpha = 0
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
  let cards: [String: CGRect]
  let theme: DengMotionTheme
  func makeUIView(context: Context) -> DengExitPlane {
    plane.isUserInteractionEnabled = false
    plane.accessibilityElementsHidden = true
    plane.clipsToBounds = true
    return plane
  }
  func updateUIView(_ view: DengExitPlane, context: Context) {
    view.update(frame, enabled: enabled,
      sign: context.environment.layoutDirection == .rightToLeft ? -1 : 1,
      fill: UIColor(fill), expand: expand, marks: cards, theme: theme)
  }
  static func dismantleUIView(_ view: DengExitPlane, coordinator: ()) { view.clear() }
}

/// Keep one live semantic tree. Opt in to exits only for public viewports.
public struct DengRouteScrollView<Content: View>: View {
  @Environment(\.dengMotionEnabled) private var motion
  @Environment(\.scenePhase) private var phase
  @Environment(\.dengMotionTheme) private var theme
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
    .environment(\.dengLiftsArtwork, motion && phase == .active && frame.allowsExit)
    .overlayPreferenceValue(DengMarks.self) { marks in
      GeometryReader { proxy in
        let groups = Dictionary(grouping: marks.filter { $0.artwork == nil }, by: \.id)
        let cards = groups.compactMapValues { entries -> CGRect? in
          guard entries.count == 1, let mark = entries.first else { return nil }
          return proxy[mark.anchor]
        }
        ZStack(alignment: .topLeading) {
          DengExitOverlay(plane: plane, frame: frame, enabled: motion && phase == .active,
                          fill: fill, expand: origin != nil, cards: cards, theme: theme)
          DengArtworkLayer(marks: marks, geometry: proxy, frame: frame, duration: theme.card)
        }.clipped().allowsHitTesting(false).accessibilityHidden(true)
      }
    }
  }
}
#endif
