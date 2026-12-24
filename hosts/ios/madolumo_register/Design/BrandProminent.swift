import SwiftUI

extension View {
  func brandProminent(isEnabled: Bool = true) -> some View {
    buttonStyle(.borderedProminent)
      .controlSize(.large)
      .foregroundStyle(isEnabled ? Tokens.Accent.onPrimary : Tokens.Ink.tertiary)
  }
}
