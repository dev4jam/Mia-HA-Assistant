import Foundation

/// Answers on the phone what the phone can do by itself, and tells which model should get the rest.
final class LocalBrain {
  enum Outcome: Equatable {
    /// Clear in every word.
    case calls([ToolCall])
    case say(String)
    /// The fast model is quicker at looking things up.
    case lookup
    /// A question, or a request with more in it than the phone understands.
    case hard
    /// The phone has no model of its own.
    case unknown
  }

  // MARK: - Properties

  private let sorter: any LocalSorting
  private let home: HomeService
  private let todos: TodoList
  private let alerts: AlertStore
  private let pomodoro: PomodoroStore?
  private let now: () -> Date

  /// Nobody wants to hear more at once.
  private static let longestList = 12

  // MARK: - Interface

  init(
    sorter: any LocalSorting, home: HomeService, todos: TodoList, alerts: AlertStore,
    pomodoro: PomodoroStore? = nil, now: @escaping () -> Date = { .now }
  ) {
    self.sorter = sorter
    self.home = home
    self.todos = todos
    self.alerts = alerts
    self.pomodoro = pomodoro
    self.now = now
  }

  func prepare() async { await sorter.prepare() }

  /// Commands of the pomodoro need no model at all. Returns what to say.
  func runPomodoro(_ text: String, _ language: ConversationLanguage) -> String? {
    guard let pomodoro,
      let command = PomodoroCommand(
        text, isRunning: pomodoro.current != nil, hasTimers: alerts.alerts.contains(where: \.isTimer))
    else { return nil }

    Trace.note("local", "pomodoro: \(command)")

    return pomodoro.perform(command, language)
  }

  func understand(_ text: String, _ language: ConversationLanguage) async -> Outcome {
    let isQuestion = !LocalRequest.mayBeDone(text)

    guard let steps = await sorter.sort(text, isQuestion: isQuestion), !steps.isEmpty else { return .unknown }

    let sorted = steps.map { "\($0.kind.rawValue): \($0.what) @ \($0.when)" }.joined(separator: "; ")
    let outcome = outcome(text, steps, language)
    Trace.note("local", "\(sorted) = \(outcome)")

    return outcome
  }

  // MARK: - Private

  private func outcome(_ text: String, _ steps: [LocalStep], _ language: ConversationLanguage) -> Outcome {
    if steps.allSatisfy({ $0.kind == .lookup }) { return .lookup }

    let time = now()
    let timers = alerts.alerts.filter(\.isTimer).map { (number: $0.number, left: $0.date.timeIntervalSince(time)) }
    let lists = LocalRequest.Lists(
      tasks: todos.todos.filter { $0.done == nil }.map(\.text),
      reminders: alerts.reminders.map { (number: $0.number, text: $0.text) }, timers: timers)
    let request = LocalRequest(text, steps: steps, lists: lists, language: language, now: time)
    let speech = Strings.Speech(language)

    switch request.result({ home.command($0, $1, language) }) {
    case .calls(let calls): return .calls(calls)
    case .readTimer(let left): return .say(speech.timeLeft(left))
    case .noTimers: return .say(speech.noTimers)
    case .readTasks(let day):
      let sections: [TodoSection] = day.map { [$0 == 0 ? .today : .tomorrow] } ?? [.today, .tomorrow, .later]
      let found = sections.map { ($0, todos.todos(in: $0).map(\.text)) }

      guard found.reduce(0, { $0 + $1.1.count }) <= Self.longestList else { return .hard }

      return .say(speech.tasks(found))
    case nil: return .hard
    }
  }
}

/// Short phrases for the time until a big model answers. The same one does not come again soon.
final class Fillers {
  private var recent: [String] = []

  func next(isLookup: Bool, _ language: ConversationLanguage) -> String {
    let speech = Strings.Speech(language)
    let all = isLookup ? speech.lookupFillers : speech.thinkingFillers
    let phrase = all.filter { !recent.contains($0) }.randomElement() ?? all[0]
    recent = (recent + [phrase]).suffix(5)

    return phrase
  }
}
