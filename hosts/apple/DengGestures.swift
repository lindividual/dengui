import SwiftUI

#if os(macOS)
import AppKit
typealias DengRecognizer = NSGestureRecognizer
private typealias Delegate = NSGestureRecognizerDelegate
private typealias Tap = NSClickGestureRecognizer
private typealias Hold = NSPressGestureRecognizer
private typealias Pan = NSPanGestureRecognizer
private typealias Pinch = NSMagnificationGestureRecognizer
private typealias Rotate = NSRotationGestureRecognizer
#else
import UIKit
typealias DengRecognizer = UIGestureRecognizer
private typealias Delegate = UIGestureRecognizerDelegate
private typealias Tap = UITapGestureRecognizer
private typealias Hold = UILongPressGestureRecognizer
private typealias Pan = UIPanGestureRecognizer
private typealias Pinch = UIPinchGestureRecognizer
private typealias Rotate = UIRotationGestureRecognizer
#endif

struct DengGestureSpec: Codable, Hashable, Sendable {
  let id: String
  let kinds: [String]
  let axis: String
  let live: Bool
  let preview: Bool

  static func validID(_ id: String) -> Bool {
    (1...128).contains(id.utf8.count) &&
      id.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || "._:-".contains($0)) }
  }

  var valid: Bool {
    let allowed = ["Tap", "DoubleTap", "LongPress", "Drag", "Swipe", "Pinch", "Rotate"]
    return Self.validID(id) &&
      (1...allowed.count).contains(kinds.count) && Set(kinds).count == kinds.count &&
      kinds.allSatisfy(allowed.contains) && ["horizontal", "vertical", "both"].contains(axis)
  }

  func accepts(_ delta: CGPoint) -> Bool {
    axis == "both" || (axis == "horizontal") == (abs(delta.x) >= abs(delta.y))
  }

  func action(_ kind: String, _ phase: String = "Ended", delta: CGPoint = .zero,
              scale: CGFloat = 1, rotation: CGFloat = 0) -> DengUiAction? {
    guard kinds.contains(kind), live || phase == "Ended" else { return nil }
    let event: JSONValue = .object([
      "id": .string(id), "kind": .string(kind), "phase": .string(phase),
      "dx": .number(delta.x), "dy": .number(delta.y),
      "scale": .number(max(0.0001, scale)), "rotation": .number(rotation)
    ])
    return DengUiAction(eventJson: .object(["gesture": event]), openSheet: nil,
                        dismissSheet: false, confirm: nil)
  }
}

private struct ButtonFrames: PreferenceKey {
  static var defaultValue: [Anchor<CGRect>] { [] }
  static func reduce(value: inout [Anchor<CGRect>], nextValue: () -> [Anchor<CGRect>]) {
    value += nextValue()
  }
}

struct DengButtonBounds: ViewModifier {
  let enabled: Bool
  func body(content: Content) -> some View {
    if enabled {
      content.anchorPreference(key: ButtonFrames.self, value: .bounds) { [$0] }
    } else { content }
  }
}

struct DengGestures: ViewModifier {
  let spec: DengGestureSpec?
  let activate: (DengUiAction) -> Void

  func body(content: Content) -> some View {
    if let spec {
      let surface = content.modifier(GesturePreview(spec: spec, activate: activate)).id(spec)
      if let tap = spec.action("Tap") {
        surface.accessibilityElement(children: .contain)
          .accessibilityAddTraits(.isButton)
          .accessibilityAction { activate(tap) }
      } else {
        surface
      }
    } else {
      content
    }
  }
}

private struct GesturePreview: ViewModifier {
  let spec: DengGestureSpec
  let activate: (DengUiAction) -> Void
  @State private var delta = CGPoint.zero
  @State private var scale: CGFloat = 1
  @State private var rotation: CGFloat = 0

  func body(content: Content) -> some View {
    content
      .scaleEffect(scale)
      .rotationEffect(.radians(rotation))
      .offset(x: delta.x, y: delta.y)
      .overlayPreferenceValue(ButtonFrames.self) { anchors in
        GeometryReader { geometry in
          DengGestureSurface(spec: spec, activate: activate, delta: $delta,
                             scale: $scale, rotation: $rotation,
                             buttons: anchors.map { geometry[$0] })
        }
      }
  }
}

private struct DengGestureSurface {
  let spec: DengGestureSpec
  let activate: (DengUiAction) -> Void
  @Binding var delta: CGPoint
  @Binding var scale: CGFloat
  @Binding var rotation: CGFloat
  let buttons: [CGRect]

