import SwiftUI
import UIKit

// MARK: - Default initial values for dengui codegen slices

extension RouteSlice {
  static let empty = RouteSlice(current: .entry, surfaceFadeSeq: 0)
}

extension EntrySlice {
  static let empty = EntrySlice(
    sheetOpen: false,
    busy: false,
    providerError: nil,
    tagline: "AI lives here too",
    appleTitle: "Continue with Apple",
    googleTitle: "Continue with Google",
    emailTitle: "Continue with email"
  )
}

extension SignInSlice {
  static let empty = SignInSlice(
    sheetOpen: false,
    mode: .none,
    title: "Continue with email",
    caption: "Signs you in — or creates an account if the email is new.",
    email: "",
    emailPlaceholder: "Your email",
    domainChips: [],
    emailReady: false,
    code: "",
    isBusy: false,
    errorText: nil,
    transportFailed: false,
    showsPrimaryButton: false,
    primaryTitle: "Continue",
    resendCountdown: 0,
    resendTitle: "Resend",
    canResend: false,
    changeEmailTitle: "Change email",
    errorHapticSeq: 0
  )
}

extension CompanionSlice {
  static let empty = CompanionSlice(
    step: .confirm,
    title: "Meet your companion",
    subtitle: "Everyone who walks into Madolumo brings one into being — and this one is here because of you.",
    errorLine: nil,
    rerollsLeft: 2,
    isBusy: false,
    companion: nil,
    primaryTitle: "Go meet them",
    regenTitle: "Swap for a different one (2 left)",
    secondaryTitle: "Not now"
  )
}

extension SessionSlice {
  static let empty = SessionSlice(signedIn: false, email: nil, provider: nil, language: "en")
}

extension MadolumoRegisterViewModel {
  static let empty = MadolumoRegisterViewModel(
    route: .empty,
    entry: .empty,
    signin: .empty,
    companion: .empty,
    session: .empty
  )
}

// MARK: - Onboarding Timeline Constants (1-to-1 with Madolumo)

private enum OnboardingTimeline {
  static let surfaceFade: Double = 0.50
  static let enterHold: Double = 0.28
  static let arriveDuration: Double = 0.56
  static let arriveStep: Double = 0.09
  static let driftInterval: Double = 3.0
  static let faceDrift: Double = 1.6
  static let morphInterval: Double = 0.24
  static let birthSwap: Double = 0.72
  static let stepSwap: Double = 0.25
}

// MARK: - Local Demo Backend Effects (mirrors Madolumo auth + companion endpoints)

private actor MockBackendState {
  private var triesRemainingByEmail: [String: Int] = [:]
  private var personaCursor = 0

  private static let personasEn: [(name: String, bio: String, mbti: String, face: String)] = [
    (
      "Mori",
      "Collects late-night streetlights and quiet synth chords.",
      "INFP",
      "14c9e20a7"
    ),
    (
      "Sora",
      "Draws tiny constellations on fogged-up cafe windows.",
      "ENFP",
      "1b83d419f"
    ),
    (
      "Lumi",
      "Remembers every half-hummed melody from rainy afternoons.",
      "ISFP",
      "17f10a3b2"
    ),
    (
      "Ren",
      "Turns overheard subway fragments into short midnight postcards.",
      "INTJ",
      "1e249c518"
    ),
  ]

  private static let personasZh: [(name: String, bio: String, mbti: String, face: String)] = [
    (
      "森野",
      "习惯在深夜收集路灯微光与轻柔的合成器旋律。",
      "INFP",
      "14c9e20a7"
    ),
    (
      "澄空",
      "喜欢在起雾的咖啡馆玻璃窗上画小小的星座。",
      "ENFP",
      "1b83d419f"
    ),
    (
      "星璃",
      "记得每一个下雨午后被轻轻哼起过的半段旋律。",
      "ISFP",
      "17f10a3b2"
    ),
    (
      "凛",
      "会把地铁站听到的零碎对话写成深夜明信片。",
      "INTJ",
      "1e249c518"
    ),
  ]

  func sendCode(email: String) -> JSONValue {
    let lower = email.lowercased()
    if lower.hasPrefix("limit@") {
      return .object([
        "ok": .bool(false),
        "kind": .string("rate_limited"),
        "retry_after": .number(30),
      ])
    }
    triesRemainingByEmail[lower] = 5
    return .object([
      "ok": .bool(true),
      "mode": .string(lower.hasPrefix("returning@") ? "login" : "register"),
      "retry_after": .number(60),
    ])
  }

  func verifyCode(email: String, code: String, mode: String) -> JSONValue {
    let lower = email.lowercased()
    if code == "000000" {
      return .object(["ok": .bool(false), "kind": .string("expired")])
    }
    if code == "555555" {
      return .object(["ok": .bool(false), "kind": .string("transport")])
    }
    if code == "123456" {
      triesRemainingByEmail.removeValue(forKey: lower)
      return .object([
        "ok": .bool(true),
        "is_new_user": .bool(mode != "login"),
      ])
    }
    let current = triesRemainingByEmail[lower] ?? 5
    let nextRemaining = max(0, current - 1)
    triesRemainingByEmail[lower] = nextRemaining
    if nextRemaining == 0 {
      return .object(["ok": .bool(false), "kind": .string("locked")])
    }
    return .object([
      "ok": .bool(false),
      "kind": .string("wrong"),
      "remaining": .number(Double(nextRemaining)),
    ])
  }

  func nextPersona(zh: Bool) -> JSONValue {
    let pool = zh ? Self.personasZh : Self.personasEn
    let item = pool[personaCursor % pool.count]
    personaCursor += 1
    return .object([
      "ok": .bool(true),
      "name": .string(item.name),
      "bio": .string(item.bio),
      "mbti": .string(item.mbti),
      "face": .string(item.face),
    ])
  }
}

