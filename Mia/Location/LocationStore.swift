import Foundation
import Observation

/// Remembers the last place of the phone, so that an answer never waits for a new search.
/// The coordinates are not logged. Only Apple gets them, to name the suburb.
@Observable
final class LocationStore {
  private struct Saved: Codable {
    let coordinate: Coordinate
    let date: Date
  }

  private struct Named: Codable {
    let locality: Locality
    let coordinate: Coordinate
  }

  private(set) var last: Coordinate?
  private var named: Named?

  /// The suburb of the phone. `nil` until Apple has named it, and again after a longer way without a network.
  var locality: Locality? {
    guard let named, let last, named.coordinate.distance(to: last) < Self.reach else { return nil }

    return named.locality
  }

  @ObservationIgnored private let source: any LocationSource
  @ObservationIgnored private let names: any LocalityNames
  @ObservationIgnored private let defaults: UserDefaults
  @ObservationIgnored private let now: () -> Date
  @ObservationIgnored private var date = Date.distantPast
  @ObservationIgnored private var search: Task<Void, Never>?

  private static let key = "lastLocation"
  private static let nameKey = "lastLocality"
  private static let freshness: TimeInterval = 900
  /// Kilometres. After a shorter move the name is not asked for again.
  private static let move = 0.3
  /// Kilometres. An old name is still about right.
  private static let reach = 2.0

  init(
    source: any LocationSource = PhoneLocation(), names: any LocalityNames = MapNames(), defaults: UserDefaults,
    now: @escaping () -> Date = { .now }
  ) {
    self.source = source
    self.names = names
    self.defaults = defaults
    self.now = now

    if let saved = defaults.data(forKey: Self.key).flatMap({ try? JSONDecoder().decode(Saved.self, from: $0) }) {
      last = saved.coordinate
      date = saved.date
    }

    named = defaults.data(forKey: Self.nameKey).flatMap { try? JSONDecoder().decode(Named.self, from: $0) }
  }

  /// The last known place at once, with a new search behind it when it is old. Waits only when nothing is known.
  func current() async -> Coordinate? {
    let search = refresh()

    if last == nil { await search?.value }

    return last
  }

  /// Looks for the phone unless the last answer is fresh. Several calls share one search.
  @discardableResult
  func refresh() -> Task<Void, Never>? {
    if let search { return search }

    let isOld = last == nil || now().timeIntervalSince(date) >= Self.freshness

    guard source.isAllowed, isOld || needsName else { return nil }

    let task = Task {
      if isOld, let found = await source.find() { save(found) }

      await findName()
      search = nil
    }
    search = task

    return task
  }

  private var needsName: Bool {
    guard let last else { return false }

    return named.map { $0.coordinate.distance(to: last) >= Self.move } ?? true
  }

  private func findName() async {
    guard needsName, let last, let locality = await names.name(at: last) else { return }

    let named = Named(locality: locality, coordinate: last)
    self.named = named
    defaults.set(try? JSONEncoder().encode(named), forKey: Self.nameKey)
  }

  private func save(_ coordinate: Coordinate) {
    last = coordinate
    date = now()
    defaults.set(try? JSONEncoder().encode(Saved(coordinate: coordinate, date: date)), forKey: Self.key)
  }
}
