import SwiftUI

/// Portable tokens from dengui/motion.MotionTheme. Unknown keys are ignored.
public struct DengMotionTheme: Codable, Equatable, Sendable {
  public let route, tab, card, fade, press, release: Double
  public let pressScale, parallax, corner: CGFloat

  private enum CodingKeys: String, CodingKey {
    case route_ms, tab_ms, card_ms, fade_ms, press_ms, release_ms
    case press_percent, parallax_percent, corner
  }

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

  public init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    var values: [String: Int] = [:]
    for key in [CodingKeys.route_ms, .tab_ms, .card_ms, .fade_ms, .press_ms,
                .release_ms, .press_percent, .parallax_percent, .corner] {
      if let v = try c.decodeIfPresent(Int.self, forKey: key) {
        values[key.rawValue] = v
      }
    }
    self.init(values)
  }

  public func encode(to encoder: Encoder) throws {
    var c = encoder.container(keyedBy: CodingKeys.self)
    try c.encode(Int((route * 1000).rounded()), forKey: .route_ms)
    try c.encode(Int((tab * 1000).rounded()), forKey: .tab_ms)
    try c.encode(Int((card * 1000).rounded()), forKey: .card_ms)
    try c.encode(Int((fade * 1000).rounded()), forKey: .fade_ms)
    try c.encode(Int((press * 1000).rounded()), forKey: .press_ms)
    try c.encode(Int((release * 1000).rounded()), forKey: .release_ms)
    try c.encode(Int((pressScale * 100).rounded()), forKey: .press_percent)
    try c.encode(Int((parallax * 100).rounded()), forKey: .parallax_percent)
    try c.encode(Int(corner.rounded()), forKey: .corner)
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
      target = card.flatMap { $0.isEmpty ? nil : previous[$0] }
    } else if old.path.count == path.count + 1 && old.path.starts(with: path) {
      target = old.card.flatMap { $0.isEmpty ? nil : current[$0] }
    } else { return nil }
    guard let target, !target.isEmpty, target.width.isFinite, target.height.isFinite,
          target.midX.isFinite, target.midY.isFinite else { return nil }
    let visible = viewport.intersection(target)
    return visible.width >= 8 && visible.height >= 8 ? visible : nil
  }

  /// Keep start and end path topologies identical even when corner is 0 or a card is small.
  static func cardCornerRadius(_ corner: CGFloat, for rect: CGRect) -> CGFloat {
    let limit = max(0.1, min(rect.width, rect.height) / 2 - 0.1)
    return max(0.1, min(corner, limit))
  }

  /// Match unique, visible shared artwork within the same public tab transition.
  func matchedSharedRects(
    from old: Self, previous: [String: CGRect], current: [String: CGRect], viewport: CGRect
  ) -> [String: (from: CGRect, to: CGRect)] {
    guard allowsExit, old.allowsExit, tab == old.tab, movement(from: old) != nil else { return [:] }
    var matches: [String: (from: CGRect, to: CGRect)] = [:]
    for (id, end) in current where !id.isEmpty {
      guard let start = previous[id],
            !start.isEmpty, !end.isEmpty,
            start.width.isFinite, start.height.isFinite, start.midX.isFinite, start.midY.isFinite,
            end.width.isFinite, end.height.isFinite, end.midX.isFinite, end.midY.isFinite,
            viewport.intersects(start), viewport.intersects(end) else { continue }
      matches[id] = (start, end)
    }
    return matches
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
  let makeArtwork: (() -> AnyView)?
}

private enum DengMarks: PreferenceKey {
  static var defaultValue: [DengMark] { [] }
  static func reduce(value: inout [DengMark], nextValue: () -> [DengMark]) {
    value.append(contentsOf: nextValue())
  }
}

private enum DengCollectsMarks: EnvironmentKey {
  static let defaultValue = false
}

private enum DengHiddenShared: EnvironmentKey {
  static let defaultValue: Set<String> = []
}

extension EnvironmentValues {
  fileprivate var dengCollectsMarks: Bool {
    get { self[DengCollectsMarks.self] }
    set { self[DengCollectsMarks.self] = newValue }
  }

