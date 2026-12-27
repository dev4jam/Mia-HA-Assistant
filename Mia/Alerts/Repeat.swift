import Foundation

/// How a reminder comes back.
nonisolated struct Repeat: Codable, Equatable, Sendable {
  /// The raw values are what the model writes.
  enum Rule: String, CaseIterable, Codable, Sendable {
    case daily, weekdays, weekly
    case biweekly = "every_two_weeks"
    case monthly
    case monthEnd = "last_day_of_month"
    case yearly
  }

  let rule: Rule
  /// Everything is counted from here, so the 31st is the 31st again after a short month.
  let anchor: Date
  /// The same for every time it comes.
  var series = UUID()

  /// `nil` only when the calendar gives up.
  func next(after date: Date, calendar: Calendar = .current) -> Date? {
    for index in 0..<40_000 {
      guard let day = day(index, calendar) else { return nil }

      if day > date, rule != .weekdays || !calendar.isDateInWeekend(day) { return day }
    }

    return nil
  }

  /// The first time from the chosen day on that is still to come.
  func first(now: Date, calendar: Calendar = .current) -> Date? {
    next(after: max(anchor.addingTimeInterval(-1), now), calendar: calendar)
  }

  /// The last time until now, for one that came round while the app was closed.
  func last(from date: Date, now: Date, calendar: Calendar = .current) -> Date {
    var last = date

    while let next = next(after: last, calendar: calendar), next <= now { last = next }

    return last
  }

  // MARK: - Private

  private func day(_ index: Int, _ calendar: Calendar) -> Date? {
    switch rule {
    case .daily, .weekdays: return calendar.date(byAdding: .day, value: index, to: anchor)
    case .weekly: return calendar.date(byAdding: .day, value: 7 * index, to: anchor)
    case .biweekly: return calendar.date(byAdding: .day, value: 14 * index, to: anchor)
    // The calendar takes the last day when a month has no 31st.
    case .monthly: return calendar.date(byAdding: .month, value: index, to: anchor)
    case .yearly: return calendar.date(byAdding: .year, value: index, to: anchor)
    case .monthEnd:
      guard let day = calendar.date(byAdding: .month, value: index, to: anchor),
        let length = calendar.range(of: .day, in: .month, for: day)?.count
      else { return nil }

      return calendar.date(byAdding: .day, value: length - calendar.component(.day, from: day), to: day)
    }
  }
}
