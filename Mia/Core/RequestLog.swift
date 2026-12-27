import Foundation
import Observation

/// How long the latest requests took and what was done. Never holds what was said.
@Observable
final class RequestLog {
  nonisolated struct Entry: Codable, Equatable, Identifiable, Sendable {
    var id = UUID()
    let date: Date
    let model: String
    let role: ModelRole
    /// From sending to the first text. `nil` when no text came.
    let firstText: Duration?
    let total: Duration
    let isSuccess: Bool
    /// What was done at home or in the memory, such as "HassTurnOn: Lamp".
    var actions: [String]?
    /// Where the time went, see `Steps`.
    var steps: [String]?
  }

  static let limit = 50

  private(set) var entries: [Entry]

  @ObservationIgnored private let defaults: UserDefaults

  init(defaults: UserDefaults) {
    self.defaults = defaults
    entries = defaults.data(forKey: "requestLog").flatMap { try? JSONDecoder().decode([Entry].self, from: $0) } ?? []
  }

  /// Newest first.
  func add(_ entry: Entry) {
    entries = Array(([entry] + entries).prefix(Self.limit))
    defaults.set(try? JSONEncoder().encode(entries), forKey: "requestLog")
  }
}
