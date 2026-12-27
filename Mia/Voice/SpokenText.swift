import Foundation

/// Turns a written answer into text that can be read aloud.
nonisolated enum SpokenText {
  static func clean(_ text: String) -> String {
    var text = text
    text = text.replacing(/!?\[([^\]]*)\]\([^)]*\)/) { String($0.1) }
    text = text.replacing(/https?:\/\/\S+/, with: "")
    text = text.replacing(/(?m)^\s*(?:[-*•]|#{1,6}|>)\s+/, with: "")
    text = text.replacing(/[*_`#~|]+/, with: "")
    text = String(String.UnicodeScalarView(text.unicodeScalars.filter { !isPicture($0) }))
    text = text.replacing(/\s+/, with: " ")

    return text.trimmingCharacters(in: .whitespacesAndNewlines)
  }

  /// Something to say, not only punctuation.
  static func hasWords(_ text: String) -> Bool { text.contains { $0.isLetter || $0.isNumber } }

  private static func isPicture(_ scalar: Unicode.Scalar) -> Bool {
    scalar.properties.isEmojiPresentation || scalar.value == 0xFE0F || scalar.value == 0x200D
      || (0x1F000...0x1FAFF).contains(scalar.value) || (0x2600...0x27BF).contains(scalar.value)
  }
}

/// Cuts a streamed answer into sentences, so speaking starts before the answer is complete.
nonisolated struct SentenceSplitter {
  /// Shorter sentences are joined with the next one: very short phrases are spoken worse.
  private static let shortest = 12

  private var buffer = ""

  mutating func add(_ piece: String) -> [String] {
    buffer += piece
    var sentences: [String] = []

    while let end = nextEnd() {
      append(String(buffer[..<end]), to: &sentences)
      buffer = String(buffer[end...])
    }

    return sentences
  }

  /// What is left when the answer is complete.
  mutating func finish() -> String? {
    var rest: [String] = []
    append(buffer, to: &rest)
    buffer = ""

    return rest.first
  }

  // MARK: - Private

  private func append(_ raw: String, to sentences: inout [String]) {
    let sentence = SpokenText.clean(raw)

    if SpokenText.hasWords(sentence) { sentences.append(sentence) }
  }

  /// The first place where a sentence of a useful length is surely over.
  private func nextEnd() -> String.Index? {
    var index = buffer.startIndex

    while index < buffer.endIndex {
      let next = buffer.index(after: index)
      let letters = buffer[..<next].count { $0.isLetter || $0.isNumber }

      if buffer[index].isNewline, letters >= Self.shortest { return next }

      // Whether a mark ends the sentence is only known from what follows it.
      if ".!?…".contains(buffer[index]), letters >= Self.shortest, next < buffer.endIndex, buffer[next].isWhitespace,
        !isAbbreviation(before: index)
      {
        return next
      }

      index = next
    }

    return nil
  }

  /// "т. д.", "J. Smith": a single letter before the dot.
  private func isAbbreviation(before dot: String.Index) -> Bool {
    guard buffer[dot] == "." else { return false }

    let word = buffer[..<dot].reversed().prefix { $0.isLetter }

    return word.count == 1
  }
}
