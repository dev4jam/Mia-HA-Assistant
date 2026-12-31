import Foundation

extension PomodoroStore {
  /// Does what was asked and returns what to say about it.
  func perform(_ command: PomodoroCommand, _ language: ConversationLanguage) -> String {
    let speech = Strings.Speech(language)

    if case .start(let text) = command {
      switch current {
      case nil:
        begin(text)

        return speech.pomodoroStarted
      case let running? where running.pause != nil: return perform(.resume, language)
      default: return speech.pomodoroAlready + " " + perform(.status, language)
      }
    }

    guard let running = current else { return speech.pomodoroNone }

    switch command {
    case .start, .status: return status(speech)
    case .restart:
      begin(running.text)

      return speech.pomodoroStarted
    case .stop: return speech.pomodoroStopped(stop())
    case .pause:
      hold()

      return speech.pomodoroHeld
    case .resume:
      goOn()

      return speech.pomodoroGoesOn + " " + status(speech)
    case .skip: return skip().map(speech.pomodoro) ?? speech.pomodoroNone
    }
  }

  private func status(_ speech: Strings.Speech) -> String {
    guard let current else { return speech.pomodoroNone }

    return [
      current.pause == nil ? nil : speech.pomodoroPause + ".", speech.pomodoroPart(index),
      speech.timeLeft(left()),
    ]
    .compactMap(\.self).joined(separator: " ")
  }
}

nonisolated extension Strings.Speech {
  /// Said at every change.
  func pomodoro(_ event: Pomodoro.Event) -> String {
    switch event {
    case .part(let index):
      let part = Pomodoro.parts[index]

      return switch part.kind {
      case .work: pomodoroToWork(Pomodoro.round(index))
      case .rest: pomodoroRest(part.length)
      case .longRest: pomodoroLongRest(part.length)
      }
    case .over(let worked): return pomodoroOver(worked)
    }
  }

  /// As a sentence, for an answer.
  func pomodoroPart(_ index: Int) -> String {
    switch Pomodoro.parts[index].kind {
    case .work: pomodoroWork(Pomodoro.round(index))
    case .rest: pomodoroBreak + "."
    case .longRest: pomodoroLongBreak + "."
    }
  }

  /// Short, for the screen.
  func pomodoroLabel(_ pomodoro: Pomodoro, _ index: Int) -> String {
    let part =
      switch Pomodoro.parts[index].kind {
      case .work: pomodoroRound(Pomodoro.round(index))
      case .rest: pomodoroBreak
      case .longRest: pomodoroLongBreak
      }

    return pomodoro.pause == nil ? part : "\(part) · \(pomodoroPause)"
  }
}

/// For everything `PomodoroCommand` does not understand by the words alone.
nonisolated struct PomodoroTool: MiaTool {
  let store: PomodoroStore

  let name = "pomodoro"
  let summary = """
    The pomodoro technique: 25 minutes of work, 5 minutes of rest, four times, the last rest is 15 minutes. It goes on \
    by itself with a sound at every change. These lengths are fixed: for another length offer set_timer. The state is \
    under TIMERS AND REMINDERS.
    """
  let parameters: JSONValue = [
    "type": "object",
    "properties": [
      "action": [
        "type": "string", "enum": ["start", "stop", "pause", "resume", "skip", "restart"],
        "description": "skip goes to the next part: from work to the break or from the break to work",
      ],
      "task": ["type": "string", "description": "Only for start: what user works on, one to four words, or empty"],
    ],
    "required": ["action", "task"], "additionalProperties": false,
  ]

  func risk(of input: JSONValue) -> ToolRisk { .act }

  func run(_ input: JSONValue) async throws -> String {
    let command: PomodoroCommand? =
      switch input["action"]?.string {
      case "start": .start(input["task"]?.string ?? "")
      case "stop": .stop
      case "pause": .pause
      case "resume": .resume
      case "skip": .skip
      case "restart": .restart
      default: nil
      }

    guard let command else { return "Error: there is no such action." }

    return await store.perform(command, ConversationLanguage.current ?? .english)
  }

  /// The store has already put it into words.
  func confirmation(of input: JSONValue, result: String) -> String? { result.hasPrefix("Error") ? nil : result }
}
