import Foundation

nonisolated enum TodoText {
  static let confirmation = SpokenConfirmation.schema(
    """
    What to say when this has worked: two to six words in the language of the conversation: «Записала на сегодня», \
    «Отметила», «Удалила». The app itself adds which task it was. Leave it empty only when user also asked a question.
    """)
  /// With the task as it stands in the list, so that a word heard wrongly is noticed at once.
  static func said(_ words: String, with text: JSONValue?) -> String {
    let task = (text?.string ?? "").trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))

    return task.isEmpty || words.lowercased().contains(task.lowercased()) ? words : "\(words.dropLast()): \(task)."
  }

  /// For a tool that was called without what it needs.
  static func missing(_ what: String) -> String {
    "Error: Nothing was added: user has not said \(what) yet. Do not make it up, ask for it in one short question. "
      + "If user has said it, use the same words."
  }

  static let words: JSONValue = [
    "type": "string", "description": "The task in the words of the list, or enough of them to tell it from the others",
  ]

  /// An empty day means later. `nil` when it cannot be read.
  static func day(_ value: JSONValue?) -> Date?? {
    let text = value?.string ?? ""

    if text.isEmpty { return .some(nil) }

    return AlertText.date(text).map(Optional.some)
  }

  /// With the list, so that the model can try again at once and does not take the failure for a success.
  @MainActor static func unclear(_ list: TodoList) -> String {
    let open = list.todos.filter { $0.done == nil }.map { "\n- \($0.text)" }.joined()

    return "Error: Nothing was changed: no open task fits these words, or several do. Use the exact words of one of "
      + "these, or ask user which one is meant:" + (open.isEmpty ? " the list is empty" : open)
  }

  @MainActor static func list(_ list: TodoList) -> String {
    TodoSection.allCases
      .map { section in
        let lines = list.todos(in: section).prefix(section == .done ? latest : .max).map { todo in
          let day = (section == .later ? todo.day : todo.done).map { " (\(date($0)))" } ?? ""

          return "\n- \(todo.text)\(day)"
        }

        return "\(section == .done ? "done, the latest first" : "not done yet, \(section.rawValue)"): "
          + (lines.isEmpty ? "nothing" : lines.joined())
      }
      .joined(separator: "\n")
  }

  /// The list of what is done only grows.
  private static let latest = 20

  private static func date(_ day: Date) -> String {
    day.formatted(Date.FormatStyle(locale: Locale(identifier: "en_GB")).weekday(.wide).day().month(.wide))
  }
}

nonisolated struct ReadTodosTool: MiaTool {
  let list: TodoList

  let name = "get_tasks"
  let summary = """
    The to-do list of user: open tasks for today, tomorrow and later, and what was done lately. Say them as a sentence, \
    not as a list.
    """
  let parameters: JSONValue = ["type": "object", "properties": [:], "additionalProperties": false]

  func risk(of input: JSONValue) -> ToolRisk { .read }

  func run(_ input: JSONValue) async throws -> String { await TodoText.list(list) }
}

nonisolated struct AddTodoTool: MiaTool {
  let list: TodoList
  var now: @Sendable () -> Date = { .now }

  let name = "add_task"
  let summary = """
    Adds a task to the to-do list of user, for a day or for later. Use it when user says what has to be done or bought: \
    "today I need to", "write down". When user has not said what the task is, do not call it, ask. Several tasks are several calls, all together. A task that is in the list already is moved or changed \
    with change_task, and so is one that user corrects right after it was added («не купить, а продать»). To be reminded at a time is set_reminder.
    """
  let parameters: JSONValue = [
    "type": "object",
    "properties": [
      "text": ["type": "string", "description": "What user said has to be done, short, as in a list: «Купить молоко»"],
      "day": [
        "type": "string", "description": "As 2026-01-31. Empty when user names no day and means some time later.",
      ],
      "confirmation": TodoText.confirmation,
    ],
    "required": ["text", "day", "confirmation"], "additionalProperties": false,
  ]

  func risk(of input: JSONValue) -> ToolRisk { .act }

  func run(_ input: JSONValue) async throws -> String { await add(input) }

  @MainActor private func add(_ input: JSONValue) -> String {
    let text = input["text"]?.string ?? ""

    guard !OpenRequest.isPlaceholder(text), Said.supports(text) else { return TodoText.missing("what the task is") }

    guard let day = TodoText.day(input["day"]) else { return "Error: the day is not clear." }

    // The model may add what it was asked to move. The same task twice is never wanted.
    if let todo = list.open(exactly: text) {
      list.change(todo, text: "", day: day)

      return "It was in the list already and is planned for this day now."
    }

    return list.add(text, on: day) == nil ? "Error: the text is empty." : "Added."
  }

  func confirmation(of input: JSONValue, result: String) -> String? {
    AlertTools.text(input, result, day: TodoText.day(input["day"]) ?? nil, now: now())
      .map { TodoText.said($0, with: input["text"]) }
  }
}

