import Foundation

nonisolated enum TaskText {
  static let confirmation = SpokenConfirmation.schema(
    """
    What to say when this has worked: two to six words in the language of the conversation: «Записала на сегодня», \
    «Отметила». Leave it empty only when user also asked a question.
    """)

  static func problem(_ error: any Error) -> String {
    switch error as? TaskError {
    case .notSet: "Error: the task list is not connected. User can do it in Settings, Tasks."
    case .badToken: "Error: GitHub did not accept the token of the task list, or it may not write."
    case .notFound: "Error: the file with the task list is not there."
    default: "Error: the task list does not answer right now. Nothing was changed."
    }
  }
}

nonisolated struct ReadTasksTool: MiaTool {
  let list: TaskList

  let name = "get_tasks"
  let summary =
    "The to-do list of user: open tasks for today, tomorrow and later. Say them as a sentence, not as a list."
  let parameters: JSONValue = ["type": "object", "properties": [:], "additionalProperties": false]

  func risk(of input: JSONValue) -> ToolRisk { .read }

  func run(_ input: JSONValue) async throws -> String {
    do {
      let tasks = try await list.read()

      return [TaskFile.Section.today, .tomorrow, .later]
        .map { section in
          let open = tasks.open(section)

          return "\(section.rawValue): " + (open.isEmpty ? "nothing" : open.map { "\n- \($0)" }.joined())
        }
        .joined(separator: "\n")
    } catch {
      return TaskText.problem(error)
    }
  }
}

nonisolated struct AddTaskTool: MiaTool {
  let list: TaskList
  /// Those the user already has, so that a new task fits in.
  let categories: [String]

  let name = "add_task"
  let summary = """
    Adds a task to the to-do list of user, for a day or for later. Use it when user says what has to be done: "today I \
    need to", "write down". Several tasks are several calls, all together. To be reminded at a time is set_reminder.
    """

  var parameters: JSONValue {
    let known = categories.isEmpty ? "" : " User has: \(categories.joined(separator: ", "))."

    return [
      "type": "object",
      "properties": [
        "text": ["type": "string", "description": "Short, as in a list: «Купить молоко»"],
        "category": [
          "type": "string", "description": .string("Only when one of user's own fits, else empty.\(known)"),
        ],
        "day": [
          "type": "string", "description": "As 2026-01-31. Empty when user names no day and means some time later.",
        ],
        "confirmation": TaskText.confirmation,
      ],
      "required": ["text", "category", "day", "confirmation"], "additionalProperties": false,
    ]
  }

  func risk(of input: JSONValue) -> ToolRisk { .act }

  func run(_ input: JSONValue) async throws -> String {
    let words = (input["text"]?.string ?? "").split(whereSeparator: \.isWhitespace).joined(separator: " ")
    let category = (input["category"]?.string ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    let day = input["day"]?.string ?? ""
    let date = AlertText.date(day)

    guard !words.isEmpty, day.isEmpty || date != nil else { return "Error: the text or the day is not clear." }

    // The model may only use a category that is there.
    let task = categories.contains(category) ? "\(category): \(words)" : words

    do {
      guard let heading = try await list.change("tasks: added by voice", { $0.add(task, on: date, now: .now) }) else {
        return "Error: the list has no heading for this task."
      }

      return "Added under \(heading)."
    } catch {
      return TaskText.problem(error)
    }
  }

  func confirmation(of input: JSONValue, result: String) -> String? { AlertTools.text(input, result) }
}

nonisolated struct CompleteTaskTool: MiaTool {
  let list: TaskList

  let name = "complete_task"
  let summary = "Ticks off a task that user has done. Read the list with get_tasks first and give the exact text."
  let parameters: JSONValue = [
    "type": "object", "properties": ["text": ["type": "string"], "confirmation": TaskText.confirmation],
    "required": ["text", "confirmation"], "additionalProperties": false,
  ]

  func risk(of input: JSONValue) -> ToolRisk { .act }

  func run(_ input: JSONValue) async throws -> String {
    do {
      guard let done = try await list.change("tasks: done by voice", { $0.complete(input["text"]?.string ?? "") })
      else { return "Error: there is no such open task, or several are similar." }

      return "Done: \(done)"
    } catch {
      return TaskText.problem(error)
    }
  }

  func confirmation(of input: JSONValue, result: String) -> String? { AlertTools.text(input, result) }
}
