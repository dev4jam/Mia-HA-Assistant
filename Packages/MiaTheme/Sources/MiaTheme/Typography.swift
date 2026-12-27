import SwiftUI

/// Fonts by purpose. All of them are the system font and grow with the text size of the phone.
public enum Typography {
  /// Large figures: date and time.
  public static let display = Font.system(size: 56, weight: .bold).width(.expanded)
  public static let clock = Font.system(size: 40, weight: .bold).width(.expanded)
  public static let title = Font.system(.title, weight: .bold).width(.expanded)
  public static let headline = Font.system(.headline, weight: .semibold)
  public static let body = Font.system(.body)
  public static let caption = Font.system(.footnote)
  public static let pill = Font.system(.caption2, weight: .semibold).width(.expanded)
}

extension View {
  public func displayStyle() -> some View {
    font(Typography.display).foregroundStyle(Color.textPrimary).monospacedDigit().lineLimit(1)
      .minimumScaleFactor(0.5)
  }

  public func clockStyle() -> some View {
    font(Typography.clock).foregroundStyle(Color.textPrimary).monospacedDigit().lineLimit(1).minimumScaleFactor(0.5)
  }

  public func titleStyle() -> some View { font(Typography.title).foregroundStyle(Color.textPrimary) }

  public func headlineStyle() -> some View { font(Typography.headline).foregroundStyle(Color.textPrimary) }

  public func bodyStyle() -> some View { font(Typography.body).foregroundStyle(Color.textPrimary) }

  public func captionStyle() -> some View { font(Typography.caption).foregroundStyle(Color.textSecondary) }
}
