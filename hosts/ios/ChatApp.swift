import SwiftUI
import UIKit

enum ChatMessageStatusVM: String, Decodable, Equatable, Sendable {
  case sending
  case sent
}

struct ChatMessageVM: Decodable, Identifiable, Equatable, Sendable {
  let id: String
  let peer: String
  let body: String
  let outgoing: Bool
  let status: ChatMessageStatusVM
}

struct SessionSliceVM: Decodable, Equatable, Sendable {
  let signedIn: Bool
  let address: String?
  let expiredNotice: String?
  let online: Bool
  let wsConnected: Bool
  let connectionStatus: String
  let hydrated: Bool
  let compact: Bool
  let isPro: Bool
  let banner: String?

  enum CodingKeys: String, CodingKey {
    case signedIn = "signed_in"
    case address
    case expiredNotice = "expired_notice"
    case online
    case wsConnected = "ws_connected"
    case connectionStatus = "connection_status"
    case hydrated
    case compact
    case isPro = "is_pro"
    case banner
  }

  static let empty = SessionSliceVM(
    signedIn: false,
    address: nil,
    expiredNotice: nil,
    online: true,
    wsConnected: false,
    connectionStatus: "disconnected",
    hydrated: false,
    compact: true,
    isPro: false,
    banner: nil
  )
}

struct MessagesSliceVM: Decodable, Equatable, Sendable {
  let peer: String
  let peers: [String]
  let items: [ChatMessageVM]

  static let empty = MessagesSliceVM(peer: "lin@madolumo.com", peers: [], items: [])
}

struct ComposerSliceVM: Decodable, Equatable, Sendable {
  let draft: String
  let canSend: Bool
  let attachmentPath: String?

  enum CodingKeys: String, CodingKey {
    case draft
    case canSend = "can_send"
    case attachmentPath = "attachment_path"
  }

  static let empty = ComposerSliceVM(draft: "", canSend: false, attachmentPath: nil)
}

struct ChatRootViewModel: Decodable, Equatable, Sendable {
  let session: SessionSliceVM
  let messages: MessagesSliceVM
  let composer: ComposerSliceVM

  static let empty = ChatRootViewModel(
    session: .empty,
    messages: .empty,
    composer: .empty
  )
}

private enum ChatWireEvent: Encodable, Sendable {
  case signIn(String)
  case signInApple
  case signInGoogle
  case signOut
  case selectPeer(String)
  case editDraft(String)
  case send
  case pickPhoto
  case upgradePro

  private enum CodingKeys: String, CodingKey {
    case type
    case address
    case peer
    case text
  }

  func encode(to encoder: Encoder) throws {
    var c = encoder.container(keyedBy: CodingKeys.self)
    switch self {
    case .signIn(let addr):
      try c.encode("sign_in", forKey: .type)
      try c.encode(addr, forKey: .address)
    case .signInApple:
      try c.encode("sign_in_apple", forKey: .type)
    case .signInGoogle:
      try c.encode("sign_in_google", forKey: .type)
    case .signOut:
      try c.encode("sign_out", forKey: .type)
    case .selectPeer(let peer):
      try c.encode("select_peer", forKey: .type)
      try c.encode(peer, forKey: .peer)
    case .editDraft(let text):
      try c.encode("edit_draft", forKey: .type)
      try c.encode(text, forKey: .text)
    case .send:
      try c.encode("send", forKey: .type)
    case .pickPhoto:
      try c.encode("pick_photo", forKey: .type)
    case .upgradePro:
      try c.encode("upgrade_pro", forKey: .type)
    }
  }
}

private struct ChatSessionHeaderView: View {
  @ObservedObject var sessionBox: SliceBox<SessionSliceVM>
  let dispatch: (ChatWireEvent) -> Void

