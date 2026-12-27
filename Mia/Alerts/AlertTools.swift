import Foundation

/// The running timers and the coming reminders are also in the instructions, with the numbers the tools need.
nonisolated enum AlertTools {
  static let confirmation = SpokenConfirmation.schema(
    """
    What to say when this has worked: two to six words in the language of the conversation, numbers as words, with the \
    time: «Поставила на десять минут», «Напомню завтра в девять», «Напомню через два часа». Leave it empty only when user also asked a question.
    """)

  /// The model writes the words together with the day, and sometimes they do not agree. Then there is no confirmation,
  /// and the model answers with the result in front of it.
  static func text(_ input: JSONValue, _ result: String, day: Date?, now: Date) -> String? {
    guard let text = text(input, result) else { return nil }

    let words = Set(text.lowercased().split { !$0.isLetter })
    let calendar = Calendar.current
    let distance = day.flatMap {
      calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: $0)).day
    }
    let isAfterTomorrow = words.contains("послезавтра") || words.isSuperset(of: ["after", "tomorrow"])
    let said =
      isAfterTomorrow
      ? 2
      : !words.isDisjoint(with: ["завтра", "tomorrow"])
        ? 1 : !words.isDisjoint(with: ["сегодня", "today", "tonight"]) ? 0 : nil

    return said == nil || said == distance ? text : nil
  }

  static func text(_ input: JSONValue, _ result: String) -> String? {
    result.hasPrefix("Error") ? nil : SpokenConfirmation.text(input, maxWords: 12, maxLength: 90)
  }
}

/// The same list is in the instructions, but asked about their reminders the fast model liked to set one again.
nonisolated struct ReadAlertsTool: MiaTool {
  let store: AlertStore

  let name = "get_timers_and_reminders"
  let summary = """
    For questions: which reminders or timers user has, when something is due, how long a timer still runs. Say them as \
    a sentence, not as a list.
    """
  let parameters: JSONValue = ["type": "object", "properties": [:], "additionalProperties": false]

  func risk(of input: JSONValue) -> ToolRisk { .read }

  func run(_ input: JSONValue) async throws -> String { await list() }

  @MainActor private func list() -> String {
    let past = store.past.map { "not ticked off | reminder | \($0.text) | \(AlertText.time($0.date, .current))" }
    let lines = ([store.text()] + past).filter { !$0.isEmpty }

    return lines.isEmpty ? "No timers and no reminders." : lines.joined(separator: "\n")
  }
}

nonisolated struct SetTimerTool: MiaTool {
  let store: AlertStore

  let name = "set_timer"
  let summary = """
    Starts a timer. Several can run at once: call it once for each. Mia rings and says the label when the time is over. \
    Use it also for "five more minutes" after a timer has just ended.
    """
  let parameters: JSONValue = [
    "type": "object",
    "properties": [
      "seconds": ["type": "integer"],
      "label": [
        "type": "string",
        "description": """
        What it is for, one to three words: «макароны». Without a purpose its length in words: «десять минут».
        """,
      ],
      "confirmation": AlertTools.confirmation,
    ],
    "required": ["seconds", "label", "confirmation"], "additionalProperties": false,
  ]
  static let longest: Double = 86_400

  func risk(of input: JSONValue) -> ToolRisk { .act }

  func run(_ input: JSONValue) async throws -> String {
    guard let seconds = input["seconds"]?.number, seconds >= 1, seconds <= Self.longest else {
      return "Error: a timer runs from one second to 24 hours. For later use set_reminder."
    }

    let alert = await store.addTimer(seconds, text: input["label"]?.string ?? "")

    return "Timer \(alert.number) is running."
  }

  func confirmation(of input: JSONValue, result: String) -> String? { AlertTools.text(input, result) }
}