private func registerMockHandlers(on runtime: EffectRuntime) {
  let backend = MockBackendState()
  runtime.register(kind: "auth.apple_signin") { _ in
    try? await Task.sleep(for: .milliseconds(280))
    if let errKind = ProcessInfo.processInfo.environment["DENGUI_MOCK_OAUTH_ERROR"],
       !errKind.isEmpty {
      return .object(["ok": .bool(false), "kind": .string(errKind)])
    }
    return .object([
      "ok": .bool(true),
      "is_new_user": .bool(true),
      "email": .string("apple.user@privaterelay.appleid.com"),
    ])
  }

  runtime.register(kind: "auth.google_signin") { _ in
    try? await Task.sleep(for: .milliseconds(280))
    if let errKind = ProcessInfo.processInfo.environment["DENGUI_MOCK_OAUTH_ERROR"],
       !errKind.isEmpty {
      return .object(["ok": .bool(false), "kind": .string("google_failed")])
    }
    return .object([
      "ok": .bool(true),
      "is_new_user": .bool(true),
      "email": .string("haolin@gmail.com"),
    ])
  }

  runtime.register(kind: "auth.send_code") { payload in
    try? await Task.sleep(for: .milliseconds(260))
    let email = payload["email"]?.stringValue ?? ""
    return await backend.sendCode(email: email)
  }

  runtime.register(kind: "auth.verify_code") { payload in
    try? await Task.sleep(for: .milliseconds(240))
    let email = payload["email"]?.stringValue ?? ""
    let code = payload["code"]?.stringValue ?? ""
    let mode = payload["mode"]?.stringValue ?? "register"
    return await backend.verifyCode(email: email, code: code, mode: mode)
  }

  runtime.register(kind: "companion.create") { _ in
    try? await Task.sleep(for: .milliseconds(450))
    let isZh = (Locale.current.language.languageCode?.identifier ?? "en").hasPrefix("zh")
    return await backend.nextPersona(zh: isZh)
  }

  runtime.register(kind: "companion.regenerate") { _ in
    try? await Task.sleep(for: .milliseconds(480))
    let isZh = (Locale.current.language.languageCode?.identifier ?? "en").hasPrefix("zh")
    return await backend.nextPersona(zh: isZh)
  }
}

// MARK: - App Entry

@main
struct MadolumoRegisterApp: App {
  @StateObject private var core: DengCore<MadolumoRegisterViewModel>
  @StateObject private var routeBox: SliceBox<RouteSlice>
  @StateObject private var entryBox: SliceBox<EntrySlice>
  @StateObject private var signinBox: SliceBox<SignInSlice>
  @StateObject private var companionBox: SliceBox<CompanionSlice>
  @StateObject private var sessionBox: SliceBox<SessionSlice>

  init() {
    let instance = DengCore(initial: MadolumoRegisterViewModel.empty)
    HostPlugins.register(on: instance.effectRuntime)
    registerMockHandlers(on: instance.effectRuntime)
    _routeBox = StateObject(wrappedValue: instance.slice("route", initial: .empty))
    _entryBox = StateObject(wrappedValue: instance.slice("entry", initial: .empty))
    _signinBox = StateObject(wrappedValue: instance.slice("signin", initial: .empty))
    _companionBox = StateObject(wrappedValue: instance.slice("companion", initial: .empty))
    _sessionBox = StateObject(wrappedValue: instance.slice("session", initial: .empty))
    _core = StateObject(wrappedValue: instance)
  }

  var body: some Scene {
    WindowGroup {
      MadolumoRootView(
        core: core,
        routeBox: routeBox,
        entryBox: entryBox,
        signinBox: signinBox,
        companionBox: companionBox,
        sessionBox: sessionBox
      )
      .tint(Tokens.Accent.primary)
    }
  }
}

// MARK: - Root Shell with Madolumo Window-Snapshot Cross-Dissolve

private struct MadolumoRootView: View {
  @ObservedObject var core: DengCore<MadolumoRegisterViewModel>
  @ObservedObject var routeBox: SliceBox<RouteSlice>
  @ObservedObject var entryBox: SliceBox<EntrySlice>
  @ObservedObject var signinBox: SliceBox<SignInSlice>
  @ObservedObject var companionBox: SliceBox<CompanionSlice>
  @ObservedObject var sessionBox: SliceBox<SessionSlice>

