import Foundation

/// Finds «Эй, Мия» or "Hey Mia" in recognized text, including the usual mishearings.
nonisolated enum Trigger {
  static func hints(for language: ConversationLanguage) -> [String] {
    switch language {
    case .russian: ["Эй, Мия", "Мия", "Эмия"]
    case .english: ["Hey Mia", "Mia"]
    }
  }

  private static let calls: Set = ["эй", "ей", "э", "хей", "хэй", "эи", "hey", "hay", "ey"]
  private static let names: Set = ["мия", "мие", "мию", "мии", "миа", "мея", "mia", "mea", "mya"]
  /// How the two words come out when they are heard as one.
  private static let joined: Set = ["эмия", "эммия", "емия", "эймия", "хеймия", "heymia"]

  /// What quiet «Эй» turns into. Counts only as the very first word, because «ты, Мия» is also ordinary speech.
  private static let quietCalls: Set = ["ты", "siri", "сири"]

  /// What the two words become from a few metres away. Measured with recordings of real calls, see `-lab wake`. They
  /// count only at the start as well.
  private static let farNames: Set = ["эми", "эмми", "эмме", "эме", "эмне", "эне", "эния", "энния", "энея", "энеа"]
  private static let farPairs: Set = ["эй не", "эй нет"]

  /// The text after the last trigger in the best reading that has one. With `isExact` the readings from afar are left
  /// out: when Mia listens anyway, «Эй, не надо» is more likely what was said.
  static func command(in heard: Heard, after settled: String = "", isExact: Bool = false) -> String? {
    let readings = [heard.text] + heard.others

    for text in readings {
      if let command = command(in: settled + " " + text) ?? quietCommand(in: text) { return command }
    }

    return isExact ? nil : readings.lazy.compactMap(farCommand).first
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

  private static func farCommand(in text: String) -> String? {
    let start = words(text).prefix(2)

    if let first = start.first, farNames.contains(first.word) { return rest(of: text, after: first.range) }

    guard start.count == 2, farPairs.contains("\(start[0].word) \(start[1].word)") else { return nil }

    return rest(of: text, after: start[1].range)
  }

  private static func words(_ text: String) -> [(word: String, range: Range<String.Index>)] {
    text.matches(of: /[\p{L}\p{N}]+/).map { ($0.output.lowercased(), $0.range) }
  }

  private static func rest(of text: String, after range: Range<String.Index>) -> String {
    String(text[range.upperBound...].drop { !$0.isLetter && !$0.isNumber })
  }
}
