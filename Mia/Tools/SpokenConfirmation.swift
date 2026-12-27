import Foundation

/// Words said after a command that worked. The model gives them together with the command, as one more argument, and
/// the app says them when the command has worked. This saves a second request to the model.
nonisolated enum SpokenConfirmation {
  static let key = "confirmation"

  static func schema(_ description: String) -> JSONValue { ["type": "string", "description": .string(description)] }

  /// `nil` when the text is empty or too long, then the model answers itself.
  static func text(_ input: JSONValue, maxWords: Int, maxLength: Int) -> String? {
    let text = (input[key]?.string ?? "").trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))

    guard text.contains(where: \.isLetter), text.count <= maxLength, text.split(separator: " ").count <= maxWords
    else { return nil }

    return text + "."
  }
}
