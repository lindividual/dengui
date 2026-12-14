import Foundation
import SwiftUI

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
