import Foundation

/// A to-do list in Markdown with one heading for today, one for tomorrow, one for later and one for what is done.
/// Changes only the lines it has to and leaves everything else as it is.
nonisolated struct TaskFile: Equatable, Sendable {
  enum Section: String, CaseIterable, Sendable {
    case today, tomorrow, later, done

    fileprivate var words: [String] {
      switch self {
      case .today: ["сегодня", "today"]
      case .tomorrow: ["завтра", "tomorrow"]
      case .later: ["пул", "потом", "позже", "будущ", "later", "backlog", "someday", "future"]
      case .done: ["сделано", "готово", "выполнено", "done", "completed"]
      }
    }
  }

  private struct Heading {
    let line: Int
    let end: Int
    let section: Section
    let day: DateComponents?
  }

  // MARK: - Properties

  private var lines: [String]

  var text: String { lines.joined(separator: "\n") }
  /// Something can be added.
  var isUsable: Bool { headings.contains { $0.section == .today } }

  init(_ text: String) { lines = text.components(separatedBy: "\n") }

  // MARK: - Interface

  /// Tasks that are not done, without the check box.
  func open(_ section: Section) -> [String] {
    headings.filter { $0.section == section }.flatMap { heading in
      lines[(heading.line + 1)..<heading.end].compactMap(Self.openTask)
    }
  }

  /// "Home" in "Home: water the plants", the most used first. Only those that come back.
  var categories: [String] {
    var counts: [String: Int] = [:]

    for line in lines {
      guard let box = line.firstMatch(of: /^\s*[-*] \[.\] (.{2,24}?): \S/) else { continue }

      counts[String(box.1), default: 0] += 1
    }

    return counts.filter { $0.value > 1 }.sorted { ($1.value, $0.key) < ($0.value, $1.key) }.prefix(10).map(\.key)
  }

  /// Puts a task under the day it is for and returns the heading. The dates in the headings come first: before the list
  /// is turned over in the morning, "tomorrow" in the file is already today. A day without a heading goes to later,
  /// with the date behind the task.
  mutating func add(_ task: String, on day: Date?, now: Date, calendar: Calendar = .current) -> String? {
    let headings = headings
    let wanted = day.map { calendar.dateComponents([.year, .month, .day], from: $0) }
    var task = task
    var target: Heading?

    if let day, let wanted {
      let planned = headings.filter { $0.section == .today || $0.section == .tomorrow }
      target = planned.first { $0.day == wanted }

      if target == nil, calendar.isDate(day, inSameDayAs: now) { target = planned.first { $0.section == .today } }

      if target == nil, let next = calendar.date(byAdding: .day, value: 1, to: now),
        calendar.isDate(day, inSameDayAs: next)
      {
        target = planned.first { $0.section == .tomorrow && $0.day == nil }
      }

      if target == nil {
        task += String(format: " (%02d.%02d)", wanted.day ?? 0, wanted.month ?? 0)
      }
    }

    guard let target = target ?? headings.first(where: { $0.section == .later }) else { return nil }

    insert("- [ ] " + task, under: target)

    return Self.title(lines[target.line])
  }

  /// Ticks a task off. A task planned for another day moves to today, because that is when it was done.
  mutating func complete(_ task: String) -> String? {
    let wanted = Self.plain(task)

    guard !wanted.isEmpty else { return nil }

    let candidates = headings.filter { $0.section != .done }.flatMap { heading in
      ((heading.line + 1)..<heading.end).compactMap { line in
        Self.openTask(lines[line]).map { (line: line, text: $0, section: heading.section) }
      }
    }
    let exact = candidates.filter { Self.plain($0.text) == wanted }
    let similar = candidates.filter { Self.plain($0.text).contains(wanted) }

    // Two similar tasks: better to ask than to tick off the wrong one.
    guard let found = exact.first ?? (similar.count == 1 ? similar.first : nil) else { return nil }

    let ticked = lines[found.line].replacing(/\[ \]/, with: "[x]", maxReplacements: 1)

    if found.section == .today {
      lines[found.line] = ticked
    } else {
      lines.remove(at: found.line)

      if let today = headings.first(where: { $0.section == .today }) { insert(ticked, under: today) }
    }

    return found.text
  }

  // MARK: - Private

  private var headings: [Heading] {
    let starts = lines.indices.filter { lines[$0].hasPrefix("#") }

    return starts.enumerated().compactMap { index, line in
      let title = lines[line].lowercased()

      guard lines[line].hasPrefix("##"),
        let section = Section.allCases.first(where: { $0.words.contains(where: title.contains) })
      else { return nil }

      let end = index + 1 < starts.count ? starts[index + 1] : lines.count

      return Heading(line: line, end: end, section: section, day: Self.day(in: title))
    }
  }

  /// After the last entry, or one empty line below the heading.
  private mutating func insert(_ entry: String, under heading: Heading) {
    let last = ((heading.line + 1)..<heading.end).last { !lines[$0].trimmingCharacters(in: .whitespaces).isEmpty }

    if let last {
      lines.insert(entry, at: last + 1)
    } else {
      lines.insert(contentsOf: ["", entry], at: heading.line + 1)
    }
  }

  private static func openTask(_ line: String) -> String? {
    line.firstMatch(of: /^\s*[-*] \[ \] (.*\S)/).map { String($0.1) }
  }

  private static func title(_ line: String) -> String { String(line.drop { $0 == "#" || $0 == " " }) }

  private static func plain(_ text: String) -> String {
    text.lowercased().replacing("ё", with: "е").split { !$0.isLetter && !$0.isNumber }.joined(separator: " ")
  }

  private static func day(in title: String) -> DateComponents? {
    if let found = title.firstMatch(of: /(\d{1,2})\.(\d{1,2})\.(\d{4})/) {
      return DateComponents(year: Int(found.3), month: Int(found.2), day: Int(found.1))
    }

    return title.firstMatch(of: /(\d{4})-(\d{2})-(\d{2})/).map {
      DateComponents(year: Int($0.1), month: Int($0.2), day: Int($0.3))
    }
  }
}