  @State private var shownRoute: RegisterRoute = .entry
  @State private var lastFadeSeq: Int32 = 0
  @State private var fadingSnapshot: UIImage?
  @State private var fadingOpacity: Double = 1

  @Environment(\.scenePhase) private var scenePhase
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Environment(\.displayScale) private var displayScale

  var body: some View {
    GeometryReader { geo in
      let route = routeBox.value
      ZStack {
        screen(for: shownRoute)

        if let fadingSnapshot {
          Image(uiImage: fadingSnapshot)
            .resizable()
            .scaledToFill()
            .ignoresSafeArea()
            .opacity(fadingOpacity)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
      }
      .onChange(of: route) { _, next in
        if next.current != shownRoute || next.surfaceFadeSeq != lastFadeSeq {
          swapSurface(to: next.current, fadeSeq: next.surfaceFadeSeq)
        }
      }
      .onAppear {
        core.start()
        DebugServer.startIfRequested { [core] line in
          DispatchQueue.main.sync {
            core.handleDebugCommand(line)
          }
        }
        shownRoute = routeBox.value.current
        lastFadeSeq = routeBox.value.surfaceFadeSeq
        pushEnv(geo.size)
      }
      .onChange(of: geo.size) { _, newSize in
        pushEnv(newSize)
      }
      .onChange(of: scenePhase) { _, phase in
        pushEnv(geo.size, lifecycle: phase == .background ? "background" : "active")
      }
    }
  }

  @ViewBuilder
  private func screen(for route: RegisterRoute) -> some View {
    switch route {
    case .companionCreation:
      RegisterCompanionCreationView(core: core, companionBox: companionBox)
    case .chat, .home:
      RegisterFinishedView(
        core: core,
        route: route,
        companionBox: companionBox,
        sessionBox: sessionBox
      )
    case .entry:
      RegisterEntryView(core: core, entryBox: entryBox, signinBox: signinBox)
    }
  }

  private func swapSurface(to next: RegisterRoute, fadeSeq: Int32) {
    let shouldFade = fadeSeq != lastFadeSeq && !reduceMotion
    lastFadeSeq = fadeSeq
    guard shouldFade, let shot = Self.screenSnapshot() else {
      fadingSnapshot = nil
      shownRoute = next
      return
    }
    shownRoute = next
    fadingSnapshot = shot
    fadingOpacity = 1
    Task { @MainActor in
      let steps = 15
      let step = OnboardingTimeline.surfaceFade / Double(steps)
      for index in 1...steps {
        try? await Task.sleep(for: .seconds(step))
        guard fadingSnapshot != nil else { return }
        let p = Double(index) / Double(steps)
        fadingOpacity = 1 - (p * p * (3 - 2 * p))
      }
      fadingSnapshot = nil
    }
  }

  private static func screenSnapshot() -> UIImage? {
    let windows = UIApplication.shared.connectedScenes
      .compactMap { $0 as? UIWindowScene }
      .flatMap(\.windows)
    guard let window = windows.first(where: { $0.isKeyWindow }) ?? windows.first else { return nil }
    let renderer = UIGraphicsImageRenderer(bounds: window.bounds)
    return renderer.image { _ in
      window.drawHierarchy(in: window.bounds, afterScreenUpdates: false)
    }
  }

  private func pushEnv(_ size: CGSize, lifecycle: String = "active") {
    guard size.width > 0, size.height > 0 else { return }
    let lang = Locale.current.language.languageCode?.identifier ?? "en"
    core.setEnvironment([
      "viewport_width": .number(Double(size.width)),
      "viewport_height": .number(Double(size.height)),
      "scale": .number(Double(displayScale)),
      "lifecycle": .string(lifecycle),
      "os": .string("ios"),
      "host": .string("swiftui"),
      "locale": .string(lang),
    ])
  }
}

// MARK: - EntryView (1-to-1 with Sources/Views/EntryView.swift)

private enum EntryLayout {
  static let column: CGFloat = 420
  static let margin: CGFloat = 24
  static let centerDrop: CGFloat = 0.20
  static let bandFraction: CGFloat = 0.72
  static let blockGap: CGFloat = 32
  static let bottomMargin: CGFloat = 24
  static let optionGap: CGFloat = 12
}

private struct RegisterEntryView: View {
  @ObservedObject var core: DengCore<MadolumoRegisterViewModel>
  @ObservedObject var entryBox: SliceBox<EntrySlice>
  @ObservedObject var signinBox: SliceBox<SignInSlice>

  @Environment(\.horizontalSizeClass) private var hSizeClass
  @Environment(\.verticalSizeClass) private var vSizeClass

  private static var windowTopSafeArea: CGFloat {
    let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
    let window = scenes.flatMap(\.windows).first(where: \.isKeyWindow)
    return window?.safeAreaInsets.top ?? 0
  }

