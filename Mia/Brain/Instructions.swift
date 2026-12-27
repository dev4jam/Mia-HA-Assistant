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
  static func text(
    persona: String, language: ConversationLanguage, now: Date, timeZone: TimeZone = .current
  ) -> String {
    let style = Date.ISO8601FormatStyle(timeZone: timeZone).year().month().day().time(includingFractionalSeconds: false)
    let weekday = now.formatted(
      Date.FormatStyle(locale: Locale(identifier: "en_US"), timeZone: timeZone).weekday(.wide))

    return """
      \(persona.trimmingCharacters(in: .whitespacesAndNewlines))

      LANGUAGE
      Always answer in \(language.nameForModel), even if a message is in another language.

      NOW
      \(weekday), \(now.formatted(style)), \(timeZone.identifier).
      """
  }
}