  fileprivate var dengHiddenShared: Set<String> {
    get { self[DengHiddenShared.self] }
    set { self[DengHiddenShared.self] = newValue }
  }
}

private struct DengSharedArtwork<Artwork: View>: View {
  let id: String
  @Environment(\.dengCollectsMarks) private var collect
  @Environment(\.dengHiddenShared) private var hidden
  let artwork: Artwork
  var body: some View {
    artwork.opacity(!id.isEmpty && hidden.contains(id) ? 0 : 1)
      .anchorPreference(key: DengMarks.self, value: .bounds) { anchor in
        collect && !id.isEmpty ? [DengMark(id: id, anchor: anchor, makeArtwork: { AnyView(artwork) })] : []
      }
  }
}

extension View {
  /// The parent card's local identity, also supplied by its child route.
  public func dengCardSource(_ id: String) -> some View {
    transformAnchorPreference(key: DengMarks.self, value: .bounds) { marks, anchor in
      if !id.isEmpty {
        marks.append(DengMark(id: id, anchor: anchor, makeArtwork: nil))
      }
    }
  }

  /// Apply to a decorative, resizable view with no controls or side effects.
  public func dengSharedElement(_ id: String) -> some View {
    DengSharedArtwork(id: id, artwork: self)
  }
}

private struct PendingFlight {
  let token: Int
  let from: DengRouteFrame
  let to: DengRouteFrame
  let priorArt: [String: CGRect]
}

private struct DengFlight {
  let token: Int
  let id: String
  let from: CGRect
  let to: CGRect
  let artwork: AnyView
  var key: String { "\(token):\(id)" }
}

private struct DengFlightView: View {
  let flight: DengFlight
  let duration: Double
  @State private var landed = false