nonisolated struct ChangeTimerTool: MiaTool {
  let store: AlertStore

  let name = "change_timer"
  let summary = "Makes a running timer longer or shorter. The numbers and the time left are under TIMERS AND REMINDERS."
  let parameters: JSONValue = [
    "type": "object",
    "properties": [
      "number": ["type": "integer"],
      "seconds_left": ["type": "integer", "description": "How long it runs from now on"],
      "confirmation": AlertTools.confirmation,
    ],
    "required": ["number", "seconds_left", "confirmation"], "additionalProperties": false,
  ]

  func risk(of input: JSONValue) -> ToolRisk { .act }

  func run(_ input: JSONValue) async throws -> String {
    guard let seconds = input["seconds_left"]?.number, seconds >= 1, seconds <= SetTimerTool.longest else {
      return "Error: a timer runs from one second to 24 hours."
    }

    guard let number = input["number"]?.number, await store.change(Int(number), left: seconds) != nil else {
      return "Error: no timer with this number is running."
    }

    return "Changed."
  }

  func confirmation(of input: JSONValue, result: String) -> String? { AlertTools.text(input, result) }
}

nonisolated struct SetReminderTool: MiaTool {
  let store: AlertStore
  var now: @Sendable () -> Date = { .now }

  let name = "set_reminder"
  let summary = """
    Sets a new reminder at a date and time, only when user asks to be reminded of something. A question about \
    reminders is for get_timers_and_reminders. For cooking and other short \
    times use set_timer. For things to do on a day without being reminded use add_task. It can come back: every day, on \
    the 13th of every month, on the last day of every month. To change one, cancel it and set it anew.
    """
  let parameters: JSONValue = [
    "type": "object",
    "properties": [
      "text": ["type": "string", "description": "What to do, short, as in a list: «Позвонить в банк»"],
      "time": [
        "type": "string",
        "description": """
        Local time as 2026-01-31T18:30. When user names only a day, use 09:00, or the next full hour if that has \
        passed, and say the time in the confirmation. With repeat it is the first time.
        """,
      ],
      "repeat": [
        "type": "string", "enum": .array(Repeat.Rule.allCases.map { .string($0.rawValue) }),
        "description": """
        Only when user wants it again and again. weekly, every_two_weeks, monthly and yearly take the day of time. Then \
        say in the confirmation how it repeats: «Напомню тринадцатого числа каждого месяца в девять».
        """,
      ],
      "confirmation": AlertTools.confirmation,
    ],
    "required": ["text", "time", "confirmation"], "additionalProperties": false,
  ]

  func risk(of input: JSONValue) -> ToolRisk { .act }

  func run(_ input: JSONValue) async throws -> String {
    let text = (input["text"]?.string ?? "").trimmingCharacters(in: .whitespacesAndNewlines)

    guard !text.isEmpty, let date = input["time"]?.string.flatMap({ AlertText.date($0) }) else {
      return "Error: the text or the time is not clear."
    }

    guard !OpenRequest.isPlaceholder(text), Said.supports(text) else {
      return TodoText.missing("what the reminder is for")
    }

    let word = input["repeat"]?.string ?? ""
    let rule = Repeat.Rule(rawValue: word)

    guard word.isEmpty || rule != nil else { return "Error: it cannot repeat like this." }

    guard date > now() || rule != nil else { return "Error: this time has passed." }

    let alert = await store.addReminder(text, at: date, every: rule)

    return "Reminder \(alert.number) is set for \(AlertText.time(alert.date, .current))"
      + (rule.map { ", repeats \($0.rawValue)." } ?? ".")
  }

  func confirmation(of input: JSONValue, result: String) -> String? {
    AlertTools.text(input, result, day: input["time"]?.string.flatMap { AlertText.date($0) }, now: now())
  }
}

nonisolated struct CancelAlertTool: MiaTool {
  let store: AlertStore

  let name = "cancel_timer_or_reminder"
  let summary = "Cancels timers or reminders by their numbers from TIMERS AND REMINDERS."
  let parameters: JSONValue = [
    "type": "object",
    "properties": [
      "numbers": ["type": "array", "items": ["type": "integer"]], "confirmation": AlertTools.confirmation,
    ],
    "required": ["numbers", "confirmation"], "additionalProperties": false,
  ]

  func risk(of input: JSONValue) -> ToolRisk { .act }

  func run(_ input: JSONValue) async throws -> String {
    let numbers = input["numbers"]?.array?.compactMap { $0.number.map { Int($0) } } ?? []

    guard await !store.cancel(numbers).isEmpty else { return "Error: there is nothing with these numbers." }

    return "Cancelled."
  }

  func confirmation(of input: JSONValue, result: String) -> String? { AlertTools.text(input, result) }
}
