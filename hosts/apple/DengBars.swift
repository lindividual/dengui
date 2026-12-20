import SwiftUI

/// The system chooses Liquid Glass only where both the OS and accessibility
/// settings allow it. Hosts can opt out for one subtree, including previews.
public enum DengBarMaterial: Sendable {
  case automatic, solid

  func usesGlass(available: Bool, reduceTransparency: Bool) -> Bool {
    self == .automatic && available && !reduceTransparency
  }
}

private struct BarStyle: EnvironmentKey {
  var material: DengBarMaterial
  var surface: Color?
  var outline: Color
  var shadow: ShadowStyle

  static let defaultValue = BarStyle(
    material: .automatic, outline: .primary.opacity(0.14),
    shadow: .drop(color: .black.opacity(0.18), radius: 12, y: 4))
}

extension EnvironmentValues {
  fileprivate var dengBarStyle: BarStyle {
    get { self[BarStyle.self] }
    set { self[BarStyle.self] = newValue }
  }
}

extension View {
  /// Configure both bars once. Only an opaque fallback uses the supplied
  /// surface, outline and shadow. The system owns the edges of Liquid Glass.
  public func dengBarMaterial(
    _ material: DengBarMaterial, surface: Color? = nil,
    outline: Color? = nil, shadow: ShadowStyle? = nil
  ) -> some View {
    transformEnvironment(\.dengBarStyle) { style in
      style.material = material
      if let surface { style.surface = surface }
      if let outline { style.outline = outline }
      if let shadow { style.shadow = shadow }
    }
  }
}

private struct BarAppearance: DynamicProperty {
  @Environment(\.dengBarStyle) var style
  @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
  @Environment(\.colorScheme) private var scheme

  var glass: Bool {
    #if compiler(>=6.2)
      if #available(iOS 26.0, macOS 26.0, *) {
        return style.material.usesGlass(available: true, reduceTransparency: reduceTransparency)
      }
    #endif
    return false
  }

  var surface: Color { style.surface ?? (scheme == .dark ? Color(white: 0.18) : .white) }
}

/// A single surface around a group of real controls. The host chooses the
/// edge and safe-area inset. Use plain buttons with a full-size hit area.
public struct DengFloatingToolbar<Content: View>: View {
  private let surface: Color?
  private let inset: CGFloat
  private let spacing: CGFloat
  private let axis: Axis
  private let content: Content
  private var appearance = BarAppearance()

  public init(
    surface: Color? = nil, inset: CGFloat = 4, spacing: CGFloat = 0,
    axis: Axis = .horizontal, @ViewBuilder content: () -> Content
  ) {
    self.surface = surface
    self.inset = inset
    self.spacing = spacing
    self.axis = axis
    self.content = content()
  }

  public var body: some View {
    let layout =
      axis == .vertical
      ? AnyLayout(VStackLayout(spacing: spacing))
      : AnyLayout(HStackLayout(spacing: spacing))
    let shape =
      axis == .vertical
      ? AnyShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
      : AnyShape(Capsule())
    let controls = layout { content }.buttonStyle(.plain).padding(inset)
    #if compiler(>=6.2)
      if #available(iOS 26.0, macOS 26.0, *), appearance.glass {
        controls.glassEffect(.regular, in: shape)
      } else {
        solid(controls, in: shape)
      }
    #else
      solid(controls, in: shape)
    #endif
  }

  private func solid(_ controls: some View, in shape: some Shape) -> some View {
    controls
      .background((surface ?? appearance.surface).shadow(appearance.style.shadow), in: shape)
      .overlay(shape.stroke(appearance.style.outline, lineWidth: 1).allowsHitTesting(false))
  }
}

/// Stable identity belongs to the model. A label may change with locale.
public struct DengBarDestination: Identifiable, Equatable, Sendable {
  public let id: String
  public let title: String
  public let systemImage: String?
  public let disabled: Bool
  var customIcon: DengUiIcon?
  var requiresAction = false

  public init(_ id: String, _ title: String, systemImage: String? = nil, disabled: Bool = false) {
    self.id = id
    self.title = title
    self.systemImage = systemImage
    self.disabled = disabled
  }
}

