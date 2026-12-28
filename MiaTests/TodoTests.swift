import Foundation
import SwiftData
import Testing

@testable import Mia

struct TodoTests {
  private final class Clock { var now = Date(timeIntervalSince1970: 1_798_322_400) }

  private let clock = Clock()
  private let container = Database.open(isStored: false)
  private let calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Australia/Hobart") ?? .gmt

    return calendar
  }()

  private func list() -> TodoList { TodoList(container, calendar: calendar) { [clock] in clock.now } }

  private func day(_ distance: Int) -> Date { calendar.date(byAdding: .day, value: distance, to: clock.now) ?? .now }

  private func texts(_ list: TodoList, _ section: TodoSection) -> [String] { list.todos(in: section).map(\.text) }

  @Test func sortsByDay() {
    let list = list()

    for (text, distance) in [("old", -3), ("milk", 0), ("post", 1), ("dentist", 9), ("call", 2)] {
      list.add(text, on: day(distance))
    }

    list.add("photos", on: nil)

    #expect(texts(list, .today) == ["old", "milk"])
    #expect(texts(list, .tomorrow) == ["post"])
    #expect(texts(list, .later) == ["call", "dentist", "photos"])
    #expect(texts(list, .done).isEmpty)
  }

  @Test func tomorrowBecomesToday() {
    let list = list()
    list.add("post", on: day(1))
    clock.now = day(1)

    #expect(texts(list, .today) == ["post"] && texts(list, .tomorrow).isEmpty)
  }

  /// The order of the owner's own plan, and nothing that is done ever goes away.
  @Test func whatIsDoneStaysTheLatestFirst() throws {
    #expect(TodoSection.allCases == [.later, .tomorrow, .today, .done])

    let list = list()

    for (index, text) in ["milk", "post", "call"].enumerated() {
      clock.now = day(index == 0 ? 0 : 1)
      try list.setDone(#require(list.add(text, on: nil)), true)
    }

    clock.now = day(400)
    #expect(texts(list, .done) == ["call", "post", "milk"])
    #expect(TodoText.list(list).contains("done, the latest first: \n- call ("))
  }

  @Test func whatIsDoneCanBeOpenedAgain() throws {
    let list = list()
    let todo = try #require(list.add("milk", on: day(0)))
    list.setDone(todo, true)
    #expect(texts(list, .done) == ["milk"] && texts(list, .today).isEmpty)

    list.setDone(todo, false)
    #expect(texts(list, .today) == ["milk"])
  }

  @Test(arguments: [nil, -3, 1, 9]) func whatIsOpenedAgainIsForToday(distance: Int?) throws {
    let list = list()
    let todo = try #require(list.add("milk", on: distance.map(day)))
    list.setDone(todo, true)
    clock.now = day(2)
    list.setDone(todo, false)

    #expect(texts(list, .today) == ["milk"] && texts(list, .done).isEmpty)
    #expect(todo.day == calendar.startOfDay(for: clock.now))
  }

  @Test func anOpenTaskKeepsItsDay() throws {
    let list = list()
    let todo = try #require(list.add("post", on: day(1)))
    list.setDone(todo, false)

    #expect(texts(list, .tomorrow) == ["post"])
  }

  @Test func survivesARestart() throws {
    let first = list()
    let todo = try #require(first.add(" milk \n and  bread ", on: day(0)))
    first.add("post", on: nil)
    first.change(todo, text: "bread", day: day(1))
    try first.delete(#require(first.open(named: "post")))

    let second = list()
    #expect(texts(second, .tomorrow) == ["bread"])
    #expect(second.todos.count == 1)
  }

  @Test func anEmptyTextChangesNothing() throws {
    let list = list()
    #expect(list.add("  \n", on: nil) == nil)

    let todo = try #require(list.add("milk", on: nil))
    list.change(todo, text: " ", day: nil)
    #expect(todo.text == "milk")
  }

  @Test(arguments: [
    ("купить молоко", "Купить молоко"), ("Молоко!", "Купить молоко"), ("елку", "Поставить ёлку"), ("купить", nil),
    ("хлеб", "Хлеб"), ("", nil), ("гараж", nil), ("сделать растяжку", "Растяжка"), ("купить сыр", nil),
    ("про ёлку", nil),
    ("молока", "Купить молоко"), ("ой", nil),
  ])
  func findsATaskByItsWords(words: String, text: String?) {
    let list = list()

    for text in ["Купить молоко", "Купить хлеб", "Хлеб", "Поставить ёлку", "Растяжка"] { list.add(text, on: nil) }

    #expect(list.open(named: words)?.text == text)
  }

  @Test func findsOnlyOpenTasks() throws {
    let list = list()
    try list.setDone(#require(list.add("milk", on: nil)), true)

    #expect(list.open(named: "milk") == nil)
  }

  // MARK: - Tools

  @Test func addsAndReads() async throws {
    let list = TodoList(container)
    let input: JSONValue = ["text": "Купить молоко", "day": "", "confirmation": "Записала"]
    let tool = AddTodoTool(list: list)
    let result = try await tool.run(input)

    #expect(tool.confirmation(of: input, result: result) == "Записала: Купить молоко.")
    #expect(try await AddTodoTool(list: list).run(["text": "Позвонить", "day": "2099-12-28"]) == "Added.")
    #expect(try await AddTodoTool(list: list).run(["text": "x", "day": "soon"]).hasPrefix("Error"))
    #expect(try await AddTodoTool(list: list).run(["text": " ", "day": ""]).hasPrefix("Error"))

    let text = try await ReadTodosTool(list: list).run([:])
    #expect(text.contains("today: nothing"))
    #expect(text.contains("later: \n- Позвонить (Monday 28 December)\n- Купить молоко"))
  }

  /// Asked for a task without hearing which one, the model wrote down one of its own.
  @Test(arguments: ["", "Уточнить задачу", "Новая задача", "Задача на сегодня", "Без названия", "New task", "task"])
  func neverMakesUpATask(text: String) async throws {
    let list = TodoList(container)
    let input: JSONValue = ["text": .string(text), "day": "2099-12-28", "confirmation": "Записала"]
    let tool = AddTodoTool(list: list)
    let result = try await tool.run(input)

    #expect(result.hasPrefix("Error") && result.contains("Nothing was added"))
    #expect(list.todos.isEmpty && tool.confirmation(of: input, result: result) == nil)
  }

  @Test(arguments: ["Уточнить задачу у Анны", "Новая лампа", "Задача по физике"])
  func keepsTasksWithSuchWords(text: String) async throws {
    let list = TodoList(container)
    #expect(try await AddTodoTool(list: list).run(["text": .string(text), "day": ""]) == "Added.")
    #expect(list.todos.map(\.text) == [text])
  }

  /// The model once added a task that it was asked to move.
  @Test func addingATaskAgainMovesIt() async throws {
    let list = TodoList(container)
    list.add("Растяжка", on: .now)
    let result = try await AddTodoTool(list: list).run(["text": "растяжка", "day": "2099-12-28"])

    #expect(!result.hasPrefix("Error") && list.todos.count == 1)
    #expect(list.todos(in: .later).map(\.text) == ["Растяжка"])
  }

  /// The model once said that it had moved a task it had not found.
  @Test func namesTheOpenTasksWhenNoneFits() async throws {
    let list = TodoList(container)
    list.add("Забрать посылку", on: nil)
    let result = try await ChangeTodoTool(list: list).run(["task": "про посылку", "new_text": "", "day": "later"])

    #expect(result.hasPrefix("Error") && result.contains("Nothing was changed") && result.contains("Забрать посылку"))
  }

  @Test(arguments: [
    ("Записала на завтра", nil), ("Записала на сегодня", "Записала на сегодня: x."), ("Записала", "Записала: x."),
  ])
  func neverConfirmsAnotherDay(words: String, said: String?) {
    let day = Date.now.formatted(.iso8601.year().month().day().dateSeparator(.dash))
    let utc = String(day.prefix(10))
    let input: JSONValue = ["text": "x", "day": .string(utc), "confirmation": .string(words)]
    let tool = AddTodoTool(list: TodoList(container)) { AlertText.date(utc) ?? .now }

    #expect(tool.confirmation(of: input, result: "Added.") == said)
  }

  @Test func saysTheCorrectedTask() {
    let tool = ChangeTodoTool(list: TodoList(container))
    let input: JSONValue = ["task": "вызвать", "new_text": "Выгулять собаку", "day": "", "confirmation": "Исправила"]
    #expect(tool.confirmation(of: input, result: "Changed.") == "Исправила: Выгулять собаку.")

    let moved: JSONValue = ["task": "собака", "new_text": "", "day": "later", "confirmation": "Перенесла"]
    #expect(tool.confirmation(of: moved, result: "Changed.") == "Перенесла.")
  }

  /// Asked to delete all tasks the model deleted one of two and said that it was done.
  @Test func deletesAndCompletesAWholeDay() async throws {
    let list = TodoList(container)
    for text in ["Купить молоко", "Позвонить"] { list.add(text, on: .now) }
    list.add("Полить цветы", on: nil)
    let today: JSONValue = ["tasks": [], "all_of": "today", "confirmation": "Удалила"]
    let result = try await DeleteTodoTool(list: list).run(today)

    #expect(result == "Deleted: Купить молоко, Позвонить" && list.todos.map(\.text) == ["Полить цветы"])
    #expect(DeleteTodoTool(list: list).confirmation(of: today, result: result) == "Удалила: Купить молоко, Позвонить.")

    let again = try await DeleteTodoTool(list: list).run(today)
    #expect(again.hasPrefix("Error") && DeleteTodoTool(list: list).confirmation(of: today, result: again) == nil)
    #expect(try await CompleteTodoTool(list: list).run(["all_of": "everything"]) == "Done: Полить цветы")
    #expect(try await DeleteTodoTool(list: list).run(["all_of": "done"]).hasPrefix("Error") && list.todos.count == 1)
  }

  @Test func onlyTheWholeListNeedsAYes() {
    let tool = DeleteTodoTool(list: TodoList(container))
    #expect(tool.risk(of: ["all_of": "everything"]) == .confirm)
    #expect(tool.risk(of: ["all_of": "today"]) == .act && tool.risk(of: ["tasks": ["молоко"]]) == .act)
  }

  @Test(arguments: [
    ("да", true), ("Да, удаляй", true), ("Удали их все, пожалуйста", true), ("Yes, delete them all", true),
    ("давай", true), ("нет", false), ("да нет", false), ("открой шторы", false), ("давай откроем шторы", false),
    ("удали задачу купить молоко", false), ("все", false), ("", false), ("не удаляй", false),
  ])
  func aYesToDeletingIsNothingElse(text: String, isYes: Bool) { #expect(Consent.isGivenToDelete(in: text) == isYes) }

  @Test(arguments: [
    ("нет", true), ("Не надо", true), ("Нет, не удаляй", true), ("No, don't", true), ("нет, удали молоко", false),
    ("да", false), ("", false), ("не выключай свет", false),
  ])
  func aNo(text: String, isNo: Bool) { #expect(Consent.isRefused(in: text) == isNo) }

  @Test func doesNothingWhenOneOfSeveralIsNotClear() async throws {
    let list = TodoList(container)
    for text in ["Купить молоко", "Позвонить"] { list.add(text, on: .now) }

    #expect(try await DeleteTodoTool(list: list).run(["tasks": ["молоко", "хлеб"]]).hasPrefix("Error"))
    #expect(try await DeleteTodoTool(list: list).run(["tasks": []]).hasPrefix("Error") && list.todos.count == 2)
    #expect(
      try await DeleteTodoTool(list: list).run(["tasks": ["молоко", "купить молоко"]]) == "Deleted: Купить молоко")
    #expect(list.hints == ["Позвонить"])
  }

  /// «Задача не указана» got into the list although nobody had said it.
  @Test func aTaskHasToBeSaid() async throws {
    let list = TodoList(container)
    let said = Said.words(in: [
      .init(role: .user, content: "молоко закончилось"), .init(role: .assistant, content: "Записать хлеб?"),
      .init(role: .user, content: "Да, и сделать задачу на завтра"),
    ])
    let results = try await Said.$words.withValue(said) {
      var results: [Bool] = []

      for text in ["Проверить отчёт", "Задача не указана", "Купить молока", "Купить хлеб"] {
        results.append(try await AddTodoTool(list: list).run(["text": .string(text), "day": ""]) == "Added.")
      }

      return results
    }

    #expect(results == [false, false, true, true])
  }

  @Test func changesCompletesAndDeletes() async throws {
    let list = TodoList(container)
    list.add("Купить молоко", on: .now)
    list.add("Позвонить", on: nil)

    #expect(
      try await ChangeTodoTool(list: list).run(["task": "молоко", "new_text": "Купить сыр", "day": "later"])
        == "Changed.")
    #expect(list.todos(in: .later).map(\.text) == ["Купить сыр", "Позвонить"])
    #expect(
      try await ChangeTodoTool(list: list).run(["task": "сыр", "new_text": "", "day": "2099-12-28"]) == "Changed.")
    #expect(list.open(named: "сыр")?.day != nil)
    #expect(try await ChangeTodoTool(list: list).run(["task": "сыр", "new_text": "", "day": "?"]).hasPrefix("Error"))
    #expect(try await ChangeTodoTool(list: list).run(["task": "хлеб"]).hasPrefix("Error"))

    #expect(try await CompleteTodoTool(list: list).run(["tasks": ["сыр"]]) == "Done: Купить сыр")
    #expect(try await CompleteTodoTool(list: list).run(["tasks": ["сыр"]]).hasPrefix("Error"))
    #expect(list.todos(in: .done).count == 1)

    let input: JSONValue = ["tasks": ["Позвонить"], "confirmation": "Убрала"]
    let result = try await DeleteTodoTool(list: list).run(input)
    #expect(result == "Deleted: Позвонить")
    #expect(DeleteTodoTool(list: list).confirmation(of: input, result: result) == "Убрала: Позвонить.")
    #expect(try await DeleteTodoTool(list: list).run(input).hasPrefix("Error"))
    #expect(list.todos(in: .later).isEmpty)
  }
}
