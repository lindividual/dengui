import AppKit
import SwiftUI

struct TodoItemVM: Decodable, Identifiable, Equatable, Sendable {
  let id: Int32
  let title: String
  let done: Bool
}

struct TodoCountsVM: Decodable, Equatable, Sendable {
  let all: Int
  let active: Int
  let done: Int
}

struct TodoViewModel: Decodable, Equatable, Sendable {
  let items: [TodoItemVM]
  let draft: String
  let canAdd: Bool
  let filter: String
  let counts: TodoCountsVM
  let canClearCompleted: Bool
  let emptyMessage: String
  let toast: String?
  let hydrated: Bool
  let compact: Bool

  enum CodingKeys: String, CodingKey {
    case items
    case draft
    case canAdd = "can_add"
    case filter
    case counts
    case canClearCompleted = "can_clear_completed"
    case emptyMessage = "empty_message"
    case toast
    case hydrated
    case compact
  }

  static let empty = TodoViewModel(
    items: [],
    draft: "",
    canAdd: false,
    filter: "all",
    counts: TodoCountsVM(all: 0, active: 0, done: 0),
    canClearCompleted: false,
    emptyMessage: "",
    toast: nil,
    hydrated: false,
    compact: false
  )
}

enum TodoFilter: String, CaseIterable, Identifiable {
  case all
  case active
  case done

  var id: String { rawValue }

  var label: String {
    switch self {
    case .all: return "All"
    case .active: return "Active"
    case .done: return "Done"
    }
  }
}

private enum TodoEventPayload: Encodable {
  case editDraft(String)
  case add
  case toggle(Int32)
  case delete(Int32)
  case clearCompleted
  case setFilter(String)

  enum CodingKeys: String, CodingKey {
    case type
    case text
    case id
    case filter
  }

  func encode(to encoder: Encoder) throws {
    var container = encoder.container(keyedBy: CodingKeys.self)
    switch self {
    case .editDraft(let text):
      try container.encode("edit_draft", forKey: .type)
      try container.encode(text, forKey: .text)
    case .add:
      try container.encode("add", forKey: .type)
    case .toggle(let id):
      try container.encode("toggle", forKey: .type)
      try container.encode(id, forKey: .id)
    case .delete(let id):
      try container.encode("delete", forKey: .type)
      try container.encode(id, forKey: .id)
    case .clearCompleted:
      try container.encode("clear_completed", forKey: .type)
    case .setFilter(let filter):
      try container.encode("set_filter", forKey: .type)
      try container.encode(filter, forKey: .filter)
    }
  }
}

struct TodoContentView: View {
  @ObservedObject var core: DengCore<TodoViewModel>
  @Environment(\.colorScheme) private var colorScheme
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  private var vm: TodoViewModel { core.viewModel }

  private var filterBinding: Binding<TodoFilter> {
    Binding(
      get: { TodoFilter(rawValue: vm.filter) ?? .all },
      set: { core.dispatch(TodoEventPayload.setFilter($0.rawValue)) }
    )
  }

  private var draftBinding: Binding<String> {
    Binding(
      get: { vm.draft },
      set: { core.dispatch(TodoEventPayload.editDraft($0)) }
    )
  }

  private func countFor(_ filter: TodoFilter) -> Int {
    switch filter {
    case .all: return vm.counts.all
    case .active: return vm.counts.active
    case .done: return vm.counts.done
    }
  }

  private func pushEnvironment(_ size: CGSize) {
    core.setEnvironment([
      "os": .string("macos"),
      "host": .string("swiftui"),
      "viewport_width": .number(Double(size.width)),
      "viewport_height": .number(Double(size.height)),
      "color_scheme": .string(colorScheme == .dark ? "dark" : "light"),
      "reduce_motion": .bool(reduceMotion),
      "lifecycle": .string("active"),
    ])
  }

