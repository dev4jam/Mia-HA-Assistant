import MiaTheme
import SwiftUI

extension View {
  /// Rises from the background: light from the top left, shadow at the bottom right.
  public func raised(_ elevation: Elevation = .high, in shape: some Shape, fill: Color = .surface) -> some View {
    background {
      shape
        .fill(fill)
        .shadow(color: .edgeShade, radius: elevation.blur, x: elevation.offset, y: elevation.offset)
        .shadow(color: .edgeLight, radius: elevation.blur, x: -elevation.offset, y: -elevation.offset)
    }
  }

  /// Pressed into the background.
  public func sunken(in shape: some Shape) -> some View {
    background {
      shape.fill(
        Color.surfaceSunken
          .shadow(.inner(color: .edgeShade, radius: 4, x: 3, y: 3))
          .shadow(.inner(color: .edgeLight, radius: 4, x: -3, y: -3)))
    }
  }

  /// A text field in a groove.
  public func softField() -> some View {
    textFieldStyle(.plain)
      .font(Typography.body)
      .padding(.horizontal, Spacing.lg)
      .padding(.vertical, Spacing.md)
      .sunken(in: .rect(cornerRadius: 24))
  }
}
