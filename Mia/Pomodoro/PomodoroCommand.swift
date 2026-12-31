import Foundation

/// «Начни помодоро», "skip the break": understood by the words alone, without any model.
///
/// Every word has to belong to the command. Whatever is left over, like the «не» in «не начинай помодоро», means that
/// the request is more than this, and then a model gets it.
nonisolated enum PomodoroCommand: Equatable, Sendable {
  /// With what the user works on, or an empty text.
  case start(String)
  case restart, stop, pause, resume, skip, status

  /// For the recognition of the phone.
  static let hints = ["помодоро", "pomodoro"]

  // MARK: - Interface

  /// Without the word itself a request counts only while a pomodoro is running, «таймер» only when there is no other.
  init?(_ text: String, isRunning: Bool, hasTimers: Bool) {
    let words = Self.words(text)
    let names = words.map(\.text)
    let name = names.firstIndex(where: Self.isName)

    guard names.count <= 16, name != nil || isRunning else { return nil }

    let isAbout = { (stems: [String]) in names.contains { Self.fits($0, stems) } }
    let isAlone = isRunning && !hasTimers
    let isTimer = isAlone && isAbout(Self.timers)
    let isNamed = name != nil || isTimer || isAbout(Self.sessions)
    let isPart = isAbout(Self.breaks) || isAbout(Self.rounds)
    let nouns = Self.breaks + Self.rounds + Self.sessions + (name != nil || isAlone ? Self.timers : [])

    for (command, signals, others) in Self.commands where isAbout(signals) {
      let known = signals + others + nouns

      guard names.allSatisfy({ Self.isName($0) || Self.fillers.contains($0) || Self.fits($0, known) }) else { continue }

      switch command {
      case .skip where isNamed || isPart, .status where isNamed || isPart || (isAlone && isAbout(Self.rests)),
        .pause where isNamed, .resume where isNamed, .restart where isNamed:
        self = command

        return
      case .stop where isAbout(Self.breaks) || (name == nil && isAbout(Self.rounds)):
        self = .skip

        return
      case .stop where isNamed:
        self = .stop

        return
      default: continue
      }
    }

    guard let name, let start = Self.start(text, words, name, isRunning) else { return nil }

    self = start
  }

  // MARK: - Private

  private typealias Word = (text: String, range: Range<String.Index>)

  private static let breaks = ["перерыв", "отдых", "break"]
  private static let rounds = ["отрез", "раунд", "round"]
  private static let sessions = ["сесси", "session", "цикл", "cycle"]
  private static let timers = ["таймер", "timer"]
  /// «Сколько времени» alone asks for the clock.
  private static let rests = ["остал", "left", "remain"]
  private static let starts = [
    "начн", "нача", "начин", "запус", "запущ", "старт", "включ", "постав", "завед", "засек", "сдела", "start", "begin",
    "launch", "run", "set",
  ]
  /// Words that begin with the signals, and what else may stand beside them.
  private static let commands: [(PomodoroCommand, [String], [String])] = [
    (.resume, ["продолж", "возобнов", "сними", "resume", "continue", "unpause"], ["пауз", "pause"]),
    (.pause, ["пауз", "приостанов", "pause"], starts + ["put"]),
    (.restart, ["заново", "сначала", "снова", "перезапус", "restart", "again", "over"], starts),
    (.skip, ["пропус", "следующ", "дальше", "skip", "next"], starts + ["перейд", "go"]),
    (
      .status, ["сколько", "остал", "статус", "left", "long", "remain", "status"],
      [
        "минут", "врем", "еще", "идет", "до", "конц", "how", "much", "many", "minute", "time", "is", "there", "until",
        "end",
      ]
    ),
    (
      .stop,
      [
        "останов", "законч", "заверш", "прекрат", "отмен", "выключ", "стоп", "хватит", "сброс", "stop", "end", "cancel",
        "finish", "off",
      ], ["turn"]
    ),
  ]
  private static let fillers: Set = [
    "мия", "пожалуйста", "давай", "мне", "ну", "а", "на", "с", "в", "по", "сейчас", "теперь", "можешь", "этот", "это",
    "новый", "новую", "технику", "технике", "режим", "mia", "hey", "please", "the", "a", "an", "my", "me", "for", "to",
    "now", "can", "you", "new", "on", "let", "s", "us", "this",
  ]
  /// Stand between the word and what the user works on.
  private static let links: Set = [
    "для", "на", "по", "про", "над", "с", "задача", "задаче", "задачу", "задачей", "тема", "for", "on", "about",
    "to", "with", "called", "the", "a", "my",
  ]
  /// With one of these it is not a name of some work.
  private static let doubts: Set = [
    "не", "и", "а", "но", "если", "когда", "потом", "позже", "после", "через", "сейчас", "каждый", "без", "not", "and",
    "but", "if", "when", "later", "after", "then", "every", "without", "again",
  ]
  private static let longest = 8

  /// The recognition writes «помодора», «помадора», «помидор», "poma doro" and even "start up amadoro".
  private static func isName(_ word: String) -> Bool {
    word.wholeMatch(of: /п[оа]м[оаие]д[оа]р+\p{L}{0,3}|p[ou]m[aoeu]d[oa]r+\p{L}{0,2}|amadoro/) != nil
  }

  private static func isTomato(_ word: String) -> Bool { word.hasPrefix("помид") }

  private static func fits(_ word: String, _ stems: [String]) -> Bool {
    // Short ones are whole words: "end" is not "endless", and «до» is not «дома».
    stems.contains { stem in
      stem.count <= (stem.first?.isASCII == true ? 4 : 3) ? word == stem : word.hasPrefix(stem)
    }
  }

  private static func words(_ text: String) -> [Word] {
    var words: [Word] = text.split { !$0.isLetter && !$0.isNumber }.map {
      ($0.lowercased().replacing("ё", with: "е"), $0.startIndex..<$0.endIndex)
    }
    var index = 1

    while index < words.count {
      let both = words[index - 1].text + words[index].text

      if !isName(words[index - 1].text), both.wholeMatch(of: /(пом|pom)\p{L}(доро|doro)\p{L}?/) != nil {
        words[index - 1] = (both, words[index - 1].range.lowerBound..<words[index].range.upperBound)
        words.remove(at: index)
      }

      index += 1
    }

    return words
  }

  private static func start(_ text: String, _ words: [Word], _ name: Int, _ isRunning: Bool) -> PomodoroCommand? {
    let before = words[..<name].map(\.text)
    let known = starts + timers + sessions

    guard !text.hasSuffix("?"), before.allSatisfy({ fillers.contains($0) || fits($0, known) }) else { return nil }

    let after = words[(name + 1)...]

    // The word alone, or with a verb behind it: «помодоро, старт».
    if after.allSatisfy({ fillers.contains($0.text) || fits($0.text, known) }) {
      let isAsked = (before + after.map(\.text)).contains { fits($0, starts) }

      return isRunning && !isAsked ? .status : .start("")
    }

    let rest = after.drop { links.contains($0.text) || fits($0.text, timers) }

    // «Поставь помидоры в духовку» is about real ones. A length or a second wish is for a model.
    guard before.contains(where: { fits($0, starts) }), !isTomato(words[name].text), rest.count <= longest,
      let first = rest.first, let last = rest.last,
      !rest.contains(where: { doubts.contains($0.text) || SpokenTime.isTimeWord($0.text) })
    else { return nil }

    let label = String(text[first.range.lowerBound..<last.range.upperBound])

    return LocalRequest.mayBeDone(label) ? nil : .start(label.prefix(1).uppercased() + label.dropFirst())
  }
}