/// A single, reducer-owned page inside native tabs. Navigation never keeps
/// independent copies of the model, scroll view or input controls alive.
/// Hide the bar while a contextual toolbar occupies the bottom safe area.
public struct DengFloatingNavigationBar<Content: View>: View {
  private let destinations: [DengBarDestination]
  @Binding private var selection: String
  #if os(iOS)
    @State private var positions = DengTabScrollPositions()
  #endif
  private let hidden: Bool
  private let surface: Color?
  private let content: Content
  private var appearance = BarAppearance()

  public init(
    _ destinations: [DengBarDestination], selection: Binding<String>,
    hidden: Bool = false, surface: Color? = nil,
    @ViewBuilder content: () -> Content
  ) {
    self.destinations = destinations
    self._selection = selection
    self.hidden = hidden
    self.surface = surface
    self.content = content()
  }

  public var body: some View {
    #if os(iOS)
      bar.environment(\.dengTabScrollPositions, positions)
    #else
      inset
    #endif
  }

  #if os(iOS)
    @ViewBuilder private var bar: some View {
      if appearance.glass && (2...5).contains(destinations.count)
        && !destinations.contains(where: {
          $0.disabled || $0.requiresAction || $0.customIcon != nil
        })
        && destinations.contains(where: { $0.id == selection })
      {
        TabView(selection: Binding(get: { selection }, set: choose)) {
          ForEach(destinations) { destination in
            Group {
              if destination.id == selection { content } else { Color.clear }
            }
            .toolbar(hidden ? .hidden : .visible, for: .tabBar)
            .tabItem {
              if let symbol = destination.systemImage {
                Label(destination.title, systemImage: symbol)
              } else {
                Text(verbatim: destination.title)
              }
            }
            .tag(destination.id)
          }
        }
      } else {
        inset
      }
    }
  #endif

  private func choose(_ id: String) {
    guard !hidden, destinations.contains(where: { $0.id == id && !$0.disabled }) else { return }
    selection = id
  }

  private var inset: some View {
    content.safeAreaInset(edge: .bottom, spacing: 8) {
      if !hidden {
        DengFloatingToolbar(surface: surface) {
          ViewThatFits(in: .horizontal) {
            links.fixedSize(horizontal: true, vertical: false)
            ScrollViewReader { proxy in
              ScrollView(.horizontal, showsIndicators: false) { links }
                .fixedSize(horizontal: false, vertical: true)
                .onChange(of: selection, initial: true) { _, id in
                  proxy.scrollTo(id, anchor: .center)
                }
            }
          }
        }
        .padding([.horizontal, .bottom], 16)
      }
    }
  }

  private var links: some View {
    HStack(spacing: 4) {
      ForEach(destinations) { item in
        Button {
          choose(item.id)
        } label: {
          VStack(spacing: 2) {
            if let icon = item.customIcon {
              DengIconView(icon: icon)
            } else if let symbol = item.systemImage {
              Image(systemName: symbol).font(.body.weight(.semibold))
            }
            Text(verbatim: item.title).font(.caption.weight(.semibold))
          }
          .padding(.horizontal, 12).padding(.vertical, 4)
          .frame(minWidth: 76, minHeight: 48)
          .contentShape(Rectangle())
          .background(.tint.opacity(item.id == selection ? 0.14 : 0), in: Capsule())
        }
        .disabled(item.disabled)
        .accessibilityLabel(Text(verbatim: item.title))
        .accessibilityAddTraits(item.id == selection ? .isSelected : [])
        .dengControlID(item.id, disabled: item.disabled)
        .id(item.id)
      }
    }
  }
}

// MARK: - Semantic pages

struct DengUiFloatingBars: Codable, Equatable, Sendable {
  let navigation: String?
  let toolbar: String?
}

struct DengBarPlacement {
  let navigation: DengUiDestinations?
  let toolbar: DengUiSection?
  let commands: [DengUiButton]
}

