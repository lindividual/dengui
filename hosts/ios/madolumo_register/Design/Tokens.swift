import SwiftUI
import UIKit

/// Thin alias over tokens generated from `demos/madolumo_register/tokens.json`.
typealias Tokens = MadolumoTokens

extension UIColor {
  convenience init(hex: UInt32) {
    self.init(
      red: CGFloat((hex >> 16) & 0xFF) / 255,
      green: CGFloat((hex >> 8) & 0xFF) / 255,
      blue: CGFloat(hex & 0xFF) / 255,
      alpha: 1
    )
  }
}
