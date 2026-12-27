import Foundation
import Observation

/// Knows the chosen source and place, and keeps the last report for a while.
@Observable
final class WeatherService {
  // MARK: - Properties

  private(set) var source: WeatherSource
  private(set) var place: WeatherPlace?

  let sources: [WeatherSource]
  @ObservationIgnored private let defaults: UserDefaults
  @ObservationIgnored private let session: URLSession
  @ObservationIgnored private let home: @MainActor () -> HomeConnection?
  @ObservationIgnored private let now: () -> Date
  @ObservationIgnored private var last: (report: WeatherReport, date: Date)?

  /// Sources update a few times a day, measurements more often.
  private static let freshness: TimeInterval = 900

  // MARK: - Initialization

  init(
    defaults: UserDefaults, session: URLSession, sources: [WeatherSource] = WeatherSource.all,
    now: @escaping () -> Date = { .now }, home: @escaping @MainActor () -> HomeConnection?
  ) {
    self.defaults = defaults
    self.session = session
    self.sources = sources
    self.now = now
    self.home = home
    let id = defaults.string(forKey: "weatherSource")
    let source = sources.first { $0.id == id } ?? sources[0]
    self.source = source
    place = Self.savedPlace(for: source, in: defaults)
  }

  // MARK: - Interface

  func use(_ source: WeatherSource) {
    self.source = source
    defaults.set(source.id, forKey: "weatherSource")
    place = Self.savedPlace(for: source, in: defaults)
    last = nil
  }

  func use(_ place: WeatherPlace) {
    self.place = place
    defaults.set(try? JSONEncoder().encode(place), forKey: Self.placeKey(source))
    last = nil
  }

  func places() async throws -> [WeatherPlace] {
    guard let makePlaces = source.makePlaces else { return [] }

    return try await makePlaces(context).places()
  }

  func report() async throws -> WeatherReport {
    if let last, now().timeIntervalSince(last.date) < Self.freshness { return last.report }

    if source.needsPlace, place == nil { throw WeatherError.noPlace }

    let id = source.id
    let place = place
    let report = try await source.makeProvider(context).report()

    // The user may have picked another source in the meantime.
    if id == source.id, place == self.place { last = (report, now()) }

    return report
  }

  // MARK: - Private

  private var context: WeatherContext { WeatherContext(session: session, place: place, home: home()) }

  private static func placeKey(_ source: WeatherSource) -> String { "weatherPlace.\(source.id)" }

  private static func savedPlace(for source: WeatherSource, in defaults: UserDefaults) -> WeatherPlace? {
    defaults.data(forKey: placeKey(source)).flatMap { try? JSONDecoder().decode(WeatherPlace.self, from: $0) }
  }
}