extension DengUiScreen {
  /// Consume only complete, independent sections. An invalid hint must
  /// leave every original command available in the ordinary page layout.
  var barPlacement: DengBarPlacement? {
    guard let hint = floatingBars, let layout, style != nil else { return nil }
    let routes = destinations
    if let id = hint.navigation {
      guard let routes, routes.spec.section == id, routes.spec.style == "bottom",
        routes.section.composition == nil
      else { return nil }
    } else if navigation != nil || hint.toolbar == nil {
      return nil
    }
    guard let id = hint.toolbar else {
      return DengBarPlacement(navigation: routes, toolbar: nil, commands: [])
    }
    let i = routes == nil ? 0 : 1
    guard !id.isEmpty, id != hint.navigation, layout.indices.contains(i),
      layout[i].valid, layout[i].columns == 1, layout[i].count == 1,
      sections.indices.contains(i)
    else { return nil }
    let tools = sections[i]
    guard tools.id == id, tools.header?.isBlank == false, tools.footer == nil,
      tools.composition == nil, tools.reorderable != true, !tools.items.isEmpty
    else { return nil }
    var seen = Set(routes?.buttons.map(\.id) ?? [])
    var commands = [DengUiButton]()
    for item in tools.items {
      guard case .button(let button) = item, !button.id.isEmpty, !button.label.isBlank,
        seen.insert(button.id).inserted
      else { return nil }
      commands.append(button)
    }
    return DengBarPlacement(navigation: routes, toolbar: tools, commands: commands)
  }
}

struct DengPageBars<Content: View>: View {
  let bars: DengBarPlacement
  let palette: DengUiPalette
  let resolve: (String, [String: String]) -> String
  let trigger: (DengUiAction) -> Void
  @ViewBuilder let content: () -> Content
  @Environment(\.dynamicTypeSize) private var typeSize
  @Environment(\.dengBarStyle) private var style
  private var surface: Color { style.surface ?? Color(rgb: palette.surface) }

  private func destination(_ button: DengUiButton) -> DengBarDestination {
    let symbol = button.icon?.sfSymbolName
    var item = DengBarDestination(
      button.id, button.label.resolve(resolve),
      systemImage: symbol == "" ? nil : symbol, disabled: button.disabled)
    if symbol == "" { item.customIcon = button.icon }
    item.requiresAction =
      button.action.confirm != nil || button.action.openSheet != nil
      || button.action.dismissSheet
    return item
  }

  var body: some View {
    if let routes = bars.navigation {
      let selection = Binding(
        get: { routes.spec.selected },
        set: { id in
          guard bars.toolbar == nil,
            let button = routes.buttons.first(where: { $0.id == id && !$0.disabled })
          else { return }
          trigger(button.action)
        })
      DengFloatingNavigationBar(
        routes.buttons.map(destination), selection: selection,
        hidden: bars.toolbar != nil, surface: surface
      ) { pane }
    } else {
      pane
    }
  }

  private var pane: some View {
    content().background(Color(rgb: palette.page).ignoresSafeArea()).safeAreaInset(edge: .bottom, spacing: 8) {
      if let toolbar = bars.toolbar {
        Group {
          if typeSize.isAccessibilitySize && bars.commands.count <= 2 {
            commands(.vertical)
          } else {
            ViewThatFits(in: .horizontal) {
              commands(.horizontal).fixedSize(horizontal: true, vertical: false)
              if bars.commands.count <= 2 {
                commands(.vertical)
              } else {
                DengFloatingToolbar(surface: surface, inset: 8) {
                  ScrollView(.horizontal) { HStack(spacing: 8) { buttons } }
                    .fixedSize(horizontal: false, vertical: true)
                }
              }
            }
          }
        }
        .font(.body.weight(.semibold).monospacedDigit())
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: toolbar.header?.resolve(resolve) ?? ""))
        .padding([.horizontal, .bottom], 16)
      }
    }
  }

  private func commands(_ axis: Axis) -> some View {
    DengFloatingToolbar(surface: surface, inset: 8, spacing: 8, axis: axis) {
      buttons
    }
  }

  private var buttons: some View {
    ForEach(bars.commands, id: \.id) { command in
      Button(role: command.role == .destructive ? .destructive : nil) {
        trigger(command.action)
      } label: {
        HStack(spacing: 6) {
          if let icon = command.icon { DengIconView(icon: icon) }
          Text(verbatim: command.label.resolve(resolve))
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 16)
        .frame(minWidth: 48, minHeight: 48)
        .contentShape(Rectangle())
      }
      .disabled(command.disabled)
      .dengControlID(command.id, disabled: command.disabled)
    }
  }
}