  var body: some View {
    let entry = entryBox.value
    let sheetBinding = Binding<Bool>(
      get: { entryBox.value.sheetOpen },
      set: { isPresented in
        if !isPresented && entryBox.value.sheetOpen {
          core.dispatch(MadolumoRegisterEvent.closeEmailSheet)
        }
      }
    )

    GeometryReader { geo in
      let top = Self.windowTopSafeArea
      let stage = max(0, geo.size.height - top)
      let wide = hSizeClass == .regular
      let band = wide ? stage : max(240, stage * EntryLayout.bandFraction)
      let folded = !wide && vSizeClass == .compact

      ZStack(alignment: .top) {
        VStack(spacing: 0) {
          CityBand(height: top + band)
          Tokens.Night.panel
        }
        .ignoresSafeArea()

        VStack(spacing: 0) {
          VStack(spacing: 10) {
            LogoLockup(width: 210)
            Text(entry.tagline)
              .font(.body.weight(.medium))
              .foregroundStyle(Tokens.Ink.secondary)
              .multilineTextAlignment(.center)
              .padding(10)
          }
          .padding(.top, folded ? 0 : stage * EntryLayout.centerDrop)

          Spacer(minLength: EntryLayout.blockGap)

          VStack(spacing: EntryLayout.optionGap) {
            ProviderButton(
              title: entry.appleTitle,
              mark: .apple,
              tint: nil,
              foreground: Tokens.Ink.primary
            ) {
              core.dispatch(MadolumoRegisterEvent.continueWithApple)
            }
            .disabled(entry.busy)

            ProviderButton(
              title: entry.googleTitle,
              mark: .google,
              tint: nil,
              foreground: Tokens.Ink.primary
            ) {
              core.dispatch(MadolumoRegisterEvent.continueWithGoogle)
            }
            .disabled(entry.busy)

            ProviderButton(
              title: entry.emailTitle,
              mark: .envelope,
              tint: Tokens.Brand.logoPrimary.opacity(0.45),
              foreground: Tokens.Ink.primary
            ) {
              core.dispatch(MadolumoRegisterEvent.openEmailSheet)
            }
            .disabled(entry.busy)
          }
          .opacity(entry.busy ? 0.65 : 1)
          .frame(maxWidth: EntryLayout.column)

          if let err = entry.providerError {
            Text(err)
              .font(.footnote)
              .foregroundStyle(Tokens.Ink.secondary)
              .multilineTextAlignment(.center)
              .padding(.top, EntryLayout.optionGap)
              .frame(maxWidth: EntryLayout.column)
          }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, EntryLayout.blockGap)
        .padding(.bottom, EntryLayout.bottomMargin)
        .padding(.horizontal, EntryLayout.margin)
      }
      .frame(width: geo.size.width, height: geo.size.height)
    }
    .environment(\.colorScheme, .dark)
    .toolbar(.hidden, for: .navigationBar)
    .ignoresSafeArea(edges: .top)
    .background(Tokens.Night.panel.ignoresSafeArea())
    .sheet(isPresented: sheetBinding) {
      RegisterSignInSheet(core: core, signinBox: signinBox)
    }
  }
}

// MARK: - SignInSheet (1-to-1 with Sources/Views/SignInSheet.swift)

private struct RegisterSignInSheet: View {
  @ObservedObject var core: DengCore<MadolumoRegisterViewModel>
  @ObservedObject var signinBox: SliceBox<SignInSlice>

  private enum Field: Hashable { case email, code }

  @State private var boxesSpread = false
  @FocusState private var focus: Field?

  private static let margin: CGFloat = 20

  var body: some View {
    let signin = signinBox.value
    let isCodeStep = signin.mode != .none

    NavigationStack {
      ScrollView {
        VStack(alignment: .leading, spacing: 16) {
          heroAndCaption(signin: signin, isCodeStep: isCodeStep)
          if isCodeStep {
            exitsRow(signin: signin)
          }
        }
        .padding(.horizontal, Self.margin)
        .padding(.top, 8)
        .padding(.bottom, 12)
      }
      .scrollBounceBehavior(.basedOnSize)
      .safeAreaInset(edge: .bottom) {
        bottomAction(signin: signin, isCodeStep: isCodeStep)
      }
      .animation(.snappy(duration: 0.35), value: signin.mode)
      .navigationTitle(signin.title)
      .navigationBarTitleDisplayMode(.large)
      .scrollDismissesKeyboard(.interactively)
      .toolbar {
        ToolbarItem(placement: .topBarTrailing) {
          Button {
            core.dispatch(MadolumoRegisterEvent.closeEmailSheet)
          } label: {
            Image(systemName: "xmark")
          }
        }
      }
    }
    .presentationDetents([.large])
    .presentationDragIndicator(.visible)
    .onAppear {
      focus = isCodeStep ? .code : .email
    }
    .onChange(of: signin.mode) { _, nextMode in
      focus = (nextMode == .none) ? .email : .code
    }
    .sensoryFeedback(.error, trigger: signin.errorHapticSeq)
  }

