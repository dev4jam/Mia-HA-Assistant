import SwiftUI

/// Light from sunrise to sunset and dark at night. Follows the phone when this is switched off, or while the place of
/// the phone is not known.
struct DaylightTheme: ViewModifier {
  @Environment(AppModel.self) private var model
  /// Moves on twice a minute, so that the theme is asked for again.
  @State private var date = Date.now

  func body(content: Content) -> some View {
    content
      .onChange(of: model.theme(at: date), initial: true) { _, theme in show(theme) }
      .task {
        while !Task.isCancelled {
          try? await Task.sleep(for: .seconds(30))
          date = .now
        }
      }
  }

  /// Set on the window: an open sheet keeps the old theme when `preferredColorScheme` goes back to `nil`.
  private func show(_ theme: ColorScheme?) {
    let style: UIUserInterfaceStyle =
      switch theme {
      case .light: .light
      case .dark: .dark
      default: .unspecified
      }

    for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
      for window in scene.windows { window.overrideUserInterfaceStyle = style }
    }
  }
}

extension AppModel {
  /// `nil` leaves the choice to the phone.
  func theme(at date: Date) -> ColorScheme? {
    guard settings.followsDaylight, let place = knownPlace else { return nil }

    return Daylight.isDay(date, at: place) ? .light : .dark
  }

  /// For pictures with the sun or the moon. Without a place it goes by the clock.
  func isNight(_ date: Date, calendar: Calendar = .current) -> Bool {
    if let place = knownPlace { return !Daylight.isDay(date, at: place) }

    return !(6..<20).contains(calendar.component(.hour, from: date))
  }

  /// The place that the weather is shown for.
  var weatherPlace: String? {
    let locality = weather.followsLocation && weather.source.needsPlace ? location.locality?.name : nil

    return locality ?? weather.place?.name
  }

  /// Without the location the place picked for the weather is close enough.
  private var knownPlace: Coordinate? { location.last ?? weather.place?.coordinate }
}