  var body: some View {
    GeometryReader { proxy in
      VStack(spacing: 0) {
        header
        Divider()
        filterBar
        listBody
        Divider()
        composer
      }
      .overlay(alignment: .bottom) {
        if let toast = vm.toast {
          Text(toast)
            .font(.callout.weight(.medium))
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(.regularMaterial, in: Capsule())
            .shadow(radius: 6, y: 2)
            .padding(.bottom, 64)
            .transition(.opacity.combined(with: .move(edge: .bottom)))
        }
      }
      .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: vm.toast)
      .onAppear {
        pushEnvironment(proxy.size)
      }
      .onChange(of: proxy.size) { _, newSize in
        pushEnvironment(newSize)
      }
      .onChange(of: colorScheme) { _, _ in
        pushEnvironment(proxy.size)
      }
      .onChange(of: reduceMotion) { _, _ in
        pushEnvironment(proxy.size)
      }
    }
    .frame(minWidth: 360, minHeight: 460)
  }

  private var header: some View {
    HStack(alignment: .firstTextBaseline) {
      VStack(alignment: .leading, spacing: 2) {
        Text("Todos")
          .font(.largeTitle.bold())
        Text("\(vm.counts.active) remaining · \(vm.counts.done) done")
          .font(.subheadline)
          .foregroundStyle(.secondary)
      }
      Spacer()
      if vm.canClearCompleted {
        Button("Clear Completed") {
          core.dispatch(TodoEventPayload.clearCompleted)
        }
        .buttonStyle(.borderless)
      }
    }
    .padding(.horizontal, 20)
    .padding(.vertical, 14)
  }

  private var filterBar: some View {
    Picker("Filter", selection: filterBinding) {
      ForEach(TodoFilter.allCases) { filter in
        Text("\(filter.label) (\(countFor(filter)))").tag(filter)
      }
    }
    .pickerStyle(.segmented)
    .labelsHidden()
    .padding(.horizontal, 20)
    .padding(.vertical, 10)
  }

  @ViewBuilder
  private var listBody: some View {
    if vm.items.isEmpty {
      VStack(spacing: 10) {
        Spacer()
        Image(systemName: "checklist")
          .font(.system(size: 34))
          .foregroundStyle(.secondary)
        Text(vm.emptyMessage)
          .font(.body)
          .foregroundStyle(.secondary)
        Spacer()
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity)
    } else {
      List {
        ForEach(vm.items) { item in
          TodoRowView(
            item: item,
            onToggle: { core.dispatch(TodoEventPayload.toggle(item.id)) },
            onDelete: { core.dispatch(TodoEventPayload.delete(item.id)) }
          )
        }
      }
      .listStyle(.inset)
    }
  }

  private var composer: some View {
    HStack(spacing: 10) {
      TextField("What needs doing?", text: draftBinding)
        .textFieldStyle(.roundedBorder)
        .onSubmit {
          core.dispatch(TodoEventPayload.add)
        }
      Button("Add") {
        core.dispatch(TodoEventPayload.add)
      }
      .buttonStyle(.borderedProminent)
      .disabled(!vm.canAdd)
    }
    .padding(.horizontal, 20)
    .padding(.vertical, 12)
  }
}

private struct TodoRowView: View {
  let item: TodoItemVM
  let onToggle: () -> Void
  let onDelete: () -> Void
  @State private var hovering = false

  var body: some View {
    HStack(spacing: 12) {
      Button(action: onToggle) {
        Image(systemName: item.done ? "checkmark.circle.fill" : "circle")
          .font(.title3)
          .foregroundStyle(item.done ? Color.accentColor : Color.secondary)
      }
      .buttonStyle(.plain)
      .accessibilityLabel(item.done ? "Mark incomplete" : "Mark complete")

      Text(item.title)
        .strikethrough(item.done)
        .foregroundStyle(item.done ? .secondary : .primary)
        .frame(maxWidth: .infinity, alignment: .leading)

      Button(role: .destructive, action: onDelete) {
        Image(systemName: "trash")
          .foregroundStyle(.secondary)
      }
      .buttonStyle(.plain)
      .opacity(hovering ? 1 : 0.35)
      .accessibilityLabel("Delete \(item.title)")
    }
    .padding(.vertical, 4)
    .onHover { hovering = $0 }
  }
}

@MainActor
private final class AppDelegate: NSObject, NSApplicationDelegate {
  let core = DengCore<TodoViewModel>(initial: .empty)
  private var window: NSWindow?

  func applicationDidFinishLaunching(_ notification: Notification) {
    core.start()

    let coreRef = core
    DebugServer.startIfRequested { [weak self] line in
      if Thread.isMainThread {
        return MainActor.assumeIsolated {
          let view = self?.window?.contentView ?? NSApp.windows.first?.contentView
          return hostCaptureResponse(line, view: view) ?? coreRef.handleDebugCommand(line)
        }
      }
      var response = ""
      DispatchQueue.main.sync {
        response = MainActor.assumeIsolated {
          let view = self?.window?.contentView ?? NSApp.windows.first?.contentView
          return hostCaptureResponse(line, view: view) ?? coreRef.handleDebugCommand(line)
        }
      }
      return response
    }

    let hosting = NSHostingController(rootView: TodoContentView(core: core))
    let window = NSWindow(
      contentRect: NSRect(x: 200, y: 200, width: 520, height: 640),
      styleMask: [.titled, .closable, .miniaturizable, .resizable],
      backing: .buffered,
      defer: false
    )
    window.title = "dengui Todos"
    window.contentViewController = hosting
    window.makeKeyAndOrderFront(nil)
    self.window = window

    NSApp.setActivationPolicy(.regular)
    NSApp.activate(ignoringOtherApps: true)
  }

  func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
    true
  }
}

@main
enum TodoMacMain {
  @MainActor
  static func main() {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.run()
  }
}