  @MainActor final class Coordinator: NSObject, Delegate {
    var surface: DengGestureSurface
    private var single: Tap?
    private var double: Tap?
    private var active = Set<String>()
    #if os(iOS)
    private var rotationOrigin: CGFloat?
    private var initialSpacing: CGFloat?
    private var expanding = false
    private var measuredRotation: CGFloat = 0
    #endif
    weak var marker: GestureMarker?
    private var installed: [DengRecognizer] = []

    init(_ surface: DengGestureSurface) { self.surface = surface }

    func detach() {
      for recognizer in installed { recognizer.view?.removeGestureRecognizer(recognizer) }
      installed.removeAll()
      cancel()
    }

    // Only cards containing buttons need an ancestor recognizer. All other
    // surfaces handle their own touches without registering on a shared view.
    func install(on view: GestureMarker) {
      detach()
      guard view.window != nil else { return }
      marker = view
      var host = view as GestureHost
      if !surface.buttons.isEmpty {
        while let parent = host.superview, !(host is GestureScrollHost) {
          host = parent
        }
      }
      let kinds = surface.spec.kinds
      func attach(_ recognizer: DengRecognizer) {
        recognizer.delegate = self
        installed.append(recognizer)
        host.addGestureRecognizer(recognizer)
      }
      let action = #selector(handle(_:))
      if kinds.contains("DoubleTap") {
        let tap = Tap(target: self, action: action)
        #if os(macOS)
        tap.numberOfClicksRequired = 2
        #else
        tap.numberOfTapsRequired = 2
        #endif
        double = tap
        attach(tap)
      }
      if kinds.contains("Tap") {
        let tap = Tap(target: self, action: action)
        single = tap
        attach(tap)
      }
      if kinds.contains("LongPress") {
        let hold = Hold(target: self, action: action)
        hold.minimumPressDuration = 0.5
        attach(hold)
      }
      if kinds.contains("Drag") || kinds.contains("Swipe") {
        let pan = Pan(target: self, action: action)
        #if !os(macOS)
        pan.maximumNumberOfTouches = 1
        #endif
        attach(pan)
      }
      if kinds.contains("Pinch") { attach(Pinch(target: self, action: action)) }
      if kinds.contains("Rotate") { attach(Rotate(target: self, action: action)) }
    }

    private func accepts(_ recognizer: DengRecognizer, at point: CGPoint) -> Bool {
      guard let marker, marker.bounds.contains(point) else { return false }
      if recognizer is Tap || recognizer is Hold {
        return !surface.buttons.contains { $0.contains(point) }
      }
      return true
    }

    #if os(macOS)
    func gestureRecognizer(_ recognizer: DengRecognizer, shouldAttemptToRecognizeWith event: NSEvent) -> Bool {
      guard let marker, !marker.isHiddenOrHasHiddenAncestor else { return false }
      return accepts(recognizer, at: marker.convert(event.locationInWindow, from: nil))
    }
    #else
    func gestureRecognizer(_ recognizer: DengRecognizer, shouldReceive touch: UITouch) -> Bool {
      guard let marker, marker.window != nil else { return false }
      if let target = touch.view as? GestureMarker, target !== marker { return false }
      var ancestor: UIView? = marker
      while let view = ancestor {
        if view.isHidden || view.alpha <= 0.01 { return false }
        if view.clipsToBounds && !view.bounds.contains(touch.location(in: view)) { return false }
        if view === recognizer.view { break }
        ancestor = view.superview
      }
      return accepts(recognizer, at: touch.location(in: marker))
    }

    func gestureRecognizer(_ recognizer: DengRecognizer,
                           shouldBeRequiredToFailBy other: DengRecognizer) -> Bool {
      // Resolve the card's axis first. A perpendicular pan fails immediately
      // in shouldBegin, leaving the ancestor scroll or pager free to proceed.
      guard recognizer is Pan, let scroll = other.view as? UIScrollView,
            other === scroll.panGestureRecognizer, let marker else { return false }
      return marker.isDescendant(of: scroll)
    }
    #endif

    func gestureRecognizerShouldBegin(_ recognizer: DengRecognizer) -> Bool {
      guard let pan = recognizer as? Pan else { return true }
      return surface.spec.accepts(pan.translation(in: pan.view))
    }

    func gestureRecognizer(_ recognizer: DengRecognizer,
                                      shouldRequireFailureOf other: DengRecognizer) -> Bool {
      recognizer === single && other === double
    }