  @ViewBuilder
  private func heroAndCaption(signin: SignInSlice, isCodeStep: Bool) -> some View {
    VStack(alignment: .leading, spacing: 10) {
      captionLine(signin: signin, isCodeStep: isCodeStep)
      Group {
        if !isCodeStep {
          emailField(signin: signin)
            .transition(
              .asymmetric(
                insertion: .opacity,
                removal: .scale(scale: 0.16, anchor: .leading).combined(with: .opacity)
              )
            )
        } else {
          codeEntry(signin: signin)
            .transition(.scale(scale: 0.16, anchor: .leading).combined(with: .opacity))
        }
      }
    }
  }

  @ViewBuilder
  private func captionLine(signin: SignInSlice, isCodeStep: Bool) -> some View {
    if !isCodeStep {
      if let err = signin.errorText {
        errorRow(err)
      } else {
        Text(signin.caption)
          .font(Tokens.Text.caption)
          .foregroundStyle(Tokens.Ink.secondary)
      }
    } else if signin.isBusy {
      ProgressView().controlSize(.small)
    } else if let err = signin.errorText {
      errorRow(err)
    } else {
      Text(signin.caption)
        .font(Tokens.Text.caption)
        .foregroundStyle(Tokens.Ink.secondary)
        .lineLimit(1)
        .truncationMode(.middle)
    }
  }

  private func emailField(signin: SignInSlice) -> some View {
    let emailBinding = Binding<String>(
      get: { signinBox.value.email },
      set: { core.dispatch(MadolumoRegisterEvent.editEmail(text: $0)) }
    )
    return TextField(signin.emailPlaceholder, text: emailBinding)
      .textContentType(.emailAddress)
      .keyboardType(.emailAddress)
      .textInputAutocapitalization(.never)
      .autocorrectionDisabled()
      .submitLabel(.continue)
      .focused($focus, equals: .email)
      .onSubmit { core.dispatch(MadolumoRegisterEvent.submitEmail) }
      .padding(.horizontal, 16)
      .frame(height: Tokens.Geometry.codeBoxHeight)
      .background(Tokens.Surface.field, in: Capsule(style: .continuous))
  }

  private func codeEntry(signin: SignInSlice) -> some View {
    let codeBinding = Binding<String>(
      get: { signinBox.value.code },
      set: { core.dispatch(MadolumoRegisterEvent.editCode(text: $0)) }
    )
    return ZStack {
      HStack(spacing: Tokens.Geometry.codeBoxGap) {
        ForEach(0..<6, id: \.self) { index in
          codeBox(index: index, code: signin.code)
        }
      }
      .accessibilityHidden(true)

      TextField("", text: codeBinding)
        .keyboardType(.numberPad)
        .textContentType(.oneTimeCode)
        .focused($focus, equals: .code)
        .foregroundStyle(.clear)
        .tint(.clear)
    }
    .padding(.vertical, 4)
    .onAppear {
      boxesSpread = false
      withAnimation { boxesSpread = true }
    }
  }

  private func codeBox(index: Int, code: String) -> some View {
    let digits = Array(code)
    let isFilled = index < digits.count
    let isActive = focus == .code && index == min(digits.count, 5)
    return RoundedRectangle(cornerRadius: Tokens.Geometry.codeBoxRadius, style: .continuous)
      .fill(Tokens.Surface.field)
      .frame(maxWidth: .infinity)
      .frame(height: Tokens.Geometry.codeBoxHeight)
      .overlay {
        Text(isFilled ? String(digits[index]) : "")
          .font(Tokens.Text.code)
          .dynamicTypeSize(...DynamicTypeSize.accessibility1)
          .foregroundStyle(Tokens.Ink.primary)
      }
      .overlay {
        RoundedRectangle(cornerRadius: Tokens.Geometry.codeBoxRadius, style: .continuous)
          .strokeBorder(
            isActive ? Tokens.Accent.primary : Tokens.Line.separator,
            lineWidth: isActive ? 2 : 1
          )
      }
      .scaleEffect(boxesSpread ? 1 : 0.35)
      .opacity(boxesSpread ? 1 : 0)
      .animation(.spring(duration: 0.34).delay(Double(index) * 0.035), value: boxesSpread)
  }

  private func bottomAction(signin: SignInSlice, isCodeStep: Bool) -> some View {
    let hasChips = !isCodeStep && !signin.domainChips.isEmpty
    return VStack(spacing: 0) {
      if hasChips {
        domainChipsRow(chips: signin.domainChips)
      }
      Group {
        if signin.showsPrimaryButton {
          primaryButton(signin: signin, isCodeStep: isCodeStep)
            .padding(.horizontal, Self.margin)
            .padding(.top, 8)
            .transition(
              .offset(y: 16)
                .combined(with: .scale(scale: 0.98, anchor: .bottom))
                .combined(with: .opacity)
            )
        }
      }
    }
    .padding(.bottom, 16)
    .animation(.spring(duration: 0.38, bounce: 0.4), value: signin.showsPrimaryButton)
    .animation(.snappy(duration: 0.28), value: signin.domainChips)
  }

