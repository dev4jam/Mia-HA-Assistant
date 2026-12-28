import Foundation

/// The words of a text that is still being heard. The text always comes as a whole, and a word that was there before
/// keeps its identity, so only what is new has to appear.
public nonisolated struct WordStream: Equatable, Sendable {
  public struct Word: Identifiable, Equatable, Sendable {
    public let id: Int
    public fileprivate(set) var text: String
    /// Words that come together appear one after the other. In seconds.
    public let delay: Double
  }

  private static let step = 0.07
  /// The next writing comes after about 0.4 s and should not wait for this one.
  private static let longest = 0.42

  public private(set) var words: [Word] = []
  private var count = 0

  public init() {}

  public mutating func update(to text: String) {
    let texts = text.split(whereSeparator: \.isWhitespace).map(String.init)
    let changes = texts.map(Self.key).difference(from: words.map { Self.key($0.text) })
    var kept = words

    // The difference gives removals from the last to the first and insertions from the first to the last.
    for case .remove(let offset, _, _) in changes.removals.reversed() { kept.remove(at: offset) }

    let pause = min(Self.step, Self.longest / Double(max(1, changes.insertions.count)))

    for (order, change) in changes.insertions.enumerated() {
      guard case .insert(let offset, _, _) = change else { continue }

      kept.insert(Word(id: count, text: texts[offset], delay: Double(order) * pause), at: offset)
      count += 1
    }

    for index in kept.indices { kept[index].text = texts[index] }

    words = kept
  }

  // MARK: - Private

  /// A late capital or comma is not another word.
  private static func key(_ word: String) -> String {
    let letters = word.lowercased().filter { $0.isLetter || $0.isNumber }

    return letters.isEmpty ? word : letters
  }
}
