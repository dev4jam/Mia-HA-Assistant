import SwiftUI
import UIKit

/// Raw colours. Screens never use these, they use the names in `Colors.swift`.
enum Atoms {
  static let grey50: UInt32 = 0xFFFFFF
  static let grey100: UInt32 = 0xE6E6EA
  static let grey150: UInt32 = 0xDADADF
  static let grey300: UInt32 = 0xB4B4BE
  static let grey400: UInt32 = 0xA2A2AC
  static let grey500: UInt32 = 0x8C8C96
  static let grey600: UInt32 = 0x5C5C66
  static let grey750: UInt32 = 0x36363C
  static let grey800: UInt32 = 0x26262A
  static let grey850: UInt32 = 0x1F1F23
  static let grey900: UInt32 = 0x131316
  static let black: UInt32 = 0x000000
  static let blue500: UInt32 = 0x2563EB
  static let blue300: UInt32 = 0x6EA8FF
  static let red500: UInt32 = 0xC9303C
  static let red300: UInt32 = 0xFF6B73
}

extension UIColor {
  convenience init(rgb: UInt32, opacity: Double = 1) {
    self.init(
      red: Double(rgb >> 16 & 0xFF) / 255, green: Double(rgb >> 8 & 0xFF) / 255, blue: Double(rgb & 0xFF) / 255,
      alpha: opacity)
  }
}

extension Color {
  /// One colour for the light and one for the dark appearance.
  init(light: UInt32, dark: UInt32, lightOpacity: Double = 1, darkOpacity: Double = 1) {
    self.init(
      uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
          ? UIColor(rgb: dark, opacity: darkOpacity) : UIColor(rgb: light, opacity: lightOpacity)
      })
  }
}
