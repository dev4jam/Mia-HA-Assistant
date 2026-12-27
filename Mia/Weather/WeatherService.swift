import Foundation
import Observation

/// Knows the chosen source and place, and keeps the last report for a while.
@Observable
final class WeatherService {
  // MARK: - Properties

  private(set) var source: WeatherSource
  private(set) var place: WeatherPlace?
  /// The nearest place is found by the location of the phone. Picking a place by hand turns this off.
  var followsLocation: Bool {
    didSet {
      defaults.set(followsLocation, forKey: Self.followsKey)
      anchor = nil
    }
  }

  let sources: [WeatherSource]
  @ObservationIgnored private let defaults: UserDefaults
  @ObservationIgnored private let session: URLSession
  @ObservationIgnored private let home: @MainActor () -> HomeConnection?
  @ObservationIgnored private let location: @MainActor () async -> Coordinate?
  @ObservationIgnored private let locality: @MainActor () -> Locality?
  @ObservationIgnored private let now: () -> Date
  /// Where the phone was when the source had nothing near it.
  @ObservationIgnored private var farAway: Coordinate?
  /// Where the phone was when the nearest place was looked up. Kept, because the list of places loads slowly.
  private var anchor: Coordinate? {
    get {
      defaults.data(forKey: Self.anchorKey(source)).flatMap { try? JSONDecoder().decode(Coordinate.self, from: $0) }
    }
    set { defaults.set(newValue.flatMap { try? JSONEncoder().encode($0) }, forKey: Self.anchorKey(source)) }
  }
  @ObservationIgnored private var last: (report: WeatherReport, date: Date)?

  /// Sources update a few times a day, measurements more often.
  private static let freshness: TimeInterval = 900
  private static let followsKey = "weatherFollowsLocation"
  /// Kilometres. A shorter move does not change the place, a longer way to it makes its weather useless.
  private static let move: Double = 3
  private static let reach: Double = 300

  // MARK: - Initialization

  init(
    defaults: UserDefaults, session: URLSession, sources: [WeatherSource] = WeatherSource.all,
    now: @escaping () -> Date = { .now }, location: @escaping @MainActor () async -> Coordinate? = { nil },
    locality: @escaping @MainActor () -> Locality? = { nil },
    home: @escaping @MainActor () -> HomeConnection?
  ) {
    self.defaults = defaults
    self.session = session
    self.sources = sources
    self.now = now
    self.location = location
    self.locality = locality
    self.home = home
    let id = defaults.string(forKey: "weatherSource")
    let source = sources.first { $0.id == id } ?? sources[0]
    self.source = source
    let place = Self.savedPlace(for: source, in: defaults)
    self.place = place
    // Written down at once: a place found later must not look like one picked by hand.
    let follows = defaults.object(forKey: Self.followsKey) as? Bool ?? (place == nil)
    defaults.set(follows, forKey: Self.followsKey)
    followsLocation = follows
  }

  // MARK: - Interface

  func use(_ source: WeatherSource) {
    self.source = source
    defaults.set(source.id, forKey: "weatherSource")
    place = Self.savedPlace(for: source, in: defaults)
    farAway = nil
    last = nil
  }

  /// The user picked this place.
  func use(_ place: WeatherPlace) {
    followsLocation = false
    save(place)
  }

  func places() async throws -> [WeatherPlace] {
    guard let makePlaces = source.makePlaces else { return [] }

    return try await makePlaces(context).places()
  }

  /// The weather of the nearest place the source knows. It carries the name of where the phone really is.
  func report() async throws -> WeatherReport {
    var report = try await sourceReport()

    if followsLocation, source.needsPlace, let locality = locality() {
      report.place = locality.name
      // Another suburb in the data only confuses the answer.
      report.now?.station = nil
    }

    return report
  }

  // MARK: - Private

  private func sourceReport() async throws -> WeatherReport {
    if followsLocation, source.needsPlace { try await findPlace() }

    if let last, now().timeIntervalSince(last.date) < Self.freshness { return last.report }

    if source.needsPlace, place == nil { throw WeatherError.noPlace }

    let id = source.id
    let place = place
    let report = try await source.makeProvider(context).report()

    // The user may have picked another source in the meantime.
    if id == source.id, place == self.place { last = (report, now()) }

    return report
  }

  /// Moves to the place nearest to the phone. Keeps the old one when the location or the list is not available.
  private func findPlace() async throws {
    guard let here = await location() else { return }

    if place != nil, let anchor, anchor.distance(to: here) < Self.move { return }

    if let farAway, farAway.distance(to: here) < Self.move { throw WeatherError.tooFar }

    let id = source.id
    let found: [WeatherPlace]

    do { found = try await places() } catch {
      if place == nil { throw error }

      return
    }

    // The user may have chosen something else in the meantime.
    guard id == source.id, followsLocation else { return }

    let distances = found.compactMap { place in place.coordinate.map { (place, $0.distance(to: here)) } }

    guard let nearest = distances.min(by: { $0.1 < $1.1 }) else { return }

    guard nearest.1 <= Self.reach else {
      farAway = here

      throw WeatherError.tooFar
    }

    farAway = nil
    anchor = here

    if nearest.0 != place { save(nearest.0) }
  }

  private func save(_ place: WeatherPlace) {
    self.place = place
    defaults.set(try? JSONEncoder().encode(place), forKey: Self.placeKey(source))
    last = nil
  }

  private var context: WeatherContext { WeatherContext(session: session, place: place, home: home()) }

  private static func anchorKey(_ source: WeatherSource) -> String { "weatherAnchor.\(source.id)" }

  private static func placeKey(_ source: WeatherSource) -> String { "weatherPlace.\(source.id)" }

  private static func savedPlace(for source: WeatherSource, in defaults: UserDefaults) -> WeatherPlace? {
    defaults.data(forKey: placeKey(source)).flatMap { try? JSONDecoder().decode(WeatherPlace.self, from: $0) }
  }
}
