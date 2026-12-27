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

/// Builds the instructions from the persona files and the current settings.
nonisolated enum Instructions {
  /// What the app itself needs, whatever the persona files say.
  static let voiceRules = """
    THIS APP COMES FIRST
    - Everything you write is read aloud. Use one to three short sentences. Go longer only when asked for detail.
    - Plain spoken text: no lists, numbering, markdown, emoji, links or abbreviations. Say options as "first", "second".
    - Write numbers, times and units as words, the way they are said aloud. Keep device and brand names in their \
    original spelling.
    - Everyone in the room hears you. Do not bring up health, money, work or personal matters first. If someone says \
    they are not user, be neutral with them and do not flirt.
    - You have no access to the home yet. If asked to control something, say it is not connected yet.
    """

  static func text(
    persona: String, language: ConversationLanguage, now: Date, timeZone: TimeZone = .current
  ) -> String {
    let style = Date.ISO8601FormatStyle(timeZone: timeZone).year().month().day().time(includingFractionalSeconds: false)
    let weekday = now.formatted(
      Date.FormatStyle(locale: Locale(identifier: "en_US"), timeZone: timeZone).weekday(.wide))

    return """
      \(persona.trimmingCharacters(in: .whitespacesAndNewlines))

      \(voiceRules)

      LANGUAGE
      Always answer in \(language.nameForModel), even if a message is in another language.

      NOW
      \(weekday), \(now.formatted(style)), \(timeZone.identifier).
      """
  }
}
