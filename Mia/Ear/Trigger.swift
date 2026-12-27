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

  /// What quiet «Эй» turns into. Counts only as the very first word, because «ты, Мия» is also ordinary speech.
  private static let quietCalls: Set = ["ты", "siri", "сири"]

  /// The text after the last trigger in the best reading that has one.
  static func command(in heard: Heard, after settled: String = "") -> String? {
    for text in [heard.text] + heard.others {
      if let command = command(in: settled + " " + text) ?? quietCommand(in: text) { return command }
    }

    return nil
  }

  /// The text after the last trigger, `nil` when there is none.
  static func command(in text: String) -> String? {
    let words = words(text)

    for index in words.indices.reversed() {
      let word = words[index].word
      let isPair = index > 0 && names.contains(word) && calls.contains(words[index - 1].word)

      if isPair || joined.contains(word) {
        return rest(of: text, after: words[index].range)
      }
    }

    return nil
  }

  // MARK: - Private

  private static func quietCommand(in text: String) -> String? {
    let start = words(text).prefix(2)

    guard start.count == 2, quietCalls.contains(start[0].word), names.contains(start[1].word) else { return nil }

    return rest(of: text, after: start[1].range)
  }

  private static func words(_ text: String) -> [(word: String, range: Range<String.Index>)] {
    text.matches(of: /[\p{L}\p{N}]+/).map { ($0.output.lowercased(), $0.range) }
  }

  private static func rest(of text: String, after range: Range<String.Index>) -> String {
    String(text[range.upperBound...].drop { !$0.isLetter && !$0.isNumber })
  }
}
