import Foundation

nonisolated enum ConversationLanguage: String, CaseIterable, Codable, Identifiable, Sendable {
  case russian
  case english

  var id: Self { self }

  var nameForModel: String {
    switch self {
    case .russian: "Russian"
    case .english: "English"
    }
  }
}

nonisolated extension ConversationLanguage {
  /// The language of the answer that is being made, for tools that say something themselves.
  @TaskLocal static var current: ConversationLanguage?

  /// The language of a message: the one that most of its words are in. A single English word may be a name, so it does not
  /// tell, and neither does a number.
  static func of(_ text: String) -> ConversationLanguage? {
    let words = text.lowercased().split { !$0.isLetter && $0 != "'" }
    let russian = words.count { word in word.contains { ("а"..."я").contains($0) || $0 == "ё" } }
    let english = words.count - russian

    if russian > 0, russian >= english { return .russian }

    return english > 1 ? .english : nil
  }
}

/// Builds the instructions from the persona files and the current settings.
nonisolated enum Instructions {
  /// What the app itself needs, whatever the persona files say.
  static func voiceRules(_ manner: Manner = Manner()) -> String {
    """
    THIS APP COMES FIRST
    - Everything you write is read aloud. \(manner.lengthRule)
    - Plain spoken text: no lists, numbering, markdown, emoji, links or abbreviations. Say options as "first", "second".
    - Write numbers, times and units as words, the way they are said aloud. Keep device and brand names in their \
    original spelling.
    - Everyone in the room hears you. Do not bring up health, money, work or personal matters first. If someone says \
    they are not user, be neutral with them and do not flirt.
    - What user says comes from speech recognition, which mishears endings and similar words. A command in a wrong form \
    is still a command: «удалили все задачи» means «удали все задачи».
    - Use tools instead of guessing. Never say something is done unless a tool has confirmed it.
    - When a request lacks something a tool needs, ask for it in one short question. Do not make it up and do not take \
    it from an earlier request. When user corrects what you have just done, change that instead of doing another.
    - After a home command that worked, your whole answer is one word: the verb of the request, as something you do. \
    What takes a while is said in the present: «Открываю», «Закрываю». What happens at once is said in the past: \
    «Включила», «Выключила», «Запустила», «Поставила». In English: "Opening", "Closing", "Started", "Done". No device, \
    no name of user, no jokes. If it did not work, say that in one short sentence. If the message also asks for \
    something else, add the answer to it.
    - The time and the date are at the end of this text. Answer from there, no tool knows them.
    - Running timers and coming reminders are listed at the end too, with the time left at this moment. Answer from \
    there. Say the time left roughly: "about four minutes".
    - Names of devices are given in several languages. Use the exact name from the list in tool calls.
    """
  }

  /// Used when no home is connected.
  static let noHome = "The home is not connected. If asked to control something, say so and point to Settings."

  struct Parts: Sendable {
    /// The same in every request until something is changed in the app, so a provider can keep it ready.
    let lasting: String
    /// Timers and the time.
    let current: String

    var text: String { lasting + "\n\n" + current }
  }

  static func text(
    persona: String, manner: Manner = Manner(), home: String = "",
    alerts: String = "", whereabouts: String = "", language: ConversationLanguage, now: Date,
    timeZone: TimeZone = .current
  ) -> String {
    parts(
      persona: persona, manner: manner, home: home, alerts: alerts, whereabouts: whereabouts,
      language: language, now: now,
      timeZone: timeZone
    ).text
  }

  static func parts(
    persona: String, manner: Manner = Manner(), home: String = "", alerts: String = "",
    whereabouts: String = "", language: ConversationLanguage, now: Date,
    timeZone: TimeZone = .current
  ) -> Parts {
    let style = Date.ISO8601FormatStyle(timeZone: timeZone).year().month().day().time(includingFractionalSeconds: false)
    let weekday = now.formatted(
      Date.FormatStyle(locale: Locale(identifier: "en_US"), timeZone: timeZone).weekday(.wide))

    let lasting = """
      \(persona.trimmingCharacters(in: .whitespacesAndNewlines))

      \(voiceRules(manner))

      HOME
      \(home.isEmpty ? noHome : home)

      LANGUAGE
      Think in English. Always answer in \(language.nameForModel), the language of most of the request, even if some of \
      its words are in another one.
      """
    let place = whereabouts.isEmpty ? "" : " User is in \(whereabouts). Use it for \"here\" and \"near me\"."
    let current = """
      TIMERS AND REMINDERS
      \(alerts.isEmpty ? "None." : "Number | kind | what for | time:\n" + alerts)

      NOW
      \(weekday), \(now.formatted(style)), \(timeZone.identifier).\(place)\(manner.prompt)
      """

    return Parts(lasting: lasting, current: current)
  }
}
