import Foundation
import SwiftData

@Model
final class Todo {
  @Attribute(.unique) var id: UUID
  var text: String
  /// The start of the day it is planned for. `nil`: some time later.
  var day: Date?
  var created: Date
  var done: Date?

  init(id: UUID = UUID(), text: String, day: Date? = nil, created: Date = .now, done: Date? = nil) {
    self.id = id
    self.text = text
    self.day = day
    self.created = created
    self.done = done
  }
}

/// In the order of the screen, which is the order of the owner's own plan.
nonisolated enum TodoSection: String, CaseIterable, Identifiable, Sendable {
  case later, tomorrow, today, done

  var id: Self { self }

  /// What was not done in time stays with today.
  static func of(day: Date?, done: Date?, now: Date, calendar: Calendar = .current) -> TodoSection {
    if done != nil { return .done }

    guard let day else { return .later }

    let distance =
      calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: day)).day ?? 0

    return distance <= 0 ? .today : distance == 1 ? .tomorrow : .later
  }
}