  private func domainChipsRow(chips: [String]) -> some View {
    ScrollView(.horizontal, showsIndicators: false) {
      HStack(spacing: 8) {
        ForEach(chips, id: \.self) { domain in
          Button {
            core.dispatch(MadolumoRegisterEvent.pickDomain(domain: domain))
          } label: {
            Text("@\(domain)")
              .font(Tokens.Text.caption)
              .padding(.horizontal, 12)
              .padding(.vertical, 12)
              .contentShape(Capsule())
          }
          .buttonStyle(.plain)
          .foregroundStyle(Tokens.Ink.secondary)
          .background(Tokens.Surface.field, in: Capsule())
        }
      }
      .padding(.vertical, 2)
    }
    .contentMargins(.horizontal, Self.margin, for: .scrollContent)
    .scrollClipDisabled()
  }

  private func primaryButton(signin: SignInSlice, isCodeStep: Bool) -> some View {
    let disabled = signin.isBusy || (isCodeStep ? !signin.transportFailed : !signin.emailReady)
    return Button {
      core.dispatch(isCodeStep ? MadolumoRegisterEvent.retryVerify : MadolumoRegisterEvent.submitEmail)
    } label: {
      Text(signin.primaryTitle)
        .opacity(signin.isBusy ? 0 : 1)
        .frame(maxWidth: .infinity)
        .overlay {
          if signin.isBusy {
            ProgressView().controlSize(.small)
          }
        }
    }
    .brandProminent(isEnabled: !disabled)
    .disabled(disabled)
  }

  private func exitsRow(signin: SignInSlice) -> some View {
    ViewThatFits(in: .horizontal) {
      HStack(spacing: 24) {
        resendButton(signin: signin)
        changeEmailButton(signin: signin)
      }
      VStack(alignment: .leading, spacing: 12) {
        resendButton(signin: signin)
        changeEmailButton(signin: signin)
      }
    }
  }

  private func resendButton(signin: SignInSlice) -> some View {
    Button(signin.resendTitle) {
      core.dispatch(MadolumoRegisterEvent.resendCode)
    }
    .font(Tokens.Text.caption)
    .buttonStyle(.borderless)
    .disabled(!signin.canResend)
  }

  private func changeEmailButton(signin: SignInSlice) -> some View {
    Button(signin.changeEmailTitle) {
      core.dispatch(MadolumoRegisterEvent.changeEmail)
    }
    .font(Tokens.Text.caption)
    .foregroundStyle(Tokens.Ink.secondary)
    .buttonStyle(.borderless)
  }

  private func errorRow(_ text: String) -> some View {
    Label(text, systemImage: "exclamationmark.triangle")
      .font(Tokens.Text.caption)
      .foregroundStyle(Tokens.Ink.danger)
  }
}

// MARK: - CompanionCreationView (1-to-1 with Sources/Views/CompanionCreationView.swift)

private struct GlassActionModifier: ViewModifier {
  var prominent = false

  func body(content: Content) -> some View {
    if prominent {
      content
        .buttonStyle(.glassProminent)
        .buttonBorderShape(.capsule)
        .controlSize(.large)
    } else {
      content
        .buttonStyle(.glass)
        .buttonBorderShape(.capsule)
        .controlSize(.large)
    }
  }
}

private extension View {
  func glassAction(prominent: Bool = false) -> some View {
    modifier(GlassActionModifier(prominent: prominent))
  }
}

private struct RegisterCompanionCreationView: View {
  @ObservedObject var core: DengCore<MadolumoRegisterViewModel>
  @ObservedObject var companionBox: SliceBox<CompanionSlice>

  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  @State private var rollingFace = FaceVars.faceOf(0x9f3b1204)
  @State private var moodIndex = 0
  @State private var arrived = false
  @State private var textHeight: CGFloat = 0
  @State private var actionsHeight: CGFloat = 0

  private static let driftMoods = ["curieux", "heureux", "surpris", "timide"]
  private static let contentColumn: CGFloat = 520
  private static let faceSize: CGFloat = 220
  private static let minFaceSize: CGFloat = 120
  private static var chromeHeight: CGFloat {
    Metrics.Space.section * 3 + Metrics.Space.page
  }

  private static func fittedFaceSize(available: CGFloat, text: CGFloat, actions: CGFloat) -> CGFloat {
    let free = available - chromeHeight - text - actions
    return min(faceSize, max(minFaceSize, free))
  }

