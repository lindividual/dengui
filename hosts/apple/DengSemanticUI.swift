import Foundation
import SwiftUI
import Combine
import Observation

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
          case .row(_, _, _, _, _, _, _, false, let current?, _, _) =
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
    case .row(let id, _, _, _, _, let tone, _, _, let action, _, _):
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
  @Environment(\.dengSlots) private var slots

  private func isSelected(_ item: DengUiItem) -> Bool {
    let activeSelected = (slots?.transient.hasSynced == true) ? slots?.transient.selectedRow : selectedRow
    guard let activeSelected else { return false }
    switch item {
    case .row(let id, _, _, _, _, _, _, _, _, _, _):
      return activeSelected == id
    default: return false
    }
  }

  var body: some View {
    if let item = load() {
      let selected = isSelected(item)
      DengSemanticItemRow(item: item, resolveText: resolveText, avatarView: avatarView, onTrigger: onTrigger,
                          palette: palette, isCard: cardRadius != nil)
        .environment(\.dengSlots, nil)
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
    runtime.observeScreen(
      key: slice,
      owner: box,
      as: DengUiScreen.self,
      applyDecoded: { [weak box] decoded in
        box?.apply(decoded: decoded)
      },
      applyRaw: { [weak box] raw in
        box?.apply(rawSlice: raw)
      },
      applyBinaryPatch: { [weak box] patch in
        box?.apply(binaryPatch: patch)
      }
    )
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
    if screen.id.isEmpty && screen.style == nil {
      Color.clear
    } else {
      content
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
  @State private var navPath: [String] = []
  @State private var syncingNavPath = false
  @State private var hostVarStore = DengHostVarStore()
  @Namespace private var matchedNamespace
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

  @ViewBuilder
  private var rootContent: some View {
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

  var body: some View {
    Group {
      if isModalSheet {
        rootContent
      } else {
        NavigationStack(path: $navPath) {
          rootContent
            .navigationDestination(for: String.self) { entryId in
              if let nav = screen.navStack,
                 let entry = nav.entries.first(where: { $0.id == entryId }) {
                navStackDestination(entry)
              } else {
                EmptyView()
              }
            }
        }
        .onChange(of: screen.navStack?.entries.map(\.id) ?? [], initial: true) { _, targetIds in
          if navPath != targetIds {
            syncingNavPath = true
            navPath = targetIds
            syncingNavPath = false
          }
        }
        .onChange(of: navPath) { _, nextPath in
          guard !syncingNavPath, let nav = screen.navStack else { return }
          if nextPath.count < nav.entries.count {
            handleAction(nav.onPop)
          }
        }
      }
    }
      .environment(\.dengMatchedNamespace, matchedNamespace)
      .environment(\.dengHostVars, hostVarStore)
      .environment(\.dengFocusRelay, focusRelay)
      .background {
        DengFocusObserverView(fallback: screen.focus, focusRelay: focusRelay)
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
        get: { (split || usesFullScreenCover) ? nil : presentedSheet },
        set: { [presented = activeSheetId] next in
          guard !split, !usesFullScreenCover, currentPresentation == screen.presentation else { return }
          if let next { activeSheetId = next.id } else { dismissSheet(presented) }
        }
      )) { sheet in
        sheetPresentationContent(sheet)
      }
      #if os(iOS)
      .fullScreenCover(item: Binding(
        get: { usesFullScreenCover ? presentedSheet : nil },
        set: { [presented = activeSheetId] next in
          guard usesFullScreenCover, currentPresentation == screen.presentation else { return }
          if let next { activeSheetId = next.id } else { dismissSheet(presented) }
        }
      )) { sheet in
        sheetPresentationContent(sheet)
      }
      #endif

      .environment(\.dengActivePopover, (!isModalSheet ? screen.popover : nil).map { pop in
        DengActivePopoverBox(
          popover: pop,
          dismiss: { handleAction(pop.onDismiss) },
          renderContent: { AnyView(popoverContentView(pop)) }
        )
      })
      .overlayPreferenceValue(DengAnchorBoundsKey.self) { anchors in
        if !isModalSheet, let pop = screen.popover, anchors[pop.anchorId] == nil {
          popoverOverlay(pop, anchor: nil)
        }
      }
      .overlay(alignment: .bottom) {
        if !isModalSheet {
          DengToastOverlayView(
            fallback: screen.toast,
            style: screen.style,
            bottomContentInset: bottomContentInset,
            resolveText: resolveText,
            onAction: handleAction
          )
        }
      }
      .background { shortcutLayer }
  }

  private var usesFullScreenCover: Bool {
    #if os(iOS)
    return !split && screen.presentation?.placement == "fullscreen"
    #else
    return false
    #endif
  }

  @ViewBuilder
  private func sheetPresentationContent(_ sheet: DengUiSheet) -> some View {
    let palette = screen.style.map { scheme == .dark ? $0.dark : $0.light }
    let base = NavigationStack {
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
    if screen.presentation?.placement == "bottom" {
      base.presentationDetents([.medium, .large])
    } else {
      base
    }
  }

  @ViewBuilder
  private func navStackDestination(_ entry: DengUiNavEntry) -> some View {
    DengSemanticListView(
      screen: DengUiScreen(
        id: entry.id, title: entry.title, titleMode: .inline,
        sections: entry.sections, sheets: [], style: screen.style
      ),
      resolveText: resolveText,
      dispatchJSON: dispatchJSON,
      avatarView: avatarView,
      rowProvider: rowProvider,
      isModalSheet: true
    )
    .navigationTitle(entry.title.resolve(resolveText))
    #if os(iOS)
    .navigationBarTitleDisplayMode(.inline)
    #endif
    .environment(\.dengMatchedNamespace, matchedNamespace)
    .environment(\.dengHostVars, hostVarStore)
  }

  @ViewBuilder
  private func popoverContentView(_ pop: DengUiPopover) -> some View {
    DengSemanticListView(
      screen: DengUiScreen(
        id: pop.id, title: .literal(""), titleMode: .inline,
        sections: pop.sections, sheets: [], style: screen.style
      ),
      resolveText: resolveText,
      dispatchJSON: dispatchJSON,
      avatarView: avatarView,
      rowProvider: rowProvider,
      isModalSheet: true
    )
    .frame(minWidth: 240, idealWidth: 300, maxWidth: 340, minHeight: 120, maxHeight: 380)
    .presentationCompactAdaptation(.popover)
  }

  @ViewBuilder
  private func popoverOverlay(_ pop: DengUiPopover, anchor: Anchor<CGRect>?) -> some View {
    let palette = screen.style.map { scheme == .dark ? $0.dark : $0.light }
    let alignment: Alignment = switch pop.edge {
    case "top": .top
    case "leading": .leading
    case "trailing": .trailing
    default: .bottom
    }
    GeometryReader { proxy in
      let card = popoverContentView(pop)
        .frame(maxWidth: min(340, max(220, proxy.size.width - 24)), maxHeight: min(380, max(160, proxy.size.height - 24)))
      .background(palette.map { Color(rgb: $0.surface) } ?? Color.primary.opacity(0.05))
      .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
      .shadow(color: Color.black.opacity(0.22), radius: 16, x: 0, y: 6)

      ZStack(alignment: anchor == nil ? alignment : .topLeading) {
        Color.black.opacity(0.18)
          .ignoresSafeArea()
          .onTapGesture { handleAction(pop.onDismiss) }
        if let anchor {
          let anchorRect = proxy[anchor]
          let popSize = CGSize(
            width: min(340, max(220, proxy.size.width - 24)),
            height: min(380, max(160, proxy.size.height - 24))
          )
          let placed = DengPopoverLayout.resolve(
            preferredEdge: pop.edge,
            anchor: anchorRect,
            containerSize: proxy.size,
            popoverSize: popSize
          )
          card
            .offset(x: placed.origin.x, y: placed.origin.y)
        } else {
          card.padding(20)
        }
      }
    }
    .dengControlID(pop.id, takesTap: false)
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
      ScrollViewReader { scrollProxy in
        Group {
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
        .background {
          DengScrollObserverView(fallback: screen.scrollTo, proxy: scrollProxy)
        }
      }
    }
  }

  @ViewBuilder
  private func applyRefresh<Content: View>(_ view: Content) -> some View {
    if let refresh = screen.refresh {
      view.refreshable {
        if !refresh.refreshing { handleAction(refresh.action) }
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
      } else if let grid = section.grid {
        LazyVGrid(columns: gridColumns(grid), spacing: CGFloat(grid.spacing)) {
          ForEach(rows, id: \.key) { key, _, item in
            semanticRow(item, palette: palette, motion: motion)
              .frame(maxWidth: .infinity, alignment: .leading)
              .padding(.horizontal, item.drawsRowInsets ? 0 : 12)
              .padding(.vertical, item.drawsRowInsets ? 0 : 12)
              .background(Color(rgb: palette.surface))
              .clipShape(RoundedRectangle(cornerRadius: CGFloat(style.radius), style: .continuous))
              .id(key)
          }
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

  private func gridColumns(_ grid: DengUiGridLayout) -> [GridItem] {
    let gap = CGFloat(grid.spacing)
    if let minW = grid.minWidth {
      return [GridItem(.adaptive(minimum: CGFloat(max(40, minW))), spacing: gap)]
    }
    let count = max(1, min(12, grid.columns ?? 2))
    return Array(repeating: GridItem(.flexible(), spacing: gap), count: count)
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
    return ScrollViewReader { scrollProxy in
      applyRefresh(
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
              } else if let grid = section.grid {
                LazyVGrid(columns: gridColumns(grid), spacing: CGFloat(grid.spacing)) {
                  ForEach(section.rows, id: \.key) { key, _, item in
                    semanticRow(item, palette: nil, motion: nil)
                      .frame(maxWidth: .infinity, alignment: .leading)
                      .id(key)
                  }
                }
              } else {
                ForEach(section.rows, id: \.key) { _, _, item in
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
      .background {
        DengScrollObserverView(fallback: screen.scrollTo, proxy: scrollProxy)
      }
    }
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
      .anchorPreference(key: DengAnchorBoundsKey.self, value: .bounds) { [id: $0] }
      .modifier(DengNativePopoverModifier(controlID: id))
    #else
    accessibilityIdentifier(id)
      .anchorPreference(key: DengAnchorBoundsKey.self, value: .bounds) { [id: $0] }
      .modifier(DengNativePopoverModifier(controlID: id))
      #if DENGUI_SEMANTIC_PROBE && os(macOS)
      .background(DengControlFrame(id: id, disabled: disabled, takesTap: takesTap).allowsHitTesting(false))
      #endif
    #endif
  }
}

@MainActor
final class DengActivePopoverBox {
  let popover: DengUiPopover
  let dismiss: @MainActor () -> Void
  let renderContent: @MainActor () -> AnyView
  init(popover: DengUiPopover, dismiss: @escaping @MainActor () -> Void, renderContent: @escaping @MainActor () -> AnyView) {
    self.popover = popover
    self.dismiss = dismiss
    self.renderContent = renderContent
  }
}

private struct DengActivePopoverKey: EnvironmentKey {
  static let defaultValue: DengActivePopoverBox? = nil
}

extension EnvironmentValues {
  var dengActivePopover: DengActivePopoverBox? {
    get { self[DengActivePopoverKey.self] }
    set { self[DengActivePopoverKey.self] = newValue }
  }
}

private struct DengNativePopoverModifier: ViewModifier {
  let controlID: String
  @Environment(\.dengActivePopover) private var activePopover

  func body(content: Content) -> some View {
    let isPresented = Binding<Bool>(
      get: { activePopover?.popover.anchorId == controlID },
      set: { next in
        if !next, activePopover?.popover.anchorId == controlID {
          activePopover?.dismiss()
        }
      }
    )
    let arrowEdge = DengPopoverLayout.arrowEdge(for: activePopover?.popover.edge ?? "bottom")
    content.popover(isPresented: isPresented, arrowEdge: arrowEdge) {
      if let activePopover, activePopover.popover.anchorId == controlID {
        activePopover.renderContent()
      }
    }
  }
}

private struct DengAnchorBoundsKey: PreferenceKey {
  static let defaultValue: [String: Anchor<CGRect>] = [:]
  static func reduce(value: inout [String: Anchor<CGRect>], nextValue: () -> [String: Anchor<CGRect>]) {
    value.merge(nextValue(), uniquingKeysWith: { _, new in new })
  }
}

enum DengPopoverLayout {
  struct Placement: Equatable {
    let edge: String
    let origin: CGPoint
  }

  static func arrowEdge(for edge: String) -> Edge {
    switch edge {
    case "top": .bottom
    case "leading": .trailing
    case "trailing": .leading
    default: .top
    }
  }

  static func resolve(
    preferredEdge: String,
    anchor: CGRect,
    containerSize: CGSize,
    popoverSize: CGSize,
    gap: CGFloat = 8,
    pad: CGFloat = 12
  ) -> Placement {
    let spaceAbove = anchor.minY - gap - pad
    let spaceBelow = containerSize.height - anchor.maxY - gap - pad
    let spaceLeft = anchor.minX - gap - pad
    let spaceRight = containerSize.width - anchor.maxX - gap - pad
    var resolved = preferredEdge
    if preferredEdge == "bottom" && spaceBelow < popoverSize.height && spaceAbove > spaceBelow {
      resolved = "top"
    } else if preferredEdge == "top" && spaceAbove < popoverSize.height && spaceBelow > spaceAbove {
      resolved = "bottom"
    } else if preferredEdge == "trailing" && spaceRight < popoverSize.width && spaceLeft > spaceRight {
      resolved = "leading"
    } else if preferredEdge == "leading" && spaceLeft < popoverSize.width && spaceRight > spaceLeft {
      resolved = "trailing"
    }
    var x = anchor.minX
    var y = anchor.maxY + gap
    switch resolved {
    case "top":
      y = anchor.minY - popoverSize.height - gap
    case "trailing":
      x = anchor.maxX + gap
      y = anchor.minY
    case "leading":
      x = anchor.minX - popoverSize.width - gap
      y = anchor.minY
    default:
      break
    }
    let maxX = max(pad, containerSize.width - popoverSize.width - pad)
    let maxY = max(pad, containerSize.height - popoverSize.height - pad)
    return Placement(
      edge: resolved,
      origin: CGPoint(x: min(max(pad, x), maxX), y: min(max(pad, y), maxY))
    )
  }
}

private struct DengFocusObserverView: View {
  let fallback: DengUiFocus?
  let focusRelay: DengFocusRelay
  @Environment(\.dengSlots) private var slots

  private var activeFocus: DengUiFocus? {
    (slots?.transient.hasSynced == true) ? slots?.transient.focus : fallback
  }

  var body: some View {
    Color.clear
      .frame(width: 0, height: 0)
      .allowsHitTesting(false)
      .accessibilityHidden(true)
      .onChange(of: activeFocus, initial: true) { _, next in
        focusRelay.request(next)
      }
  }
}

private struct DengScrollObserverView: View {
  let fallback: DengUiScrollTarget?
  let proxy: ScrollViewProxy
  @Environment(\.dengSlots) private var slots
  @State private var lastConsumed: DengUiScrollTarget? = nil

  private var activeScrollTo: DengUiScrollTarget? {
    (slots?.transient.hasSynced == true) ? slots?.transient.scrollTo : fallback
  }

  private func performScroll(_ target: DengUiScrollTarget?) {
    guard let target, target != lastConsumed else { return }
    lastConsumed = target
    let anchor: UnitPoint = switch target.anchor {
    case .start: .top
    case .center: .center
    case .end: .bottom
    }
    if target.animated {
      withAnimation {
        proxy.scrollTo(target.id, anchor: anchor)
      }
    } else {
      proxy.scrollTo(target.id, anchor: anchor)
    }
  }

  var body: some View {
    Color.clear
      .frame(width: 0, height: 0)
      .allowsHitTesting(false)
      .accessibilityHidden(true)
      .onChange(of: activeScrollTo, initial: true) { _, next in
        performScroll(next)
      }
  }
}

private struct DengToastOverlayView: View {
  let fallback: DengUiToast?
  let style: DengUiStyle?
  let bottomContentInset: CGFloat
  let resolveText: (String, [String: String]) -> String
  let onAction: (DengUiAction) -> Void
  @State private var dismissedToastId: String? = nil
  @Environment(\.dengSlots) private var slots
  @Environment(\.dengLabels) private var labels
  @Environment(\.colorScheme) private var scheme
  @Environment(\.dengReduceMotion) private var reduceMotion

  private var activeToast: DengUiToast? {
    (slots?.transient.hasSynced == true) ? slots?.transient.toast : fallback
  }

  var body: some View {
    Group {
      if let toast = activeToast, dismissedToastId != toast.id {
        toastCard(toast)
          .padding(.horizontal, 16)
          .padding(.bottom, max(16, bottomContentInset + 12))
          .transition(reduceMotion ? .identity : .move(edge: .bottom).combined(with: .opacity))
      }
    }
    .animation(reduceMotion ? nil : .snappy(duration: 0.22), value: activeToast?.id)
    .task(id: activeToast?.id) {
      guard let toast = activeToast else { return }
      if dismissedToastId != toast.id { dismissedToastId = nil }
      guard toast.durationMs > 0 else { return }
      try? await Task.sleep(for: .milliseconds(toast.durationMs))
      guard !Task.isCancelled, activeToast?.id == toast.id, dismissedToastId != toast.id else { return }
      dismissedToastId = toast.id
      if let onDismiss = toast.onDismiss { onAction(onDismiss) }
    }
  }

  @ViewBuilder
  private func toastCard(_ toast: DengUiToast) -> some View {
    let iconName: String = switch toast.tone {
    case .positive: "checkmark.circle.fill"
    case .warning: "exclamationmark.triangle.fill"
    case .destructive: "exclamationmark.circle.fill"
    case .default, .secondary, .accent: "info.circle.fill"
    }
    let palette = style.map { scheme == .dark ? $0.dark : $0.light }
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
          onAction(btn.action)
        }
        .buttonStyle(.borderedProminent)
        .controlSize(.small)
        .disabled(btn.disabled)
      }
      Button {
        dismissedToastId = toast.id
        if let onDismiss = toast.onDismiss { onAction(onDismiss) }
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
