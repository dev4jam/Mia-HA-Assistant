import Foundation

/// Knows which words of an answer have been said by now, so they can appear with the voice.
///
/// The voice does not tell where a word begins. The length of a sentence is shared out among its words by how long they
/// take to say. Times are in seconds on any clock that only goes forward.
nonisolated struct SaidWords: Equatable, Sendable {
  private struct Sentence: Equatable {
    let words: [String]
    let weights: [Double]
    var start: Double?
    var length = 0.0
    var isComplete = false

    var weight: Double { weights.reduce(0, +) }
  }

  /// A word comes a little before its sound: it needs a moment to become clear.
  private static let lead = 0.1
  /// Used until the first sentence is complete.
  private static let usualPace = 14.0

  private var sentences: [Sentence] = []
  private var end = 0.0
  private var shown = 0
  /// Letters in a second, as heard in the last complete sentence.
  private var pace = usualPace

  /// What follows is the sound of this sentence.
  mutating func begin(_ sentence: String) {
    let words = sentence.split(whereSeparator: \.isWhitespace).map(String.init)
    sentences.append(Sentence(words: words, weights: words.map(Self.weight)))
  }

  /// A piece of sound was handed over at `now`. It is heard after everything that is still waiting.
  mutating func add(sound seconds: Double, at now: Double) {
    guard let last = sentences.indices.last else { return }

    let start = max(now, end)

    if sentences[last].start == nil { sentences[last].start = start }

    end = start + seconds
    sentences[last].length = end - (sentences[last].start ?? start)
  }

  /// All the sound of the sentence is there.
  mutating func complete() {
    guard let last = sentences.indices.last, sentences[last].start != nil else { return }

    sentences[last].isComplete = true

    if sentences[last].length > 0 { pace = sentences[last].weight / sentences[last].length }
  }

  /// The text up to the word that is being said. A word that was shown stays.
  mutating func text(at now: Double) -> String {
    shown = max(shown, count(at: now + Self.lead))

    return sentences.flatMap(\.words).prefix(shown).joined(separator: " ")
  }

  // MARK: - Private

  private func count(at time: Double) -> Int {
    var count = 0

    for sentence in sentences {
      guard let start = sentence.start, start <= time else { break }

      let guess = sentence.isComplete ? sentence.length : max(sentence.length, sentence.weight / pace)
      var said = 0.0

      for weight in sentence.weights {
        guard start + guess * said / sentence.weight <= time else { return count }

        said += weight
        count += 1
      }
    }

    return count
  }

  /// A figure is a whole word when it is said, and a mark is a pause.
  private static func weight(_ word: String) -> Double {
    word.reduce(1) { sum, character in
      if character.isNumber { return sum + 4 }

      if ".!?…:".contains(character) { return sum + 4 }

      return sum + (character == "," ? 2 : 1)
    }
  }
}
