import Foundation

/// A source of weather for one place. The rest of the app knows only this protocol.
/// `docs/weather-providers.md` explains how to add one.
nonisolated protocol WeatherProvider: Sendable {
  func report() async throws -> WeatherReport
}

/// A source where the user has to pick a place. Sources that already know the place do not need this.
nonisolated protocol WeatherPlaces: Sendable {
  func places() async throws -> [WeatherPlace]
}

nonisolated struct WeatherPlace: Codable, Equatable, Hashable, Identifiable, Sendable {
  /// Whatever the source needs to find the place again.
  let id: String
  let name: String
  /// State or country, to group the list and to tell places with the same name apart.
  let region: String
  /// Lets the app find the nearest place by itself. Without it the user has to pick one.
  var coordinate: Coordinate?
}

/// Weather in one form for every source. Celsius, millimetres, kilometres per hour.
nonisolated struct WeatherReport: Codable, Equatable, Sendable {
  struct Now: Codable, Equatable, Sendable {
    var temperature: Double?
    var feelsLike: Double?
    var humidity: Double?
    var wind: Double?
    var rainSinceMorning: Double?
    var summary: String?
    /// Leave it empty when the source has a state that does not fit: the app shows `summary` then.
    var sky: WeatherSky?
    /// Where it was measured, when that is not the place itself.
    var station: String?
    var time: Date?
  }

  struct Period: Codable, Equatable, Sendable {
    var start: Date
    var summary: String?
    /// Leave it empty when the source has a state that does not fit: the app shows `summary` then.
    var sky: WeatherSky?
    var lowest: Double?
    var highest: Double?
    /// Percent.
    var rainChance: Double?
    /// As the source words it, such as "1 to 5 mm".
    var rainAmount: String?
    var wind: Double?
  }

  var place: String
  var now: Now?
  var days: [Period]
  var hours: [Period]
}

nonisolated enum WeatherError: Error, Equatable {
  /// The user has not picked a place yet, and the location is not known.
  case noPlace
  /// The source knows no place near the phone.
  case tooFar
  case unreachable
  /// The source answered with something unexpected.
  case unreadable
  case notConnected
}
