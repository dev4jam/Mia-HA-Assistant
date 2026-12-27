import Foundation
import Observation
import SwiftData

/// The to-do list of the user.
@Observable
final class TodoList {
  // MARK: - Properties

  /// Everything, open and done, the oldest first.
  private(set) var todos: [Todo] = []

  /// A context does not keep its container alive.
  @ObservationIgnored private let container: ModelContainer
  @ObservationIgnored private let now: () -> Date
  @ObservationIgnored private let calendar: Calendar

  // MARK: - Initialization

  init(_ container: ModelContainer, calendar: Calendar = .current, now: @escaping () -> Date = { .now }) {
    self.container = container
    self.calendar = calendar
    self.now = now
    let sorting = [SortDescriptor(\Todo.created)]
    todos = (try? context.fetch(FetchDescriptor<Todo>(sortBy: sorting))) ?? []
  }

  // MARK: - Interface

  func todos(in section: TodoSection) -> [Todo] {
    let found = todos.filter {
      TodoSection.of(day: $0.day, done: $0.done, now: now(), calendar: calendar) == section
    }

    if section == .done { return found.sorted { ($0.done ?? .now) > ($1.done ?? .now) } }

    // Those with a day come first, in the order of the days.
    guard section == .later else { return found }

    return found.filter { $0.day != nil }.sorted { ($0.day ?? .now) < ($1.day ?? .now) }
      + found.filter { $0.day == nil }
  }

  /// The newest open tasks: they are what is named when one is done, moved or deleted.
  var hints: [String] { todos.filter { $0.done == nil }.suffix(20).map(\.text) }

  @discardableResult
  func add(_ text: String, on day: Date?) -> Todo? {
    guard let text = Self.clean(text) else { return nil }

    let todo = Todo(text: text, day: day.map(calendar.startOfDay), created: now())
    context.insert(todo)
    todos.append(todo)
    save()

    return todo
  }

  func change(_ todo: Todo, text: String, day: Date?) {
    todo.text = Self.clean(text) ?? todo.text
    todo.day = day.map(calendar.startOfDay)
    save()
  }

  /// What is opened again is meant for today, whatever day it had.
  func setDone(_ todo: Todo, _ isDone: Bool) {
    if !isDone, todo.done != nil { todo.day = calendar.startOfDay(for: now()) }

    todo.done = isDone ? now() : nil
    save()
  }

  func delete(_ todo: Todo) {
    todos.removeAll { $0.id == todo.id }
    context.delete(todo)
    save()
  }

  /// The open task that is meant by a few words, in any grammatical form. Two that fit are none: better to ask than to
  /// take the wrong one.
  func open(named words: String) -> Todo? {
    let wanted = Self.words(words)

    guard !wanted.isEmpty else { return nil }

    let open = todos.filter { $0.done == nil }
    let similar = open.filter { todo in
      let own = Self.words(todo.text)

      return Self.contains(own, wanted) || Self.contains(wanted, own)
    }

    return self.open(exactly: words) ?? (similar.count == 1 ? similar.first : nil)
  }

  /// The same words, whatever the case and the punctuation.
  func open(exactly text: String) -> Todo? {
    let wanted = Self.words(text)

    return todos.first { $0.done == nil && !wanted.isEmpty && Self.words($0.text) == wanted }
  }

  // MARK: - Private

  private var context: ModelContext { container.mainContext }

  private func save() { try? context.save() }

  private static func clean(_ text: String) -> String? {
    let words = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")

    return words.isEmpty ? nil : words
  }

  private static func words(_ text: String) -> [String] {
    text.lowercased().replacing("ё", with: "е").split { !$0.isLetter && !$0.isNumber }.map(String.init)
  }

  private static func contains(_ text: [String], _ part: [String]) -> Bool {
    !part.isEmpty && part.allSatisfy { word in text.contains { isSame($0, word) } }
  }

  /// «молоко» and «молока»: only the last two letters may differ.
  private static func isSame(_ one: String, _ other: String) -> Bool {
    one == other || one.commonPrefix(with: other).count >= max(3, max(one.count, other.count) - 2)
  }
}
