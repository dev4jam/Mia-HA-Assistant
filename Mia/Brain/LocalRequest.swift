import Foundation

/// Turns what the small model of the phone has understood into calls of tools, or into nothing.
///
/// The model only proposes. Every word of the request has to be accounted for: it names the thing, the time or the
/// command, or it carries nothing. A word that is left over, like the «не» in «не выключай свет», means that the request
/// is more than the model has seen, and then a big model gets it.
nonisolated struct LocalRequest {
  /// What the steps need to know about the lists of user and the home.
  struct Lists: Sendable {
    var tasks: [String] = []
    /// Number and text.
    var reminders: [(number: Int, text: String)] = []
    var timers: [(number: Int, left: Double)] = []
  }

  enum Result: Equatable, Sendable {
    /// All of them belong to the request, in this order.
    case calls([ToolCall])
    /// An answer that is known already.
    case readTasks(day: Int?)
    case readTimer(left: Double)
    case noTimers
  }

  typealias Command = (HomeCommand.Action, [String]) -> ToolCall?

  // MARK: - Properties

  private let text: String
  private let words: [String]
  private let ranges: [Range<String.Index>]
  private let steps: [LocalStep]
  private let lists: Lists
  private let language: ConversationLanguage
  private let now: Date
  private let calendar: Calendar

  // MARK: - Interface

  init(
    _ text: String, steps: [LocalStep], lists: Lists = Lists(), language: ConversationLanguage, now: Date,
    calendar: Calendar = .current
  ) {
    self.text = text
    ranges = text.split { !$0.isLetter && !$0.isNumber }.map { $0.startIndex..<$0.endIndex }
    words = ranges.map { text[$0].lowercased().replacing("ё", with: "е") }
    let words = Set(words)
    self.steps = steps.map { LocalStep(kind: Self.corrected($0.kind, words), what: $0.what, when: $0.when) }
    self.lists = lists
    self.language = language
    self.now = now
    self.calendar = calendar
  }

  /// Without one of the words of a command nothing can come out of `result`, whatever the model says.
  static func mayBeDone(_ text: String) -> Bool {
    split(text).contains { word in
      HomeCommand.action(word) != nil || vocabulary.values.contains { $0.signals.contains(word) }
    }
  }

  /// `nil` when anything is not clear. `command` finds the device at home.
  func result(_ command: Command) -> Result? {
    guard let kind = steps.first?.kind, words.count <= 40 else { return nil }

    if steps.allSatisfy({ Self.actions[$0.kind] != nil }) { return home(command) }

    guard steps.allSatisfy({ $0.kind == kind }), let vocabulary = Self.vocabulary[kind],
      words.contains(where: vocabulary.signals.contains)
    else { return nil }

    switch kind {
    case .addTask: return add(vocabulary)
    case .finishTask, .deleteTask: return choose(kind, vocabulary)
    case .moveTask: return move(vocabulary)
    case .readTasks: return readTasks(vocabulary)
    case .setTimer: return setTimer(vocabulary)
    case .cancelTimer: return cancelTimer(vocabulary)
    case .readTimers: return readTimers(vocabulary)
    case .setReminder: return setReminder(vocabulary)
    case .cancelReminder: return cancelReminder(vocabulary)
    default: return nil
    }
  }

  // MARK: - Words

  /// The model takes one list for another now and then: "off" for «останови таймер», a task for «удали напоминание».
  private static func corrected(_ kind: LocalKind, _ words: Set<String>) -> LocalKind {
    let isAbout = { (list: Set<String>) in !list.isDisjoint(with: words) }

    switch kind {
    case .off, .close, .deleteTask, .cancelReminder, .cancelTimer:
      if isAbout(tasks) { return kind }

      return isAbout(timers) ? .cancelTimer : isAbout(reminders) ? .cancelReminder : kind
    case .addTask: return isAbout(vocabulary[.moveTask]?.signals ?? []) ? .moveTask : kind
    default: return kind
    }
  }

  private struct Vocabulary {
    /// At least one of them must have been said.
    let signals: Set<String>
    var others: Set<String> = []

    var all: Set<String> { signals.union(others) }
  }

  private static let actions: [LocalKind: HomeCommand.Action] = [
    .on: .on, .off: .off, .open: .open, .close: .close,
  ]
  private static let every: Set = ["все", "всю", "весь", "all", "everything", "every", "whole"]
  private static let tasks: Set = [
    "задачу", "задача", "задачи", "задач", "задачах", "задачей", "задачку", "задачки", "список", "списка", "списке",
    "дел", "дела", "task", "tasks", "todo", "todos", "do", "list",
  ]
  private static let reminders: Set = ["напоминание", "напоминания", "напоминалку", "reminder", "reminders"]
  private static let timers: Set = ["таймер", "таймера", "таймере", "таймеры", "таймеров", "timer", "timers"]
  /// Why somebody wants a device on or off. Changes nothing.
  private static let reasons: Set = [
    "жарко", "холодно", "темно", "душно", "светло", "стало", "очень", "слишком", "тут", "здесь", "it", "is", "s", "too",
    "hot", "cold", "dark", "here",
  ]
  private static let vocabulary: [LocalKind: Vocabulary] = [
    .addTask: Vocabulary(
      signals: tasks.union([
        "добавь", "добавить", "запиши", "записать", "внеси", "запланируй", "add", "write",
      ]),
      others: [
        "создай", "создать", "сделай", "заведи", "поставь", "новую", "новые", "одну", "надо", "нужно", "хочу", "create",
        "make", "put", "new", "down", "need", "have",
      ]),
    .finishTask: Vocabulary(
      signals: [
        "готово", "готова", "готовы", "сделано", "сделана", "сделал", "выполнил", "выполнена", "выполнено", "отметь",
        "отметить", "закрой", "done", "finished", "completed", "complete", "tick", "mark", "check",
      ],
      others: tasks.union([
        "как", "выполненную", "выполненной", "выполненные", "уже", "я", "off", "as", "have", "ve", "it", "is",
        "already",
      ])),
    .deleteTask: Vocabulary(
      signals: [
        "удали", "удалить", "убери", "убрать", "сотри", "вычеркни", "очисти", "отмени", "delete", "remove", "erase",
        "clear", "cancel",
      ],
      others: tasks.union(["из"])),
    .moveTask: Vocabulary(
      signals: [
        "перенеси", "перенести", "передвинь", "отложи", "сдвинь", "move", "postpone", "reschedule", "shift",
      ], others: tasks),
    .readTasks: Vocabulary(
      signals: tasks,
      others: [
        "какие", "какая", "что", "есть", "покажи", "прочитай", "скажи", "расскажи", "назови", "зачитай", "перечисли",
        "запланировано", "делать", "нужно", "надо", "what", "which", "are", "is", "s", "do", "have", "show", "read",
        "tell", "there", "got",
      ]),
    .setTimer: Vocabulary(
      signals: timers.union(["засеки", "засечь"]),
      others: ["поставь", "поставить", "заведи", "запусти", "включи", "установи", "set", "start", "put", "new"]),
    .cancelTimer: Vocabulary(
      signals: timers,
      others: [
        "отмени", "отменить", "останови", "выключи", "удали", "убери", "сбрось", "cancel", "stop", "delete", "remove",
      ]),
    .readTimers: Vocabulary(
      signals: timers,
      others: [
        "сколько", "осталось", "времени", "еще", "скажи", "how", "much", "long", "time", "is", "left", "s", "remaining",
      ]),
    .setReminder: Vocabulary(
      signals: reminders.union(["напомни", "напомнить", "remind"]),
      others: [
        "поставь", "создай", "сделай", "добавь", "что", "надо", "нужно", "чтобы", "set", "create", "add", "that",
      ]),
    .cancelReminder: Vocabulary(
      signals: reminders,
      others: ["отмени", "отменить", "удали", "убери", "cancel", "delete", "remove"]),
  ]

  /// Where the words of the model stand in the request, in the same order and as close together as possible. `nil` when
  /// one is not there: then the model has made it up or translated it.
  private func place(of named: String, from start: Int = 0) -> [Int]? {
    let wanted = Self.split(named)
    let own = wanted.filter { !SpokenWords.fillers.contains($0) }

    guard !own.isEmpty else { return nil }

    // A small word may be missing, a word with a meaning may not.
    return place(wanted, start) ?? place(own, start)
  }

  private func place(_ wanted: [String], _ start: Int) -> [Int]? {
    var best: [Int]?

    for first in words.indices.dropFirst(start) where Self.isSame(words[first], wanted[0]) {
      var found = [first]

      for word in wanted.dropFirst() {
        guard
          let next = words.indices.dropFirst(found[found.count - 1] + 1).first(where: { Self.isSame(words[$0], word) })
        else { break }

        found.append(next)
      }

      guard found.count == wanted.count, let last = found.last else { continue }

      if best.map({ last - first < ($0.last ?? 0) - $0[0] }) ?? true { best = found }
    }

    return best
  }

  private static func split(_ text: String) -> [String] {
    text.lowercased().replacing("ё", with: "е").split { !$0.isLetter && !$0.isNumber }.map(String.init)
  }

  /// The model likes to put a verb in another form: «купил» and «купить», «позвонить» and «звонить».
  private static func isSame(_ one: String, _ other: String) -> Bool {
    if one == other { return true }

    let (short, long) = one.count < other.count ? (one, other) : (other, one)

    guard short.count >= 4, !(one + other).contains(where: \.isNumber) else { return false }

    return AppleMatcher.isSame(one, other) || (short.count >= 5 && long.hasSuffix(short))
  }

  /// The words of the request that are neither in `taken` nor part of the command.
  private func rest(_ taken: Set<Int>, _ vocabulary: Set<String>) -> [String] {
    words.indices.filter { !taken.contains($0) && !vocabulary.contains(words[$0]) }.map { words[$0] }
  }

  private func time(_ taken: Set<Int>, _ vocabulary: Set<String>) -> SpokenTime? {
    SpokenTime(rest(taken, vocabulary), now: now, calendar: calendar)
  }

  /// As it was said, with small words between, but without a day that stood in the middle.
  private func phrase(_ place: [Int], _ taken: inout Set<Int>) -> String {
    guard let first = place.first, let last = place.last else { return "" }

    var own = [first]

    for (one, next) in zip(place, place.dropFirst()) {
      let between = Array((one + 1)..<next)

      // «Купить завтра в девять молоко»: the time is read by itself. Another word that was not named is left over, and
      // then nothing is done.
      if !between.contains(where: { SpokenTime.isTimeWord(words[$0]) }) {
        own += between.filter { SpokenWords.fillers.contains(words[$0]) }
      }

      own.append(next)
    }

    taken.formUnion(own)
    let isWhole = own.count == last - first + 1
    let said =
      isWhole
      ? String(text[ranges[first].lowerBound..<ranges[last].upperBound])
      : own.map { String(text[ranges[$0]]) }.joined(separator: " ")

    return said.prefix(1).uppercased() + said.dropFirst()
  }

  // MARK: - Home

  private func home(_ command: Command) -> Result? {
    var taken: Set<Int> = []
    var calls: [ToolCall] = []
    var start = 0

    for step in steps {
      guard let action = Self.actions[step.kind], let place = place(of: step.what + " " + step.when, from: start),
        let first = place.first, let last = place.last, verb(for: first, last) == action,
        let call = command(action, Array(words[first...last]))
      else { return nil }

      taken.formUnion(place)
      start = last + 1

      if !calls.contains(where: { $0.name == call.name && $0.arguments == call.arguments }) { calls.append(call) }
    }

    let left = rest(taken, HomeCommand.commandWords.union(Self.reasons))

    return left.allSatisfy(SpokenWords.fillers.contains) ? .calls(calls) : nil
  }

  /// The model mixes up "on" and "off", so the verb is looked up in the request: the nearest one before the device, or
  /// the first one after it.
  private func verb(for first: Int, _ last: Int) -> HomeCommand.Action? {
    let before = words[..<first].lazy.compactMap(HomeCommand.action).last

    return before ?? words[(last + 1)...].lazy.compactMap(HomeCommand.action).first
  }

  // MARK: - Tasks

  private func add(_ vocabulary: Vocabulary) -> Result? {
    var taken: Set<Int> = []
    var texts: [String] = []
    var start = 0

    for step in steps {
      guard let place = place(of: step.what, from: start), let last = place.last else { return nil }

      texts.append(phrase(place, &taken))
      start = last + 1
    }

    guard let time = time(taken, vocabulary.all), time.isDayOnly else { return nil }

    let day = time.day.map(self.day) ?? ""
    let said = Strings.Speech(language).taskAdded(dayWords(time))

    return .calls(texts.map { call("add_task", ["text": .string($0), "day": .string(day)], said) })
  }

  private func choose(_ kind: LocalKind, _ vocabulary: Vocabulary) -> Result? {
    let speech = Strings.Speech(language)
    let (tool, said) = kind == .finishTask ? ("complete_tasks", speech.taskDone) : ("delete_tasks", speech.taskDeleted)

    if words.contains(where: Self.every.contains) {
      // All of a day has to be said with the word for tasks: «удали всё» may mean anything.
      guard steps.count == 1, words.contains(where: Self.tasks.contains),
        let time = time([], vocabulary.all.union(Self.every)), time.isDayOnly, (0...1).contains(time.day ?? 0)
      else { return nil }

      let section = time.day.map { $0 == 0 ? "today" : "tomorrow" } ?? "everything"

      return .calls([call(tool, ["tasks": [], "all_of": .string(section)], said)])
    }

    var taken: Set<Int> = []
    var found: [String] = []
    var start = 0

    for step in steps {
      guard let place = place(of: step.what, from: start), let last = place.last,
        let task = task(phrase(place, &taken))
      else { return nil }

      found.append(task)
      start = last + 1
    }

    guard time(taken, vocabulary.all)?.isEmpty == true else { return nil }

    return .calls([call(tool, ["tasks": .array(found.map { .string($0) }), "all_of": ""], said)])
  }

  private func move(_ vocabulary: Vocabulary) -> Result? {
    var taken: Set<Int> = []

    guard steps.count == 1, let place = place(of: steps[0].what), let task = task(phrase(place, &taken)),
      let time = time(taken, vocabulary.all), time.isDayOnly, let distance = time.day
    else { return nil }

    return .calls([
      call(
        "change_task", ["task": .string(task), "new_text": "", "day": .string(day(distance))],
        Strings.Speech(language).taskMoved(dayWords(time)))
    ])
  }

  private func readTasks(_ vocabulary: Vocabulary) -> Result? {
    guard let time = time([], vocabulary.all.union(Self.every)), time.isDayOnly, (0...1).contains(time.day ?? 0) else {
      return nil
    }

    return .readTasks(day: time.day)
  }

  /// The one open task that is meant. Two that fit are none.
  private func task(_ named: String) -> String? {
    let wanted = Self.split(named).filter { !SpokenWords.fillers.contains($0) }

    guard !wanted.isEmpty else { return nil }

    let exact = lists.tasks.filter { Self.split($0) == Self.split(named) }

    if let task = exact.first { return task }

    let similar = lists.tasks.filter { Self.contains(Self.split($0), wanted) }

    return similar.count == 1 ? similar.first : nil
  }

  private static func contains(_ text: [String], _ wanted: [String]) -> Bool {
    wanted.allSatisfy { word in text.contains { isSame($0, word) } }
  }

  // MARK: - Timers and reminders

  private func setTimer(_ vocabulary: Vocabulary) -> Result? {
    guard steps.count == 1 else { return nil }

    var taken: Set<Int> = []
    var label = ""

    // The length often comes as the thing itself.
    if let place = place(of: steps[0].what),
      !place.contains(where: { SpokenTime.isTimeWord(words[$0]) || vocabulary.all.contains(words[$0]) })
    {
      taken = Set(place)
      label = steps[0].what
    }

    guard let length = SpokenTime.length(rest(taken, vocabulary.all)) else { return nil }

    let said = length.words.joined(separator: " ")

    return .calls([
      call(
        "set_timer", ["seconds": .number(length.seconds), "label": .string(label.isEmpty ? said : label)],
        Strings.Speech(language).timerSet(said))
    ])
  }

  private func cancelTimer(_ vocabulary: Vocabulary) -> Result? {
    let isAll = words.contains(where: Self.every.contains)

    guard time([], vocabulary.all.union(Self.every))?.isEmpty == true else { return nil }

    if lists.timers.isEmpty { return .noTimers }

    guard isAll || lists.timers.count == 1 else { return nil }

    return .calls([cancel(lists.timers.map(\.number))])
  }

  private func readTimers(_ vocabulary: Vocabulary) -> Result? {
    guard time([], vocabulary.all)?.isEmpty == true else { return nil }

    if lists.timers.isEmpty { return .noTimers }

    return lists.timers.count == 1 ? .readTimer(left: lists.timers[0].left) : nil
  }

  private func setReminder(_ vocabulary: Vocabulary) -> Result? {
    var taken: Set<Int> = []

    guard steps.count == 1, let place = place(of: steps[0].what) else { return nil }

    let text = phrase(place, &taken)

    guard let time = time(taken, vocabulary.all), let moment = time.moment(now: now, calendar: calendar) else {
      return nil
    }

    let speech = Strings.Speech(language)
    var when = time.words.joined(separator: " ")

    if moment.isMovedToTomorrow { when = speech.tomorrow + " " + when }

    if moment.isTimeChosenHere { when += " " + speech.atHour(calendar.component(.hour, from: moment.date)) }

    let parts = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: moment.date)
    let date = String(
      format: "%04d-%02d-%02dT%02d:%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0, parts.hour ?? 0,
      parts.minute ?? 0)

    return .calls([call("set_reminder", ["text": .string(text), "time": .string(date)], speech.reminderSet(when))])
  }

  private func cancelReminder(_ vocabulary: Vocabulary) -> Result? {
    var taken: Set<Int> = []

    if words.contains(where: Self.every.contains) {
      guard time([], vocabulary.all.union(Self.every))?.isEmpty == true, !lists.reminders.isEmpty else { return nil }

      return .calls([cancel(lists.reminders.map(\.number))])
    }

    guard steps.count == 1, let place = place(of: steps[0].what) else { return nil }

    let wanted = Self.split(phrase(place, &taken)).filter { !SpokenWords.fillers.contains($0) }
    let found = lists.reminders.filter { Self.contains(Self.split($0.text), wanted) }

    guard found.count == 1, time(taken, vocabulary.all)?.isEmpty == true else { return nil }

    return .calls([cancel(found.map(\.number))])
  }

  private func cancel(_ numbers: [Int]) -> ToolCall {
    call(
      "cancel_timer_or_reminder", ["numbers": .array(numbers.map { .number(Double($0)) })],
      Strings.Speech(language).cancelled)
  }

  // MARK: - Calls

  private func call(_ name: String, _ input: [String: JSONValue], _ confirmation: String) -> ToolCall {
    let input = JSONValue.object(input.merging([SpokenConfirmation.key: .string(confirmation)]) { $1 })
    let arguments = (try? JSONEncoder().encode(input)).map { String(decoding: $0, as: UTF8.self) } ?? "{}"

    return ToolCall(id: "call_\(UUID().uuidString)", group: nil, name: name, arguments: arguments)
  }

  private func day(_ distance: Int) -> String {
    let date = calendar.date(byAdding: .day, value: distance, to: now) ?? now
    let parts = calendar.dateComponents([.year, .month, .day], from: date)

    return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
  }

  /// «Завтра», «пятницу»: goes after «на». Nothing for «через три дня», that does not.
  private func dayWords(_ time: SpokenTime) -> String? {
    let words = time.words.drop { SpokenWords.fillers.contains($0) }

    return time.day == nil || time.words.count - words.count > 1 || words.count != 1 ? nil : words.first
  }
}