    func gestureRecognizer(_ recognizer: DengRecognizer,
                                      shouldRecognizeSimultaneouslyWith other: DengRecognizer) -> Bool {
      installed.contains(other) &&
        ((recognizer is Pinch && other is Rotate) || (recognizer is Rotate && other is Pinch))
    }

    private func send(_ action: DengUiAction?) {
      if let action { surface.activate(action) }
    }

    func cancel() {
      let previous = active
      active.removeAll()
      for kind in previous { send(surface.spec.action(kind, "Cancelled")) }
    }

    func update(_ surface: DengGestureSurface, on view: GestureMarker) {
      let changed = self.surface.buttons.isEmpty != surface.buttons.isEmpty
      self.surface = surface
      if changed { install(on: view) }
    }

    @objc private func handle(_ recognizer: DengRecognizer) {
      let spec = surface.spec
      if recognizer is Tap {
        send(spec.action(recognizer === double ? "DoubleTap" : "Tap"))
        return
      }
      if recognizer is Hold {
        if recognizer.state == .began { send(spec.action("LongPress")) }
        return
      }
      let kind = recognizer is Pan ? "Drag" : recognizer is Pinch ? "Pinch" : "Rotate"
      #if os(iOS)
      // Very close fingers have no stable heading. Establish a baseline
      // once the pair separates, and keep the last sample through lift-off.
      if let turn = recognizer as? Rotate {
        if turn.state == .began {
          rotationOrigin = nil
          initialSpacing = nil
          expanding = false
          measuredRotation = 0
        }
        if turn.numberOfTouches == 2 {
          let a = turn.location(ofTouch: 0, in: turn.view)
          let b = turn.location(ofTouch: 1, in: turn.view)
          let spacing = hypot(b.x - a.x, b.y - a.y)
          if initialSpacing == nil { initialSpacing = spacing }
          if !expanding && !active.contains("Rotate"),
             let start = initialSpacing, start < 30,
             active.contains("Pinch") || abs(spacing - start) > start * 0.05 {
            expanding = true
            rotationOrigin = nil
            measuredRotation = 0
          }
          if spacing >= (expanding ? 30 : 8) {
            if rotationOrigin == nil { rotationOrigin = turn.rotation }
            measuredRotation = turn.rotation - (rotationOrigin ?? 0)
          }
        }
      }
      #endif
      if kind != "Drag" && !active.contains(kind) {
        if let pinch = recognizer as? Pinch {
          #if os(macOS)
          guard abs(pinch.magnification) >= 0.05 else { return }
          #else
          guard abs(pinch.scale - 1) >= 0.05 else { return }
          #endif
        }
        #if os(iOS)
        guard recognizer.numberOfTouches == 2 else { return }
        #endif
        if let turn = recognizer as? Rotate {
          #if os(iOS)
          guard abs(measuredRotation) >= 0.1 else { return }
          #else
          guard abs(turn.rotation) >= 0.1 else { return }
          #endif
        }
        if recognizer.state == .changed || recognizer.state == .ended {
          active.insert(kind)
          send(spec.action(kind, "Started"))
        }
      }
      let phase: String
      switch recognizer.state {
      case .began: active.insert(kind); phase = "Started"
      case .changed: phase = "Changed"
      case .ended: active.remove(kind); phase = "Ended"
      case .failed, .cancelled:
        guard active.remove(kind) != nil else { return }
        phase = "Cancelled"
      default: return
      }
      let preview = spec.preview && spec.kinds.contains(kind)
      let reset = phase == "Ended" || phase == "Cancelled"
      if let pan = recognizer as? Pan {
        var d = pan.translation(in: pan.view)
        #if os(macOS)
        if pan.view?.isFlipped == false { d.y = -d.y }
        #endif
        if preview { surface.delta = reset ? .zero : d }
        send(spec.action(kind, phase, delta: d))
        if phase == "Ended", max(abs(d.x), abs(d.y)) >= 48 {
          send(spec.action("Swipe", delta: d))
        }
      } else if let zoom = recognizer as? Pinch {
        #if os(macOS)
        let scale = 1 + zoom.magnification
        #else
        let scale = zoom.scale
        #endif
        if preview { surface.scale = reset ? 1 : max(0.0001, scale) }
        send(spec.action(kind, phase, scale: scale))
      } else if let turn = recognizer as? Rotate {
        #if os(macOS)
        let angle = -turn.rotation
        #else
        let angle = measuredRotation
        #endif
        if preview { surface.rotation = reset ? 0 : angle }
        send(spec.action(kind, phase, rotation: angle))
      }
    }
  }

