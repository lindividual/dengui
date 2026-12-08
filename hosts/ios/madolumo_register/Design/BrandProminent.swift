import SwiftUI

/// 实心主按钮 —— **品牌色底 + 跟着翻转的字色**。
///
/// 为什么不直接用 `.buttonStyle(.borderedProminent)`：它默认给**白字**，而它
/// **不会从 tint 推出字色**（实测：tint 成品牌绿之后，深色下的实心按钮是亮绿底 + 白字，
/// 1.6:1，整颗读不出来）。蓝色时代白字正好能用，所以这个坑只有换色时才露出来。
///
/// 于是「用 `.borderedProminent` 时得自己给字色」是一条**跨全 App 的规矩**，
/// 靠每处记得写迟早会漏（已经漏过一次：空态那颗）。这里把它收成一条：
/// 调用处只需要 `.brandProminent()`，颜色与字色都在这一处对。
///
/// 禁用态**不套品牌字色**：那时底是系统给的灰，品牌字色（浅色下是白）压上去看不见。
/// 交给系统语义色。
extension View {
  /// - Parameter isEnabled: 传调用处自己的可用条件（默认可用）。禁用时字色走语义色。
  func brandProminent(isEnabled: Bool = true) -> some View {
    buttonStyle(.borderedProminent)
      .controlSize(.large)
      .foregroundStyle(isEnabled ? Tokens.Accent.onPrimary : Tokens.Ink.tertiary)
  }
}
