import Foundation

/// Finds «Эй, Мия» or "Hey Mia" in recognized text, including the usual mishearings.
nonisolated enum Trigger {
  static func hints(for language: ConversationLanguage) -> [String] {
    switch language {
    case .russian: ["Эй, Мия", "Мия"]
    case .english: ["Hey Mia", "Mia"]
    }
  }

  private static let calls: Set = ["эй", "ей", "э", "хей", "хэй", "эи", "hey", "hay", "ey"]
  private static let names: Set = ["мия", "мие", "мию", "мии", "миа", "мея", "mia", "mea", "mya"]
  /// How the two words come out when they are heard as one.
  private static let joined: Set = ["эмия", "эммия", "емия", "эймия", "хеймия", "heymia"]

  /// The text after the last trigger, `nil` when there is none.
  static func command(in text: String) -> String? {
    let words = text.matches(of: /[\p{L}\p{N}]+/).map { (word: $0.output.lowercased(), range: $0.range) }

    for index in words.indices.reversed() {
      let word = words[index].word
      let isPair = index > 0 && names.contains(word) && calls.contains(words[index - 1].word)

      if isPair || joined.contains(word) {
        return String(text[words[index].range.upperBound...].drop { !$0.isLetter && !$0.isNumber })
      }
    }

    return nil
  }
}
