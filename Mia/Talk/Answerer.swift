import Foundation

/// Gets a spoken phrase answered aloud.
final class Answerer {
  private let conversation: Conversation
  private let speaker: Speaking
  private let library: ModelLibrary
  private let settings: AppSettings

  init(conversation: Conversation, speaker: Speaking, library: ModelLibrary, settings: AppSettings) {
    self.conversation = conversation
    self.speaker = speaker
    self.library = library
    self.settings = settings
  }

  /// Returns when the answer has been said. `false` means that something went wrong and Mia said so.
  func answer(_ text: String) async -> Bool {
    if library.models.isEmpty { await library.load() }

    conversation.send(text, to: .fast, models: library.models, isSpoken: true)
    await conversation.finish()
    await speaker.finish()

    guard case .failed = conversation.messages.last?.status else { return true }

    guard !Task.isCancelled else { return false }

    speaker.begin(settings.language)
    speaker.add(Strings.Speech(settings.language).failure)
    speaker.end()
    await speaker.finish()

    return false
  }
}

nonisolated enum Hints {
  /// The recognition works best with a short list.
  private static let limit = 100

  /// The trigger and the names of the devices at home.
  static func all(_ language: ConversationLanguage, devices: String) -> [String] {
    let names = devices.split(separator: "\n").flatMap { line in
      line.prefix { $0 != "|" }.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
    }

    return Trigger.hints(for: language) + TriggerTraining.stops(language) + names.filter { !$0.isEmpty }.prefix(limit)
  }
}
