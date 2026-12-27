import CoreGraphics

public enum Spacing {
  public static let xs: CGFloat = 4
  public static let sm: CGFloat = 8
  public static let md: CGFloat = 12
  public static let lg: CGFloat = 16
  public static let xl: CGFloat = 20
  public static let xxl: CGFloat = 28
  public static let xxxl: CGFloat = 40
}

public enum Radius {
  public static let small: CGFloat = 16
  public static let card: CGFloat = 28
}

/// How far things rise from the background or sink into it.
public struct Elevation: Sendable {
  public let offset: CGFloat
  public let blur: CGFloat

  /// Buttons and small controls.
  public static let low = Elevation(offset: 3, blur: 5)
  /// Cards.
  public static let high = Elevation(offset: 7, blur: 12)
}
