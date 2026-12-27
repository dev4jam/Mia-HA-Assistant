import Foundation

/// Tells day from night by the position of the sun. Needs no network, only the time and the coordinates.
nonisolated enum Daylight {
  /// The sun rises and sets when its centre is this far below the horizon: half its size and the bending of light.
  private static let horizon = -0.833

  static func isDay(_ date: Date, at place: Coordinate) -> Bool { height(date, at: place) > horizon }

  /// Degrees above the horizon, by the low-precision formulas of the Astronomical Almanac, good to a minute or two.
  static func height(_ date: Date, at place: Coordinate) -> Double {
    let radians = Double.pi / 180
    let days = date.timeIntervalSince1970 / 86_400 - 10_957.5
    let anomaly = (357.528 + 0.9856003 * days) * radians
    let longitude = (280.460 + 0.9856474 * days + 1.915 * sin(anomaly) + 0.020 * sin(2 * anomaly)) * radians
    let tilt = (23.439 - 0.0000004 * days) * radians
    let ascension = atan2(cos(tilt) * sin(longitude), cos(longitude))
    let declination = asin(sin(tilt) * sin(longitude))
    let hour = (280.46061837 + 360.98564736629 * days + place.longitude) * radians - ascension
    let latitude = place.latitude * radians

    return asin(sin(latitude) * sin(declination) + cos(latitude) * cos(declination) * cos(hour)) / radians
  }
}