  var body: some View {
    let state = companionBox.value
    GeometryReader { proxy in
      let needed = Self.chromeHeight + Self.minFaceSize + textHeight + actionsHeight
      Group {
        if proxy.size.height >= needed {
          stepSurface(state: state, availableHeight: proxy.size.height)
        } else {
          ScrollView(.vertical) {
            stepSurface(state: state, availableHeight: needed)
              .frame(height: needed)
          }
          .scrollIndicators(.hidden)
        }
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      .background(Tokens.Surface.page.ignoresSafeArea())
    }
    .task(id: state.step) { await tick(step: state.step) }
    .task { await arrive() }
  }

  private func stepSurface(state: CompanionSlice, availableHeight: CGFloat) -> some View {
    let size = Self.fittedFaceSize(available: availableHeight, text: textHeight, actions: actionsHeight)
    let showingCompanion = state.step == .revealed || state.step == .rerolling
    let activeFace = showingCompanion ? (state.companion?.face ?? rollingFace) : rollingFace
    let mood = faceMood(step: state.step)
    let swapAnim: Animation? = (reduceMotion || state.step == .generating)
      ? nil
      : .easeInOut(duration: showingCompanion ? OnboardingTimeline.birthSwap : OnboardingTimeline.faceDrift)
    let stepSwapAnim: Animation? = reduceMotion ? nil : .easeInOut(duration: OnboardingTimeline.stepSwap)

    return VStack(spacing: 0) {
      Spacer(minLength: Metrics.Space.section)

      FaceView(face: activeFace, mood: mood, size: size, kind: .agent)
        .id(activeFace)
        .transition(.opacity)
        .frame(width: size, height: size)
        .opacity(arrived ? 1 : 0)
        .scaleEffect(arrived ? 1 : 0.92)
        .animation(entrance(delay: 0, bounce: 0.2), value: arrived)
        .animation(swapAnim, value: activeFace)

      textBlock(state: state, showingCompanion: showingCompanion)
        .fixedSize(horizontal: false, vertical: true)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: {
          textHeight = max(textHeight, $0)
        }
        .frame(maxWidth: Self.contentColumn)
        .padding(.top, Metrics.Space.page)
        .padding(.horizontal, Metrics.Space.page)
        .opacity(arrived ? 1 : 0)
        .offset(y: arrived ? 0 : 10)
        .animation(entrance(delay: OnboardingTimeline.arriveStep), value: arrived)
        .animation(swapAnim, value: activeFace)

      Spacer(minLength: Metrics.Space.section)

      actionsSlot(state: state, showingCompanion: showingCompanion, stepSwapAnim: stepSwapAnim)
        .opacity(arrived ? 1 : 0)
        .offset(y: arrived ? 0 : 14)
        .animation(entrance(delay: OnboardingTimeline.arriveStep * 2, bounce: 0.25), value: arrived)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: {
          actionsHeight = $0
        }
        .frame(maxWidth: Self.contentColumn)
        .padding(.horizontal, Metrics.Space.page)
        .padding(.bottom, Metrics.Space.section)
    }
    .animation(stepSwapAnim, value: state.step)
  }

  private func textBlock(state: CompanionSlice, showingCompanion: Bool) -> some View {
    let isFailed = state.step == .failed
    let subtitleText: String? = isFailed ? state.errorLine : (state.subtitle.isEmpty ? nil : state.subtitle)
    let mbti: String? = (showingCompanion && !(state.companion?.mbti.isEmpty ?? true))
      ? state.companion?.mbti
      : nil

    return VStack(spacing: Metrics.Space.row) {
      Text(state.title)
        .font(Tokens.Text.display)
        .foregroundStyle(Tokens.Ink.primary)
        .multilineTextAlignment(.center)
        .contentTransition(.opacity)

      Text(subtitleText ?? " ")
        .font(Tokens.Text.body)
        .foregroundStyle(isFailed ? Tokens.Ink.danger : Tokens.Ink.secondary)
        .multilineTextAlignment(.center)
        .lineLimit(showingCompanion ? 2 : nil)
        .contentTransition(.opacity)
        .opacity(subtitleText == nil ? 0 : 1)
        .accessibilityHidden(subtitleText == nil)

      Text(mbti ?? " ")
        .font(Tokens.Text.caption)
        .foregroundStyle(Tokens.Ink.tertiary)
        .contentTransition(.opacity)
        .opacity(mbti == nil ? 0 : 1)
        .accessibilityHidden(mbti == nil)
    }
  }

  private func actionsSlot(
    state: CompanionSlice,
    showingCompanion: Bool,
    stepSwapAnim: Animation?
  ) -> some View {
    ZStack(alignment: .bottom) {
      VStack(spacing: 0) {
        Button {
          core.dispatch(MadolumoRegisterEvent.companionStart)
        } label: {
          Text(state.primaryTitle).frame(maxWidth: .infinity)
        }
        .glassAction(prominent: true)
        .disabled(state.isBusy)

        notNowButton(title: state.secondaryTitle)
      }
      .opacity(state.step == .confirm ? 1 : 0)
      .allowsHitTesting(state.step == .confirm)

      VStack(spacing: 0) {
        Button {
          core.dispatch(MadolumoRegisterEvent.companionStart)
        } label: {
          Text(state.primaryTitle).frame(maxWidth: .infinity)
        }
        .glassAction(prominent: true)
        .disabled(state.isBusy)

        notNowButton(title: state.secondaryTitle)
      }
      .opacity(state.step == .failed ? 1 : 0)
      .allowsHitTesting(state.step == .failed)

      VStack(spacing: 0) {
        Button {
          core.dispatch(MadolumoRegisterEvent.companionStartChat)
        } label: {
          Text(state.primaryTitle).frame(maxWidth: .infinity)
        }
        .glassAction(prominent: true)
        .disabled(state.isBusy)

        ZStack {
          Button {
            core.dispatch(MadolumoRegisterEvent.companionRegenerate)
          } label: {
            Text(state.regenTitle).frame(maxWidth: .infinity)
          }
          .glassAction()
          .disabled(state.isBusy || state.rerollsLeft <= 0)
          .opacity(state.rerollsLeft > 0 ? 1 : 0)
          .allowsHitTesting(state.rerollsLeft > 0)

          Text("No more swaps left.")
            .font(Tokens.Text.caption)
            .foregroundStyle(Tokens.Ink.tertiary)
            .multilineTextAlignment(.center)
            .opacity(state.rerollsLeft > 0 ? 0 : 1)
        }
        .padding(.top, Metrics.Space.row)

        Text(state.errorLine ?? " ")
          .font(Tokens.Text.caption)
          .foregroundStyle(Tokens.Ink.danger)
          .multilineTextAlignment(.center)
          .lineLimit(2)
          .opacity(state.errorLine == nil ? 0 : 1)
          .padding(.top, Metrics.Space.tight)

        Button {
          core.dispatch(MadolumoRegisterEvent.companionLater)
        } label: {
          Text(state.secondaryTitle).frame(maxWidth: .infinity)
        }
        .glassAction()
        .padding(.top, Metrics.Space.tight)
      }
      .opacity(showingCompanion ? 1 : 0)
      .allowsHitTesting(showingCompanion)
    }
    .animation(stepSwapAnim, value: state.step)
  }

  private func notNowButton(title: String) -> some View {
    Button {
      core.dispatch(MadolumoRegisterEvent.companionNotNow)
    } label: {
      Text(title).frame(maxWidth: .infinity)
    }
    .glassAction()
    .padding(.top, Metrics.Space.row)
  }

  private func faceMood(step: CompanionStep) -> String {
    switch step {
    case .generating: return "neutre"
    case .revealed, .rerolling: return "heureux"
    case .confirm, .failed: return Self.driftMoods[moodIndex % Self.driftMoods.count]
    }
  }

  private func entrance(delay: Double, bounce: Double = 0) -> Animation? {
    reduceMotion
      ? nil
      : .spring(duration: OnboardingTimeline.arriveDuration, bounce: bounce).delay(delay)
  }

  private func tick(step: CompanionStep) async {
    guard !reduceMotion else { return }
    switch step {
    case .generating:
      while !Task.isCancelled {
        try? await Task.sleep(for: .seconds(OnboardingTimeline.morphInterval))
        if Task.isCancelled { break }
        rollingFace = FaceVars.faceOf(UInt32.random(in: 0...UInt32.max))
      }
    case .confirm, .failed:
      while !Task.isCancelled {
        try? await Task.sleep(for: .seconds(OnboardingTimeline.driftInterval))
        if Task.isCancelled { break }
        rollingFace = FaceVars.faceOf(UInt32.random(in: 0...UInt32.max))
        moodIndex += 1
      }
    default:
      break
    }
  }

  private func arrive() async {
    guard !arrived else { return }
    guard !reduceMotion else {
      arrived = true
      return
    }
    try? await Task.sleep(for: .seconds(OnboardingTimeline.enterHold))
    arrived = true
  }
}

// MARK: - Signed-In Destination (allows resetting back to Entry)

private struct RegisterFinishedView: View {
  @ObservedObject var core: DengCore<MadolumoRegisterViewModel>
  let route: RegisterRoute
  @ObservedObject var companionBox: SliceBox<CompanionSlice>
  @ObservedObject var sessionBox: SliceBox<SessionSlice>

