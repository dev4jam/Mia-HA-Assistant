import SwiftUI

/// Fonts by purpose. All of them are the system font and grow with the text size of the device.
public enum Typography {
  /// Large figures: date and time.
  public static let display = Font.system(size: 56, weight: .bold).width(.expanded)
  public static let clock = clock(40)
  public static let title = Font.system(.title, weight: .bold).width(.expanded)
  public static let headline = Font.system(.headline, weight: .semibold)
  public static let body = Font.system(.body)
  public static let caption = Font.system(.footnote)
  public static let pill = Font.system(.caption2, weight: .semibold).width(.expanded)

  public static func clock(_ size: CGFloat) -> Font { .system(size: size, weight: .bold).width(.expanded) }
}

extension EnvironmentValues {
  /// Larger than 1 on a big screen that is read from across the room.
  @Entry public var sizeFactor: CGFloat = 1
}

struct ScaledFont: ViewModifier {
  @Environment(\.sizeFactor) private var factor
  let font: Font

  func body(content: Content) -> some View { content.font(factor == 1 ? font : font.scaled(by: factor)) }
}

extension View {
  /// A font that follows `sizeFactor`.
  public func scaledFont(_ font: Font) -> some View { modifier(ScaledFont(font: font)) }

  public func displayStyle() -> some View {
    scaledFont(Typography.display).foregroundStyle(Color.textPrimary).monospacedDigit().lineLimit(1)
      .minimumScaleFactor(0.5)
  }

  public func titleStyle() -> some View { scaledFont(Typography.title).foregroundStyle(Color.textPrimary) }

  public func headlineStyle() -> some View { scaledFont(Typography.headline).foregroundStyle(Color.textPrimary) }

  public func bodyStyle() -> some View { scaledFont(Typography.body).foregroundStyle(Color.textPrimary) }

  public func captionStyle() -> some View { scaledFont(Typography.caption).foregroundStyle(Color.textSecondary) }
}
