import SwiftUI

/// Colours by purpose. Every one has a light and a dark value.
extension Color {
  // MARK: - Surfaces

  /// The background of every screen and of everything that rises from it.
  public static let surface = Color(light: Atoms.grey100, dark: Atoms.grey800)
  /// The bottom of everything pressed into the background: fields, grooves, wells.
  public static let surfaceSunken = Color(light: Atoms.grey150, dark: Atoms.grey850)
  /// Light that falls on an edge from the top left.
  public static let edgeLight = Color(light: Atoms.grey50, dark: Atoms.grey750, darkOpacity: 0.7)
  /// The shadow on the other side.
  public static let edgeShade = Color(light: Atoms.grey400, dark: Atoms.black, lightOpacity: 0.6, darkOpacity: 0.6)
  /// Thin lines: dividers and outlines.
  public static let outline = Color(light: Atoms.grey300, dark: Atoms.grey750)

  // MARK: - Text

  public static let textPrimary = Color(light: Atoms.grey900, dark: Atoms.grey100)
  public static let textSecondary = Color(light: Atoms.grey600, dark: Atoms.grey300)
  public static let textDisabled = Color(light: Atoms.grey500, dark: Atoms.grey600)

  // MARK: - Accents

  /// The one main action of a screen and chosen values.
  public static let strong = Color(light: Atoms.grey900, dark: Atoms.grey100)
  public static let onStrong = Color(light: Atoms.grey50, dark: Atoms.grey900)
  /// Something is happening now.
  public static let live = Color(light: Atoms.blue500, dark: Atoms.blue300)
  /// Something went wrong, or will be deleted.
  public static let alert = Color(light: Atoms.red500, dark: Atoms.red300)
}