  var body: some View {
    let s = sessionBox.value
    HStack(spacing: 10) {
      VStack(alignment: .leading, spacing: 2) {
        HStack(spacing: 6) {
          Text("Madolumo Chat")
            .font(.headline)
          if s.isPro {
            Text("PRO")
              .font(.caption2.bold())
              .padding(.horizontal, 6)
              .padding(.vertical, 2)
              .background(Color.yellow.opacity(0.25))
              .clipShape(Capsule())
          }
        }
        Text("\(s.address ?? "") · \(s.connectionStatus)\(s.online ? "" : " (offline)")")
          .font(.caption)
          .foregroundStyle(.secondary)
      }
      Spacer()
      if !s.isPro {
        Button("Pro") { dispatch(.upgradePro) }
          .buttonStyle(.bordered)
          .controlSize(.small)
      }
      Button("Sign Out") { dispatch(.signOut) }
        .buttonStyle(.borderless)
        .controlSize(.small)
    }
    .padding(.horizontal)
    .padding(.vertical, 10)
    .background(.bar)
  }
}

private struct ChatPeerBarView: View {
  @ObservedObject var messagesBox: SliceBox<MessagesSliceVM>
  let onSelectPeer: (String) -> Void

  var body: some View {
    ScrollView(.horizontal, showsIndicators: false) {
      HStack(spacing: 8) {
        ForEach(messagesBox.value.peers, id: \.self) { peer in
          let active = peer == messagesBox.value.peer
          Button(peer) { onSelectPeer(peer) }
            .font(.caption.weight(active ? .semibold : .regular))
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(active ? Color.accentColor : Color.secondary.opacity(0.14))
            .foregroundStyle(active ? .white : .primary)
            .clipShape(Capsule())
        }
      }
      .padding(.horizontal)
      .padding(.vertical, 8)
    }
  }
}

private struct ChatTranscriptView: View {
  @ObservedObject var messagesBox: SliceBox<MessagesSliceVM>

  var body: some View {
    ScrollViewReader { proxy in
      ScrollView {
        LazyVStack(spacing: 8) {
          if messagesBox.value.items.isEmpty {
            Text("Start a conversation with \(messagesBox.value.peer)")
              .font(.subheadline)
              .foregroundStyle(.secondary)
              .padding(.top, 48)
          } else {
            ForEach(messagesBox.value.items) { msg in
              HStack {
                if msg.outgoing { Spacer(minLength: 40) }
                VStack(alignment: msg.outgoing ? .trailing : .leading, spacing: 2) {
                  Text(msg.body)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(msg.outgoing ? Color.accentColor : Color.secondary.opacity(0.16))
                    .foregroundStyle(msg.outgoing ? .white : .primary)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                  Text(msg.status == .sending ? "Sending" : "Sent")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                }
                if !msg.outgoing { Spacer(minLength: 40) }
              }
              .id(msg.id)
            }
          }
        }
        .padding()
      }
      .onChange(of: messagesBox.value.items.count) { _, _ in
        if let lastId = messagesBox.value.items.last?.id {
          withAnimation(.easeOut(duration: 0.15)) {
            proxy.scrollTo(lastId, anchor: .bottom)
          }
        }
      }
    }
  }
}

private struct ChatComposerView: View {
  @ObservedObject var composerBox: SliceBox<ComposerSliceVM>
  let dispatch: (ChatWireEvent) -> Void

  var body: some View {
    HStack(spacing: 8) {
      Button {
        dispatch(.pickPhoto)
      } label: {
        Image(systemName: "photo")
      }
      .buttonStyle(.bordered)
      .accessibilityLabel("Attach photo")

      TextField(
        "Message...",
        text: Binding(
          get: { composerBox.value.draft },
          set: { dispatch(.editDraft($0)) }
        )
      )
      .textFieldStyle(.roundedBorder)
      .onSubmit {
        if composerBox.value.canSend { dispatch(.send) }
      }

      Button("Send") { dispatch(.send) }
        .buttonStyle(.borderedProminent)
        .disabled(!composerBox.value.canSend)
    }
    .padding()
    .background(.bar)
  }
}

private struct ChatAuthView: View {
  @ObservedObject var sessionBox: SliceBox<SessionSliceVM>
  @State private var email = "me@madolumo.com"
  let dispatch: (ChatWireEvent) -> Void