nonisolated struct ChangeTodoTool: MiaTool {
  let list: TodoList
  var now: @Sendable () -> Date = { .now }

  let name = "change_task"
  let summary = """
    Moves an open task of the to-do list to another day («перенеси на завтра») or gives it another text.
    """
  let parameters: JSONValue = [
    "type": "object",
    "properties": [
      "task": TodoText.words,
      "new_text": ["type": "string", "description": "Empty when the text stays"],
      "day": ["type": "string", "description": "As 2026-01-31, \"later\" for no day, empty when the day stays"],
      "confirmation": TodoText.confirmation,
    ],
    "required": ["task", "new_text", "day", "confirmation"], "additionalProperties": false,
  ]

  func risk(of input: JSONValue) -> ToolRisk { .act }

  func run(_ input: JSONValue) async throws -> String { await change(input) }

  @MainActor private func change(_ input: JSONValue) -> String {
    guard let todo = list.open(named: input["task"]?.string ?? "") else { return TodoText.unclear(list) }

    let wanted = input["day"]?.string ?? ""
    var day = todo.day

    if wanted == "later" {
      day = nil
    } else if !wanted.isEmpty {
      guard let date = AlertText.date(wanted) else { return "Error: the day is not clear." }

      day = date
    }

    list.change(todo, text: input["new_text"]?.string ?? "", day: day)

    return "Changed."
  }

  func confirmation(of input: JSONValue, result: String) -> String? {
    // An empty day means that it stays, so there is nothing to compare with.
    let day = AlertText.date(input["day"]?.string ?? "")
    let words = day.map { AlertTools.text(input, result, day: $0, now: now()) } ?? AlertTools.text(input, result)

    return words.map { TodoText.said($0, with: input["new_text"]) }
  }
}

/// The tasks a tool is meant for: some by their words, or all of a day.
nonisolated enum TodoChoice {
  static let parameters: [String: JSONValue] = [
    "tasks": [
      "type": "array", "items": TodoText.words, "description": "Every task that is meant. Empty with all_of.",
    ],
    "all_of": [
      "type": "string", "enum": ["", "today", "tomorrow", "later", "everything"],
      "description":
        "For all open tasks of a day or of the whole list: «удали все задачи на сегодня». Otherwise empty.",
    ],
  ]

  /// `nil` when one of them is not clear. Then nothing should be done at all.
  @MainActor static func todos(_ input: JSONValue, in list: TodoList) -> [Todo]? {
    switch input["all_of"]?.string ?? "" {
    case "":
      let words = input["tasks"]?.array?.compactMap(\.string) ?? []
      let found = words.compactMap { list.open(named: $0) }

      guard !words.isEmpty, found.count == words.count else { return nil }

      return found.reduce(into: []) { todos, todo in
        if !todos.contains(where: { $0.id == todo.id }) { todos.append(todo) }
      }
    case "everything": return list.todos.filter { $0.done == nil }
    case let day:
      guard let section = TodoSection(rawValue: day), section != .done else { return nil }

      return list.todos(in: section)
    }
  }

  static let nothing = "Error: Nothing was changed: there are no open tasks for this."

  /// What was really done, taken from the result and not from the model.
  static func said(_ input: JSONValue, _ result: String) -> String? {
    AlertTools.text(input, result).map {
      TodoText.said($0, with: .string(String(result.drop { $0 != ":" }.dropFirst())))
    }
  }
}

nonisolated struct CompleteTodoTool: MiaTool {
  let list: TodoList

  let name = "complete_tasks"
  let summary = """
    Ticks off tasks that user says are done: «готово», «я выслал». Never when user wants them deleted: that is \
    delete_tasks.
    """
  let parameters: JSONValue = [
    "type": "object",
    "properties": .object(TodoChoice.parameters.merging(["confirmation": TodoText.confirmation]) { $1 }),
    "required": ["tasks", "all_of", "confirmation"], "additionalProperties": false,
  ]

  func risk(of input: JSONValue) -> ToolRisk { .act }

  func run(_ input: JSONValue) async throws -> String { await complete(input) }

  @MainActor private func complete(_ input: JSONValue) -> String {
    guard let todos = TodoChoice.todos(input, in: list) else { return TodoText.unclear(list) }

    guard !todos.isEmpty else { return TodoChoice.nothing }

    for todo in todos { list.setDone(todo, true) }

    return "Done: " + todos.map(\.text).joined(separator: ", ")
  }

  func confirmation(of input: JSONValue, result: String) -> String? { TodoChoice.said(input, result) }
}

nonisolated struct DeleteTodoTool: MiaTool {
  let list: TodoList

  let name = "delete_tasks"
  let summary = """
    Takes open tasks off the to-do list without doing them: «удали», «убери», «очисти список». The recognition may write \
    «удалили» or «удалил» for «удали», this is meant too.
    """
  let parameters: JSONValue = [
    "type": "object",
    "properties": .object(TodoChoice.parameters.merging(["confirmation": TodoText.confirmation]) { $1 }),
    "required": ["tasks", "all_of", "confirmation"], "additionalProperties": false,
  ]

  /// The whole list at once cannot be brought back, and one misheard word would be enough.
  func risk(of input: JSONValue) -> ToolRisk { Self.isEverything(input) ? .confirm : .act }

  func question(of input: JSONValue) -> String? {
    let speech = Strings.Speech(ConversationLanguage.current ?? .of(input["confirmation"]?.string ?? "") ?? .english)
    let count = list.todos.count { $0.done == nil }

    return count == 0 ? speech.noTasks : speech.deleteAll(count)
  }

  func isYes(_ text: String) -> Bool { Consent.isGivenToDelete(in: text) }

  func run(_ input: JSONValue) async throws -> String { await delete(input) }

  @MainActor private func delete(_ input: JSONValue) -> String {
    guard let todos = TodoChoice.todos(input, in: list) else { return TodoText.unclear(list) }

    guard !todos.isEmpty else { return TodoChoice.nothing }

    let texts = todos.map(\.text)

    for todo in todos { list.delete(todo) }

    return "Deleted: " + texts.joined(separator: ", ")
  }

  /// Nobody wants to hear the whole list again.
  func confirmation(of input: JSONValue, result: String) -> String? {
    Self.isEverything(input) ? AlertTools.text(input, result) : TodoChoice.said(input, result)
  }

  private static func isEverything(_ input: JSONValue) -> Bool { input["all_of"]?.string == "everything" }
}
