/// What the recognition of the phone is known to get wrong.
nonisolated enum Misheard {
  /// «Удали все» sounds like «удалили все», and then the model ticked the tasks off instead of deleting them.
  private static let commands = ["удали", "отмени", "очисти"]

  /// Only at the start and not in a question: there a command is meant.
  static func corrected(_ text: String) -> String {
    let first = text.prefix { $0.isLetter }
    let word = first.lowercased()

    guard !text.hasSuffix("?"), let command = commands.first(where: { word == $0 + "ли" || word == $0 + "л" }) else {
      return text
    }

    return (first.first?.isUppercase == true ? command.capitalized : command) + text.dropFirst(first.count)
  }
}

/// Requests without the part that matters: "create a task for today", "set a timer". Siri and Alexa call it a missing
/// required value and ask for it themselves. Left to the model it was sometimes made up.
nonisolated enum OpenRequest {
  enum Kind: Equatable { case task, reminder, timer }

  // MARK: - Interface

  /// The rest is probably still coming, so it is worth waiting a little longer.
  static func isOpen(_ text: String) -> Bool {
    let words = split(text)

    guard let last = words.last else { return false }

    return dangling.contains(last) || isBare(words)
  }

  /// What is missing can be asked without a model. A verb alone may be the answer to something said before.
  static func kind(of text: String) -> Kind? {
    let words = split(text)

    guard isBare(words) else { return nil }

    if !timers.isDisjoint(with: words) { return .timer }

    if !reminders.isDisjoint(with: words) { return .reminder }

    if !tasks.isDisjoint(with: words) { return .task }

    let hasTime = words.contains { times.contains($0) || isNumber($0) }

    return hasTime && !remind.isDisjoint(with: words) ? .reminder : nil
  }

  /// Not the words of user but what a model writes when it has none: «Уточнить задачу», "New task".
  static func isPlaceholder(_ text: String) -> Bool {
    split(text).allSatisfy(isGeneral)
  }

  /// Says nothing about what has to be done.
  static func isGeneral(_ word: String) -> Bool { isPartOfRequest(word) || placeholders.contains(word) }

  static func split(_ text: String) -> [String] {
    text.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init)
  }

  // MARK: - Private

  private static let tasks: Set = ["задачу", "задача", "задачку", "task", "todo"]
  private static let reminders: Set = ["напоминание", "напоминалку", "reminder"]
  private static let timers: Set = ["таймер", "timer"]
  private static let remind: Set = ["напомни", "напомнить", "remind"]
  private static let verbs: Set = [
    "создай", "создать", "поставь", "поставить", "запиши", "записать", "добавь", "добавить", "внеси", "заведи",
    "запланируй", "запланировать", "сделай", "сделать", "внести", "завести", "create", "add", "set", "make", "write",
    "put", "start",
  ]
  private static let fillers: Set = [
    "мне", "нам", "новую", "новая", "новое", "новый", "ещё", "еще", "одну", "одно", "один", "пожалуйста", "давай",
    "можешь", "хочу", "надо", "нужно", "ну",
    "а", "и", "так", "м", "мм", "эм", "мия", "на", "в", "во", "к", "с", "через", "для", "please", "me", "a", "an",
    "the", "new", "one", "another", "for", "on", "at", "in", "to", "down", "mia",
  ]
  private static let times: Set = [
    "сегодня", "завтра", "послезавтра", "утром", "утра", "днём", "днем", "дня", "вечером", "вечера", "ночью", "ночи",
    "час", "часа", "часов", "минут", "минуты", "понедельник", "вторник", "среду", "четверг", "пятницу", "субботу",
    "воскресенье", "today", "tomorrow", "tonight", "morning", "evening", "noon", "am", "pm", "monday", "tuesday",
    "wednesday", "thursday", "friday", "saturday", "sunday",
  ]
  /// The recognition writes most numbers in digits, but not all.
  private static let numbers: Set = [
    "два", "две", "три", "четыре", "пять", "шесть", "семь", "восемь", "девять", "десять", "одиннадцать", "двенадцать",
    "пятнадцать", "двадцать", "тридцать", "сорок", "полчаса", "two", "three", "four", "five", "six", "seven", "eight",
    "nine", "ten", "eleven", "twelve", "fifteen", "twenty", "thirty", "forty",
  ]
  /// Nobody ends a request with these. "On" and "in" are missing: "turn the light on".
  private static let dangling: Set = [
    "и", "а", "но", "или", "на", "в", "во", "с", "со", "к", "ко", "по", "для", "от", "до", "из", "о", "об", "про",
    "чтобы", "через", "and", "or", "but", "to", "the", "a", "an", "for", "at", "of", "with", "my", "from",
  ]
  private static let placeholders: Set = [
    "уточнить", "уточни", "уточнение", "уточняется", "без", "названия", "текст", "текста", "неизвестно", "неизвестная",
    "не", "указана",
    "указано", "указан", "пустая", "пусто", "нет",
    "untitled", "unknown", "clarify", "no", "name", "title", "details",
  ]

  /// Asks for something to be written down or started and does not say what.
  private static func isBare(_ words: [String]) -> Bool {
    let asked = words.contains { word in
      verbs.contains(word) || remind.contains(word) || tasks.contains(word) || reminders.contains(word)
        || timers.contains(word)
    }

    guard asked, words.allSatisfy(isPartOfRequest) else { return false }

    // The time is all that a timer needs.
    return timers.isDisjoint(with: words) || !words.contains { times.contains($0) || isNumber($0) }
  }

  private static func isPartOfRequest(_ word: String) -> Bool {
    verbs.contains(word) || remind.contains(word) || tasks.contains(word) || reminders.contains(word)
      || timers.contains(word) || fillers.contains(word) || times.contains(word) || isNumber(word)
  }

  private static func isNumber(_ word: String) -> Bool {
    numbers.contains(word) || word.allSatisfy(\.isNumber)
  }
}
