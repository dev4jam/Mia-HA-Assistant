import Foundation

/// Remembers the last place of the phone, so that an answer never waits for a new search.
/// The coordinates stay on the phone: they are not logged and not sent anywhere.
final class LocationStore {
  private struct Saved: Codable {
    let coordinate: Coordinate
    let date: Date
  }

  private(set) var last: Coordinate?

  private let source: any LocationSource
  private let defaults: UserDefaults
  private let now: () -> Date
  private var date = Date.distantPast
  private var search: Task<Void, Never>?

  private static let key = "lastLocation"
  private static let freshness: TimeInterval = 900

  init(source: any LocationSource = PhoneLocation(), defaults: UserDefaults, now: @escaping () -> Date = { .now }) {
    self.source = source
    self.defaults = defaults
    self.now = now

    if let saved = defaults.data(forKey: Self.key).flatMap({ try? JSONDecoder().decode(Saved.self, from: $0) }) {
      last = saved.coordinate
      date = saved.date
    }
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

    guard source.isAllowed, last == nil || now().timeIntervalSince(date) >= Self.freshness else { return nil }

    let task = Task {
      if let found = await source.find() { save(found) }

      search = nil
    }
    search = task

    return task
  }

  private func save(_ coordinate: Coordinate) {
    last = coordinate
    date = now()
    defaults.set(try? JSONEncoder().encode(Saved(coordinate: coordinate, date: date)), forKey: Self.key)
  }
}
