import Foundation
import SwiftUI
import Combine
import Observation

struct DengSemanticActionControl<Label: View>: View {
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
    case .row(_, let title, let subtitle, let value, _, _, let accessory, _, _, let actions, _):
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
    case .menu(_, let title, _, _, let actions, _):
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
final class DengRowActions: Equatable {
  let events = PassthroughSubject<DengUiAction, Never>()
  nonisolated static func == (lhs: DengRowActions, rhs: DengRowActions) -> Bool { lhs === rhs }
}

struct DengResolvedRow: View, Equatable {
  let input: DengRowInput
  let palette: DengUiPalette?
  let actions: DengRowActions

  var body: some View {
    DengSemanticItemRow(item: input.item, resolveText: input.resolve, avatarView: nil,
                        onTrigger: actions.events.send, palette: palette, isCard: palette != nil)
  }
}

extension DengUiItem {
  var drawsRowInsets: Bool {
    switch self {
    case .row: true
    default: false
    }
  }
}

struct DengSlotNavigationTitleModifier: ViewModifier {
  let fallback: DengUiText
  let resolveText: (String, [String: String]) -> String
  @Environment(\.dengSlots) private var slots

  func body(content: Content) -> some View {
    let active = slots?.titleCell.title ?? fallback
    content.navigationTitle(active.resolve(resolveText))
  }
}

struct DengSlotTitleTextView: View {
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
    let activeCompleted: Int32? = (cell?.hasProgressCompleted == true) ? cell?.progressCompleted : fallbackCompleted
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

struct DengSearchBar: View {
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
    case .row(let id, let title, let subtitle, let value, let icon, let tone, let accessory, let disabled, let action, let actions, let content):
      let customSlot = content.flatMap { $0.validPassive ? $0 : nil }
      let base = Group {
        if let action {
          DengSemanticActionControl(
            action: action,
            role: tone == .destructive ? .destructive : nil,
            disabled: disabled,
            onTrigger: onTrigger
          ) {
            if let slot = customSlot {
              DengNodeView(node: slot, items: [], resolve: resolveText, activate: onTrigger, render: { _ in AnyView(EmptyView()) })
                .contentShape(Rectangle())
            } else {
              rowLabel(id: id, title, subtitle, value, icon, tone, accessory)
                .contentShape(Rectangle())
            }
          }
          .buttonStyle(.plain)
          .accessibilityLabel(Text(title.resolve(resolveText)))
          .dengControlID(id, disabled: disabled)
        } else if let slot = customSlot {
          DengNodeView(node: slot, items: [], resolve: resolveText, activate: onTrigger, render: { _ in AnyView(EmptyView()) })
            .accessibilityLabel(Text(title.resolve(resolveText)))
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

    case .menu(let id, let title, let icon, let disabled, let actions, let content):
      Menu {
        rowActionButtons(actions)
      } label: {
        if let slot = content, slot.validPassive {
          DengNodeView(node: slot, items: [], resolve: resolveText, activate: onTrigger, render: { _ in AnyView(EmptyView()) })
            .contentShape(Rectangle())
        } else {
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
      }
      .disabled(disabled)
      .accessibilityLabel(Text(title.resolve(resolveText)))
      .dengControlID(id, disabled: disabled)

    case .button(let btn):
      if let slot = btn.checkedContent {
        DengSemanticActionControl(
          action: btn.action,
          role: btn.role == .destructive ? .destructive : nil,
          disabled: btn.disabled,
          onTrigger: onTrigger
        ) {
          DengNodeView(node: slot, items: [], resolve: resolveText, activate: onTrigger, render: { _ in AnyView(EmptyView()) })
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(btn.label.resolve(resolveText)))
        .dengControlID(btn.id, disabled: btn.disabled)
      } else if let look = btn.look {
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

private struct DengTextView: View {
  let text: DengUiText
  let resolveText: (String, [String: String]) -> String
  @Environment(\.dengButtonPalette) private var palette

  @ViewBuilder
  private var core: some View {
    switch text {
    case .rich:
      Text(text.attributedString(palette: palette, resolveText: resolveText))
        .lineLimit(text.richLineLimit)
    case .literal, .key:
      Text(text.resolve(resolveText))
    }
  }

  var body: some View {
    if text.richSelectable {
      core.textSelection(.enabled)
    } else {
      core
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
    let activeSub: DengUiText? = (cell?.hasSubtitle == true) ? cell?.subtitle : fallbackSubtitle
    VStack(alignment: .leading, spacing: 2) {
      DengTextView(text: activeTitle, resolveText: resolver)
        .foregroundStyle(titleColor)
      if let activeSub {
        DengTextView(text: activeSub, resolveText: resolver)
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
    let activeValue: DengUiText? = (cell?.hasValueText == true) ? cell?.valueText : fallbackValue
    if let activeValue {
      DengTextView(text: activeValue, resolveText: resolver)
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

struct DengReorderableSectionList: View {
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
              Group {
                if let slot = row.cellContents?[ci], slot.validInteractiveSlot {
                  DengNodeView(node: slot, items: [], resolve: resolveText, activate: onRow, render: { _ in AnyView(EmptyView()) })
                } else {
                  Text(row.cells[ci].resolve(resolveText))
                    .font(.subheadline)
                    .monospacedDigit()
                }
              }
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
    let activeLabel: DengUiText? = (cell?.hasLabelText == true) ? cell?.labelText : fallbackLabel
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