  var body: some View {
    let box = landed ? flight.to : flight.from
    flight.artwork
      .frame(width: box.width, height: box.height)
      .position(x: box.midX, y: box.midY)
      .onAppear {
        withAnimation(.timingCurve(0.22, 0.78, 0.2, 1, duration: duration)) {
          landed = true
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
  private var artworks: [String: CGRect] = [:]
  private var lastTransitionFrame: DengRouteFrame?
  private var lastTransitionArtworks: [String: CGRect] = [:]
  private var exit: UIView?
  private let arrival = "ai.dengui.arrival"

  override func layoutSubviews() {
    super.layoutSubviews()
    if let exit,
       abs(exit.bounds.width - bounds.width) >= 1 ||
       abs(exit.bounds.height - bounds.height) >= 1 {
      clear()
    }
  }

  func transitionArtworks(for next: DengRouteFrame) -> [String: CGRect]? {
    guard next.allowsExit, !next.presented else { return nil }
    return lastTransitionFrame == next ? lastTransitionArtworks : artworks
  }

  func clear() {
    exit?.removeFromSuperview()
    exit = nil
    source?.layer.removeAnimation(forKey: arrival)
  }

  func update(_ next: DengRouteFrame, enabled: Bool, sign: CGFloat,
              fill: UIColor, marks: [String: CGRect],
              artworks nextArtworks: [String: CGRect], theme: DengMotionTheme) {
    let prior = cards
    let priorArt = artworks
    cards = enabled && next.allowsExit ? marks : [:]
    artworks = enabled && next.allowsExit ? nextArtworks : [:]
    let old = previous
    if next != old {
      lastTransitionFrame = next
      lastTransitionArtworks = priorArt
    }
    previous = next
    guard enabled, !next.presented else {
      lastTransitionFrame = nil
      lastTransitionArtworks = [:]
      clear()
      return
    }
    guard let old, !old.presented, let move = next.movement(from: old) else {
      if !next.allowsExit {
        lastTransitionFrame = nil
        lastTransitionArtworks = [:]
        exit?.removeFromSuperview()
        exit = nil
      }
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
    let small = outline(rect, radius: DengRouteFrame.cardCornerRadius(theme.corner, for: rect))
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
  let cards: [String: CGRect]
  let artworks: [String: CGRect]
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
      fill: UIColor(fill), marks: cards, artworks: artworks, theme: theme)
  }
  static func dismantleUIView(_ view: DengExitPlane, coordinator: ()) { view.clear() }
}

/// Keep one live semantic tree. Opt in to exits only for public viewports.
public struct DengRouteScrollView<Content: View>: View {
  @Environment(\.dengMotionEnabled) private var motion
  @Environment(\.scenePhase) private var phase
  @Environment(\.dengMotionTheme) private var theme
  @State private var plane = DengExitPlane()
  @State private var flights: [DengFlight] = []
  @State private var pendingFlight: PendingFlight?
  @State private var flightToken = 0
  private let frame: DengRouteFrame
  private let fill: Color
  private let content: Content

  public init(_ frame: DengRouteFrame, background: Color,
              @ViewBuilder content: () -> Content) {
    self.frame = frame
    fill = background
    self.content = content()
  }

  private func resolveMarks(
    _ marks: [DengMark], in proxy: GeometryProxy
  ) -> (cards: [String: CGRect], artRects: [String: CGRect], artMakers: [String: () -> AnyView]) {
    var cards: [String: CGRect] = [:]
    var duplicateCards: Set<String> = []
    var artRects: [String: CGRect] = [:]
    var artMakers: [String: () -> AnyView] = [:]
    var duplicateArt: Set<String> = []
    for mark in marks {
      if let makeArtwork = mark.makeArtwork {
        if duplicateArt.contains(mark.id) { continue }
        if artRects[mark.id] != nil {
          artRects.removeValue(forKey: mark.id)
          artMakers.removeValue(forKey: mark.id)
          duplicateArt.insert(mark.id)
        } else {
          artRects[mark.id] = proxy[mark.anchor]
          artMakers[mark.id] = makeArtwork
        }
      } else {
        if duplicateCards.contains(mark.id) { continue }
        if cards[mark.id] != nil {
          cards.removeValue(forKey: mark.id)
          duplicateCards.insert(mark.id)
        } else {
          cards[mark.id] = proxy[mark.anchor]
        }
      }
    }
    return (cards, artRects, artMakers)
  }

  public var body: some View {
    let active = motion && phase == .active
    ScrollView {
      content.background(DengScrollProbe(plane: plane).allowsHitTesting(false))
    }
    .environment(\.dengCollectsMarks, active && frame.allowsExit)
    .environment(\.dengHiddenShared, Set(flights.map(\.id)))
    .overlayPreferenceValue(DengMarks.self) { marks in
      GeometryReader { proxy in
        let resolved = resolveMarks(marks, in: proxy)
        let cards = resolved.cards
        let artRects = resolved.artRects
        let artMakers = resolved.artMakers
        let viewport = CGRect(origin: .zero, size: proxy.size)
        ZStack(alignment: .topLeading) {
          DengExitOverlay(plane: plane, frame: frame, enabled: active,
                          fill: fill, cards: cards,
                          artworks: artRects, theme: theme)
          ForEach(flights, id: \.key) { flight in
            DengFlightView(flight: flight, duration: theme.card)
          }
        }
        .clipped().allowsHitTesting(false).accessibilityHidden(true)
        .onChange(of: frame) { old, next in
          flightToken &+= 1
          pendingFlight = nil
          guard active, let priorArt = plane.transitionArtworks(for: next) else {
            flights = []
            return
          }
          let matches = next.matchedSharedRects(
            from: old, previous: priorArt, current: artRects, viewport: viewport
          )
          if artRects != priorArt && !matches.isEmpty {
            flights = matches.keys.sorted().compactMap { id in
              guard let pair = matches[id], let make = artMakers[id] else { return nil }
              return DengFlight(token: flightToken, id: id, from: pair.from, to: pair.to, artwork: make())
            }
          } else {
            flights = []
            pendingFlight = PendingFlight(token: flightToken, from: old, to: next, priorArt: priorArt)
          }
        }
        .onChange(of: artRects) { _, nextArtRects in
          guard active, let pending = pendingFlight, pending.to == frame else { return }
          let matches = pending.to.matchedSharedRects(
            from: pending.from, previous: pending.priorArt, current: nextArtRects, viewport: viewport
          )
          guard !matches.isEmpty else { return }
          pendingFlight = nil
          flights = matches.keys.sorted().compactMap { id in
            guard let pair = matches[id], let make = artMakers[id] else { return nil }
            return DengFlight(token: flightToken, id: id, from: pair.from, to: pair.to, artwork: make())
          }
        }
        .task(id: flightToken) {
          if flights.isEmpty {
            guard pendingFlight != nil else { return }
            let token = flightToken
            try? await Task.sleep(for: .milliseconds(60))
            if !Task.isCancelled && flightToken == token {
              pendingFlight = nil
            }
            return
          }
          try? await Task.sleep(for: .seconds(theme.card))
          if !Task.isCancelled { flights = [] }
        }
        .onChange(of: active) { _, isActive in
          if !isActive && (!flights.isEmpty || pendingFlight != nil) {
            flightToken &+= 1
            pendingFlight = nil
            flights = []
          }
        }
        .onChange(of: proxy.size) { _, _ in
          if !flights.isEmpty || pendingFlight != nil {
            flightToken &+= 1
            pendingFlight = nil
            flights = []
          }
        }
      }
    }
  }
}
#else
extension View {
  /// The parent card's local identity, also supplied by its child route.
  public func dengCardSource(_ id: String) -> some View { self }

  /// Apply to a decorative, resizable view with no controls or side effects.
  public func dengSharedElement(_ id: String) -> some View { self }
}

private struct DengMacRouteTransitionModifier: ViewModifier {
  let startX: CGFloat
  let startOpacity: Double
  let duration: Double
  let reduceMotion: Bool
  let trigger: Int

  func body(content: Content) -> some View {
    let fromX = startX
    let fromAlpha = startOpacity
    let dur = duration
    let reduced = reduceMotion
    content
      .compositingGroup()
      .keyframeAnimator(initialValue: 1.0, trigger: trigger) { [fromX, fromAlpha, reduced] view, progress in
        let p = reduced ? 1.0 : progress
        view
          .offset(x: fromX * (1.0 - p))
          .opacity(fromAlpha + (1.0 - fromAlpha) * p)
      } keyframes: { [dur] _ in
        MoveKeyframe(0.0)
        LinearKeyframe(
          1.0,
          duration: dur,
          timingCurve: .bezier(
            startControlPoint: UnitPoint(x: 0.22, y: 0.78),
            endControlPoint: UnitPoint(x: 0.2, y: 1.0)
          )
        )
      }
  }
}

/// Keep one live semantic tree. On macOS, animate route transitions natively inside SwiftUI.
public struct DengRouteScrollView<Content: View>: View {
  private let frame: DengRouteFrame
  private let content: Content
  @Environment(\.dengMotionTheme) private var theme
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var previous: DengRouteFrame?
  @State private var startX: CGFloat = 0
  @State private var startOpacity: Double = 1
  @State private var duration: Double = 0.34
  @State private var moveToken: Int = 0

  public init(_ frame: DengRouteFrame, background: Color,
              @ViewBuilder content: () -> Content) {
    self.frame = frame
    self.content = content()
  }

  public var body: some View {
    GeometryReader { proxy in
      ScrollView {
        content.modifier(
          DengMacRouteTransitionModifier(
            startX: startX,
            startOpacity: startOpacity,
            duration: duration,
            reduceMotion: reduceMotion,
            trigger: moveToken
          )
        )
      }
      .onAppear {
        previous = frame
      }
      .onChange(of: frame) { _, next in
        let prior = previous
        previous = next
        guard !reduceMotion, let prior, let move = next.movement(from: prior) else { return }
        let width = max(proxy.size.width, 320)
        switch move {
        case .push:
          startX = min(width * 0.14, 96)
          startOpacity = 0.85
          duration = theme.route
        case .pop:
          startX = -min(width * theme.parallax, 110)
          startOpacity = 0.88
          duration = theme.route
        case .tab(let dir):
          startX = CGFloat(dir) * min(width * 0.05, 36)
          startOpacity = 0.0
          duration = theme.tab
        }
        moveToken &+= 1
      }
      .onChange(of: reduceMotion) { _, reduced in
        if reduced {
          startX = 0
          startOpacity = 1
        }
      }
    }
    .clipped()
  }
}
#endif
