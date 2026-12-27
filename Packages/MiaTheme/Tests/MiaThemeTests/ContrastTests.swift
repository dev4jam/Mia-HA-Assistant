import SwiftUI
import Testing
import UIKit

@testable import MiaTheme

/// Text has to be readable on both surfaces, in the light and in the dark appearance.
@MainActor
struct ContrastTests {
  private func brightness(_ color: Color, _ style: UIUserInterfaceStyle) -> Double {
    var red: CGFloat = 0
    var green: CGFloat = 0
    var blue: CGFloat = 0
    UIColor(color).resolvedColor(with: UITraitCollection(userInterfaceStyle: style))
      .getRed(&red, green: &green, blue: &blue, alpha: nil)
    let parts = [red, green, blue].map { $0 <= 0.04045 ? $0 / 12.92 : pow(($0 + 0.055) / 1.055, 2.4) }

    return 0.2126 * parts[0] + 0.7152 * parts[1] + 0.0722 * parts[2]
  }

  private func contrast(_ first: Color, _ second: Color, _ style: UIUserInterfaceStyle) -> Double {
    let values = [brightness(first, style), brightness(second, style)].sorted()

    return (values[1] + 0.05) / (values[0] + 0.05)
  }

  @Test(arguments: [UIUserInterfaceStyle.light, .dark])
  func textIsReadable(style: UIUserInterfaceStyle) {
    for surface in [Color.surface, .surfaceSunken] {
      #expect(contrast(.textPrimary, surface, style) >= 7)
      #expect(contrast(.textSecondary, surface, style) >= 4.5)
      #expect(contrast(.live, surface, style) >= 3)
      #expect(contrast(.alert, surface, style) >= 3)
    }

    #expect(contrast(.onStrong, .strong, style) >= 7)
  }
}