  @MainActor func makeCoordinator() -> Coordinator { Coordinator(self) }
}

#if os(macOS)
private typealias GestureHost = NSView
private typealias GestureScrollHost = NSScrollView
private final class GestureMarker: NSView {
  weak var owner: DengGestureSurface.Coordinator?
  override var isFlipped: Bool { true }
  override func hitTest(_ point: NSPoint) -> NSView? {
    owner?.surface.buttons.isEmpty == true ? super.hitTest(point) : nil
  }
  override func viewDidMoveToWindow() { super.viewDidMoveToWindow(); owner?.install(on: self) }
}
extension DengGestureSurface: NSViewRepresentable {
  func makeNSView(context: Context) -> GestureMarker {
    let view = GestureMarker()
    view.owner = context.coordinator
    return view
  }
  func updateNSView(_ view: GestureMarker, context: Context) { context.coordinator.update(self, on: view) }
  static func dismantleNSView(_ view: GestureMarker, coordinator: Coordinator) { coordinator.detach() }
}
#else
private typealias GestureHost = UIView
private typealias GestureScrollHost = UIScrollView
private final class GestureMarker: UIView {
  weak var owner: DengGestureSurface.Coordinator?
  override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
    owner?.surface.buttons.isEmpty == true && super.point(inside: point, with: event)
  }
  override func didMoveToWindow() { super.didMoveToWindow(); owner?.install(on: self) }
}
extension DengGestureSurface: UIViewRepresentable {
  func makeUIView(context: Context) -> GestureMarker {
    let view = GestureMarker()
    view.isMultipleTouchEnabled = true
    view.owner = context.coordinator
    return view
  }
  func updateUIView(_ view: GestureMarker, context: Context) { context.coordinator.update(self, on: view) }
  static func dismantleUIView(_ view: GestureMarker, coordinator: Coordinator) { coordinator.detach() }
}
#endif

extension DengUiAction {
  var isContainerEvent: Bool {
    guard case .object = eventJson else { return false }
    return confirm == nil && openSheet == nil && !dismissSheet
  }
}

struct DengPager<Page: View>: View {
  let spec: DengNode.Pager
  let activate: (DengUiAction) -> Void
  let page: (Int) -> Page
  @State private var position: Int?

  var body: some View {
    #if os(iOS)
    TabView(selection: Binding(get: { spec.selected }, set: { index in
      if index != spec.selected && spec.actions.indices.contains(index) {
        activate(spec.actions[index])
      }
    })) {
      ForEach(spec.actions.indices, id: \.self) { i in page(i).tag(i) }
    }
    .tabViewStyle(.page(indexDisplayMode: .never))
    #else
    ScrollView(.horizontal) {
      LazyHStack(spacing: 0) {
        ForEach(spec.actions.indices, id: \.self) { i in
          page(i).containerRelativeFrame(.horizontal).id(i)
        }
      }.scrollTargetLayout()
    }
    .scrollTargetBehavior(.paging)
    .scrollPosition(id: $position)
    .onChange(of: spec.selected, initial: true) { _, index in position = index }
    .task(id: position) {
      guard let index = position, spec.actions.indices.contains(index), index != spec.selected else { return }
      do { try await Task.sleep(for: .milliseconds(150)) } catch { return }
      activate(spec.actions[index])
    }
    #endif
  }
}

struct DengRefreshContainer<Content: View>: View {
  let spec: DengNode.Refresh
  let activate: (DengUiAction) -> Void
  @ViewBuilder let content: () -> Content
  @State private var armed = false
  @Namespace private var space

  var body: some View {
    ScrollView(.vertical) {
      content().frame(maxWidth: .infinity, alignment: .leading)
        #if os(macOS)
        .onGeometryChange(for: CGFloat.self) { [space] proxy in
          proxy.frame(in: .named(space)).minY
        } action: { offset in
          if offset >= 64 { armed = !spec.refreshing }
          if armed && offset <= 1 {
            armed = false
            if !spec.refreshing { activate(spec.action) }
          }
        }
        #endif
    }
    .coordinateSpace(name: space)
    .scrollBounceBehavior(.always, axes: .vertical)
    .refreshable { if !spec.refreshing { activate(spec.action) } }
    .overlay(alignment: .top) {
      if spec.refreshing { ProgressView().allowsHitTesting(false) }
      else if armed { Image(systemName: "arrow.down").allowsHitTesting(false) }
    }
    .accessibilityAction(named: Text("Refresh")) {
      if !spec.refreshing { activate(spec.action) }
    }
  }
}
