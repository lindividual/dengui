import SwiftUI
import UIKit

@MainActor
private func activeKeyWindow() -> UIWindow? {
  let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
  for scene in scenes {
    if let key = scene.windows.first(where: { $0.isKeyWindow }) { return key }
    if let first = scene.windows.first { return first }
  }
  return nil
}

struct TodoIOSContentView: View {
  @ObservedObject var core: DengCore<TodoViewModel>
  @Environment(\.colorScheme) private var colorScheme
  @Environment(\.scenePhase) private var scenePhase
  @Environment(\.horizontalSizeClass) private var horizontalSizeClass
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var keyboardVisible = false
  @State private var keyboardInset = 0.0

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

  private func pushEnvironment(_ proxy: GeometryProxy) {
    let insets = proxy.safeAreaInsets
    let lifecycle: String
    switch scenePhase {
    case .active: lifecycle = "active"
    case .inactive: lifecycle = "inactive"
    case .background: lifecycle = "background"
    @unknown default: lifecycle = "active"
    }
    let sizeClass = horizontalSizeClass == .compact ? "compact" : "regular"
    core.setEnvironment([
      "os": .string("ios"),
      "host": .string("swiftui"),
      "viewport_width": .number(Double(proxy.size.width)),
      "viewport_height": .number(Double(proxy.size.height)),
      "safe_area_top": .number(Double(insets.top)),
      "safe_area_bottom": .number(Double(insets.bottom)),
      "safe_area_leading": .number(Double(insets.leading)),
      "safe_area_trailing": .number(Double(insets.trailing)),
      "keyboard_visible": .bool(keyboardVisible),
      "keyboard_bottom_inset": .number(keyboardInset),
      "horizontal_size_class": .string(sizeClass),
      "color_scheme": .string(colorScheme == .dark ? "dark" : "light"),
      "reduce_motion": .bool(reduceMotion),
      "lifecycle": .string(lifecycle),
    ])
  }

  var body: some View {
    GeometryReader { proxy in
      NavigationStack {
        VStack(spacing: 0) {
          Picker("Filter", selection: filterBinding) {
            ForEach(TodoFilter.allCases) { filter in
              Text("\(filter.label) (\(countFor(filter)))").tag(filter)
            }
          }
          .pickerStyle(.segmented)
          .padding(.horizontal, 16)
          .padding(.vertical, 8)

          if vm.items.isEmpty {
            ContentUnavailableView(
              "No Tasks",
              systemImage: "checklist",
              description: Text(vm.emptyMessage)
            )
          } else {
            List {
              ForEach(vm.items) { item in
                Button {
                  core.dispatch(TodoEventPayload.toggle(item.id))
                } label: {
                  HStack(spacing: 12) {
                    Image(systemName: item.done ? "checkmark.circle.fill" : "circle")
                      .font(.title3)
                      .foregroundStyle(item.done ? Color.accentColor : Color.secondary)
                    Text(item.title)
                      .strikethrough(item.done)
                      .foregroundStyle(item.done ? .secondary : .primary)
                  }
                }
                .buttonStyle(.plain)
                .swipeActions(edge: .trailing) {
                  Button(role: .destructive) {
                    core.dispatch(TodoEventPayload.delete(item.id))
                  } label: {
                    Label("Delete", systemImage: "trash")
                  }
                }
              }
            }
            .listStyle(.insetGrouped)
          }
        }
        .navigationTitle("Todos")
        .toolbar {
          ToolbarItem(placement: .topBarLeading) {
            Text("\(vm.counts.active) left")
              .font(.subheadline)
              .foregroundStyle(.secondary)
          }
          if vm.canClearCompleted {
            ToolbarItem(placement: .topBarTrailing) {
              Button("Clear Done") {
                core.dispatch(TodoEventPayload.clearCompleted)
              }
            }
          }
        }
        .safeAreaInset(edge: .bottom) {
          HStack(spacing: 10) {
            TextField("What needs doing?", text: draftBinding)
              .textFieldStyle(.roundedBorder)
              .submitLabel(.done)
              .onSubmit {
                core.dispatch(TodoEventPayload.add)
              }
            Button("Add") {
              core.dispatch(TodoEventPayload.add)
            }
            .buttonStyle(.borderedProminent)
            .disabled(!vm.canAdd)
          }
          .padding(.horizontal, 16)
          .padding(.vertical, 10)
          .background(.bar)
        }
        .overlay(alignment: .bottom) {
          if let toast = vm.toast {
            Text(toast)
              .font(.callout.weight(.medium))
              .padding(.horizontal, 14)
              .padding(.vertical, 8)
              .background(.regularMaterial, in: Capsule())
              .shadow(radius: 6, y: 2)
              .padding(.bottom, 74)
              .transition(.opacity.combined(with: .move(edge: .bottom)))
          }
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: vm.toast)
      }
      .onAppear { pushEnvironment(proxy) }
      .onChange(of: proxy.size) { _, _ in pushEnvironment(proxy) }
      .onChange(of: scenePhase) { _, _ in pushEnvironment(proxy) }
      .onChange(of: colorScheme) { _, _ in pushEnvironment(proxy) }
      .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillChangeFrameNotification)) { note in
        guard let frame = note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect,
              let window = activeKeyWindow() else { return }
        let local = window.convert(frame, from: nil)
        let overlap = max(0, Double(window.bounds.maxY - local.minY) - Double(window.safeAreaInsets.bottom))
        keyboardVisible = overlap > 1
        keyboardInset = overlap
        pushEnvironment(proxy)
      }
      .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
        keyboardVisible = false
        keyboardInset = 0
        pushEnvironment(proxy)
      }
    }
  }
}

@main
struct TodoIOSApp: App {
  @StateObject private var core = DengCore<TodoViewModel>(initial: .empty(compact: true))

  var body: some Scene {
    WindowGroup {
      TodoIOSContentView(core: core)
        .onAppear {
          core.start()
          let coreRef = core
          DebugServer.startIfRequested { line in
            if Thread.isMainThread {
              return MainActor.assumeIsolated {
                hostCaptureResponse(line, view: activeKeyWindow()) ?? coreRef.handleDebugCommand(line)
              }
            }
            var response = ""
            DispatchQueue.main.sync {
              response = MainActor.assumeIsolated {
                hostCaptureResponse(line, view: activeKeyWindow()) ?? coreRef.handleDebugCommand(line)
              }
            }
            return response
          }
        }
    }
  }
}
