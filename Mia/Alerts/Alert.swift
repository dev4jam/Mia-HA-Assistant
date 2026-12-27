import Foundation

/// A timer or a reminder: something Mia says by herself at a certain time.
nonisolated struct Alert: Codable, Equatable, Identifiable, Sendable {
  enum Kind: Codable, Equatable, Sendable {
    case timer(length: TimeInterval)
    case reminder
  }

  let id: UUID
  /// A small number the model uses to point at it.
  let number: Int
  let kind: Kind
  /// What it is for, in the language of the conversation.
  var text: String
  var date: Date
  /// Only a reminder has one.
  var repeats: Repeat?

  var isTimer: Bool { if case .timer = kind { true } else { false } }

  /// When the timer was started, for a count that is shown outside the app.
  var start: Date { if case .timer(let length) = kind { date.addingTimeInterval(-length) } else { date } }

  /// How long it is repeated when nobody answers. A reminder is also on the screen of the phone, a pan is on the fire.
  var ringingTime: TimeInterval { isTimer ? 300 : 30 }
}

nonisolated extension Alert {
  /// "04:32", or "1:04:32" from an hour on.
  static func clock(_ seconds: TimeInterval) -> String {
    let seconds = max(0, Int(seconds.rounded(.up)))
    let rest = String(format: "%02d:%02d", seconds / 60 % 60, seconds % 60)

    return seconds >= 3_600 ? "\(seconds / 3_600):\(rest)" : rest
  }
}

/// The part of the instructions about running timers and coming reminders.
nonisolated enum AlertText {
  static func list(_ alerts: [Alert], ended: [Alert], now: Date, timeZone: TimeZone = .current) -> String {
    let lines = alerts.map { alert in
      switch alert.kind {
      case .timer(let length):
        "\(alert.number) | timer | \(alert.text) | set for \(Alert.clock(length)) | "
          + "\(Alert.clock(alert.date.timeIntervalSince(now))) left"
      case .reminder:
        "\(alert.number) | reminder | \(alert.text) | \(time(alert.date, timeZone))"
          + (alert.repeats.map { " | repeats \($0.rule.rawValue)" } ?? "")
      }
    }

    return (lines + ended.map { "just ended | \($0.isTimer ? "timer" : "reminder") | \($0.text)" })
      .joined(separator: "\n")
  }

  static func time(_ date: Date, _ timeZone: TimeZone) -> String {
    date.formatted(
      Date.FormatStyle(locale: Locale(identifier: "en_GB"), timeZone: timeZone).weekday(.wide).day().month(.wide)
        .year().hour(.twoDigits(amPM: .omitted)).minute(.twoDigits))
  }

  /// The model gives the local time without a zone.
  static func date(_ text: String, timeZone: TimeZone = .current) -> Date? {
    let parts = text.split { !$0.isNumber }.compactMap { Int($0) }

    guard parts.count >= 3 else { return nil }

    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = timeZone
    let components = DateComponents(
      year: parts[0], month: parts[1], day: parts[2], hour: parts.count > 3 ? parts[3] : 9,
      minute: parts.count > 4 ? parts[4] : 0)

    // Without this check the 31st of February becomes a day in March.
    guard components.isValidDate(in: calendar) else { return nil }

    return calendar.date(from: components)
  }
}