  var body: some View {
    VStack(spacing: 18) {
      Spacer()
      Text("Madolumo")
        .font(.largeTitle.bold())
      Text("Pure MoonBit Core · Realtime + SQLite + Slices")
        .font(.subheadline)
        .foregroundStyle(.secondary)

      if let notice = sessionBox.value.expiredNotice {
        Text(notice)
          .font(.footnote)
          .foregroundStyle(.red)
      }

      TextField("Email address", text: $email)
        .textFieldStyle(.roundedBorder)
        .textInputAutocapitalization(.never)
        .keyboardType(.emailAddress)
        .padding(.horizontal, 32)

      Button("Continue with Email") {
        let trimmed = email.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { dispatch(.signIn(trimmed)) }
      }
      .buttonStyle(.borderedProminent)

      HStack(spacing: 12) {
        Button("Sign in with Apple") { dispatch(.signInApple) }
          .buttonStyle(.bordered)
        Button("Sign in with Google") { dispatch(.signInGoogle) }
          .buttonStyle(.bordered)
      }
      Spacer()
    }
    .padding()
  }
}

private struct ChatShellView: View {
  @ObservedObject var sessionBox: SliceBox<SessionSliceVM>
  let messagesBox: SliceBox<MessagesSliceVM>
  let composerBox: SliceBox<ComposerSliceVM>
  let dispatch: (ChatWireEvent) -> Void

  var body: some View {
    ZStack(alignment: .top) {
      if sessionBox.value.signedIn {
        VStack(spacing: 0) {
          ChatSessionHeaderView(sessionBox: sessionBox, dispatch: dispatch)
          Divider()
          ChatPeerBarView(messagesBox: messagesBox) { peer in
            dispatch(.selectPeer(peer))
          }
          Divider()
          ChatTranscriptView(messagesBox: messagesBox)
          Divider()
          ChatComposerView(composerBox: composerBox, dispatch: dispatch)
        }
      } else {
        ChatAuthView(sessionBox: sessionBox, dispatch: dispatch)
      }
      if let banner = sessionBox.value.banner {
        Text(banner)
          .font(.footnote.weight(.medium))
          .padding(.horizontal, 14)
          .padding(.vertical, 8)
          .background(.ultraThinMaterial)
          .clipShape(Capsule())
          .shadow(radius: 4)
          .padding(.top, 56)
      }
    }
  }
}

@main
struct DenguiChatIOSApp: App {
  @Environment(\.scenePhase) private var scenePhase
  @StateObject private var core: DengCore<ChatRootViewModel>
  @StateObject private var sessionBox: SliceBox<SessionSliceVM>
  @StateObject private var messagesBox: SliceBox<MessagesSliceVM>
  @StateObject private var composerBox: SliceBox<ComposerSliceVM>

  init() {
    let instance = DengCore(initial: ChatRootViewModel.empty)
    HostPlugins.register(on: instance.effectRuntime)
    _sessionBox = StateObject(wrappedValue: instance.slice("session", initial: .empty))
    _messagesBox = StateObject(wrappedValue: instance.slice("messages", initial: .empty))
    _composerBox = StateObject(wrappedValue: instance.slice("composer", initial: .empty))
    _core = StateObject(wrappedValue: instance)
  }

  var body: some Scene {
    WindowGroup {
      GeometryReader { proxy in
        ChatShellView(
          sessionBox: sessionBox,
          messagesBox: messagesBox,
          composerBox: composerBox,
          dispatch: { core.dispatch($0) }
        )
        .onAppear {
          core.start()
          DebugServer.startIfRequested { [core] line in
            DispatchQueue.main.sync {
              core.handleDebugCommand(line)
            }
          }
          pushEnv(size: proxy.size)
        }
        .onChange(of: proxy.size) { _, newSize in
          pushEnv(size: newSize)
        }
        .onChange(of: scenePhase) { _, phase in
          pushEnv(size: proxy.size, lifecycle: phase == .background ? "background" : "active")
        }
      }
    }
  }

  private func pushEnv(size: CGSize, lifecycle: String = "active") {
    core.setEnvironment([
      "os": .string("ios"),
      "host": .string("swiftui"),
      "viewport_width": .number(Double(size.width)),
      "viewport_height": .number(Double(size.height)),
      "scale": .number(Double(UIScreen.main.scale)),
      "lifecycle": .string(lifecycle),
      "locale": .string(Locale.current.identifier),
    ])
  }
}
