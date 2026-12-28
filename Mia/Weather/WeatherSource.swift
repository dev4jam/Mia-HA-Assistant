import Foundation

/// What a provider may need to do its work. A provider takes only what it uses.
nonisolated struct WeatherContext: Sendable {
  let session: WebSession
  let place: WeatherPlace?
  /// The connection to Home Assistant, when there is one.
  let home: HomeConnection?
  /// Loads a file of an FTP server. `URLSession` must not do that, see `FTP`.
  var file: @Sendable (URL) async throws -> Data = { try await FTP.data(from: $0) }
}

/// One line in the list of weather sources: how it is called and how it is made.
nonisolated struct WeatherSource: Identifiable, Sendable {
  let id: String
  let title: String
  /// Shown under the list. Names the owner of the data and the conditions.
  let credit: String
  let makePlaces: (@Sendable (WeatherContext) -> any WeatherPlaces)?
  let makeProvider: @Sendable (WeatherContext) throws(WeatherError) -> any WeatherProvider

  var needsPlace: Bool { makePlaces != nil }
}

nonisolated extension WeatherSource {
  /// Add a new source here. The first one is used until the user picks another.
  static let all: [WeatherSource] = [.bureauOfMeteorology, .homeAssistant]

  static func source(_ id: String?) -> WeatherSource { all.first { $0.id == id } ?? all[0] }
}
