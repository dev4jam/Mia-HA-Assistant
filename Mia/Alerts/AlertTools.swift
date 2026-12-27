import Foundation

/// The running timers and the coming reminders are in the instructions, so no tool is needed to read them.
nonisolated enum AlertTools {
  static let confirmation = SpokenConfirmation.schema(
    """
    What to say when this has worked: two to six words in the language of the conversation, numbers as words, with the \
    time: «Поставила на десять минут», «Напомню завтра в девять». Leave it empty only when user also asked a question.
    """)

  static func text(_ input: JSONValue, _ result: String) -> String? {
    result.hasPrefix("Error") ? nil : SpokenConfirmation.text(input, maxWords: 12, maxLength: 90)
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
    Reminds user of something at a date and time. Use it when user asks to be reminded. For cooking and other short \
    times use set_timer. For things to do on a day without being reminded use add_task, when there is such a tool.
    """
  let parameters: JSONValue = [
    "type": "object",
    "properties": [
      "text": ["type": "string", "description": "What to do, short, as in a list: «Позвонить в банк»"],
      "time": [
        "type": "string",
        "description": """
        Local time as 2026-01-31T18:30. When user names only a day, use 09:00, or the next full hour if that has \
        passed, and say the time in the confirmation.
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

    guard date > now() else { return "Error: this time has passed." }

    let alert = await store.addReminder(text, at: date)

    return "Reminder \(alert.number) is set for \(AlertText.time(date, .current))."
  }

  func confirmation(of input: JSONValue, result: String) -> String? { AlertTools.text(input, result) }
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
