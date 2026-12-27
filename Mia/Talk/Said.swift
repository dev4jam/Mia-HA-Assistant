/// What was said lately. A task has to come from there: a model that has not understood the request makes one up.
nonisolated enum Said {
  @TaskLocal static var words: [String]?

  /// The latest messages of user, and what Mia has just said: «Записать молоко?» — «Да».
  static func words(in history: [ChatTurn]) -> [String] {
    let own = history.filter { $0.role == .user }.suffix(6)
    let last = history.dropLast().last { $0.role == .assistant }

    return OpenRequest.split((own + [last].compactMap(\.self)).map(\.content).joined(separator: " "))
  }

  /// One word in any grammatical form is enough: the model may put the rest in its own way.
  static func supports(_ text: String) -> Bool {
    guard let words else { return true }

    let own = OpenRequest.split(text).filter { $0.count >= 3 && !OpenRequest.isGeneral($0) }

    return own.isEmpty || own.contains { word in words.contains { isSame(word, $0) } }
  }

  private static func isSame(_ first: String, _ second: String) -> Bool {
    let length = min(4, first.count)

    return second.count >= length && first.prefix(length) == second.prefix(length)
  }
}