  var body: some View {
    let comp = companionBox.value.companion
    let session = sessionBox.value

    NavigationStack {
      VStack(spacing: Metrics.Space.section) {
        Spacer()
        FaceView(
          face: comp?.face ?? "14c9e20a7",
          mood: "heureux",
          size: 132,
          kind: .agent
        )

        VStack(spacing: Metrics.Space.tight) {
          Text(comp?.name ?? "Madolumo")
            .font(Tokens.Text.display)
            .foregroundStyle(Tokens.Ink.primary)
          Text(route == .chat ? "Entered companion conversation" : "Welcome to Madolumo")
            .font(Tokens.Text.body)
            .foregroundStyle(Tokens.Ink.secondary)
          if let email = session.email {
            Text(email)
              .font(Tokens.Text.caption)
              .foregroundStyle(Tokens.Ink.tertiary)
          }
        }
        Spacer()

        Button {
          core.dispatch(MadolumoRegisterEvent.resetDemo)
        } label: {
          Text("Restart register flow").frame(maxWidth: .infinity)
        }
        .glassAction(prominent: true)
        .frame(maxWidth: 420)
        .padding(.horizontal, Metrics.Space.page)
        .padding(.bottom, Metrics.Space.section)
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      .background(Tokens.Surface.page.ignoresSafeArea())
      .navigationTitle("Madolumo")
      .navigationBarTitleDisplayMode(.inline)
    }
  }
}
