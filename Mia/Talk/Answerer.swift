import Foundation
import Observation

/// Gets a spoken phrase answered aloud.
@Observable
final class Answerer {
  private let conversation: Conversation
  private let speaker: Speaking
  private let library: ModelLibrary
  /// Why there was no answer, for the screen. It goes away after a while.
  private(set) var failure: String?
  @ObservationIgnored private let failureTime: Duration
  @ObservationIgnored private var fading: Task<Void, Never>?

  init(
    conversation: Conversation, speaker: Speaking, library: ModelLibrary, failureTime: Duration = .seconds(60)
  ) {
    self.failureTime = failureTime
    self.conversation = conversation
    self.speaker = speaker
    self.library = library
  }

  /// Returns when the answer has been said. `false` means that something went wrong and Mia said so.
  func answer(_ text: String) async -> Bool {
    fading?.cancel()
    failure = nil

    if library.models.isEmpty { await library.load() }

    conversation.send(Misheard.corrected(text), to: .fast, models: library.models, isSpoken: true)
    await conversation.finish()
    await speaker.finish()

    guard case .failed(let error) = conversation.messages.last?.status else { return true }

    guard !Task.isCancelled else { return false }

    speaker.begin(conversation.language)
    speaker.add(show(error))
    speaker.end()
    await speaker.finish()

    return false
  }

  /// Puts the reason on the screen and gives the words to say.
  @discardableResult
  func show(_ error: BrainError) -> String {
    let text = Strings.Speech(conversation.language).failure(error)
    failure = text
    fading?.cancel()
    fading = Task { [weak self, failureTime] in
      if (try? await Task.sleep(for: failureTime)) != nil { self?.failure = nil }
    }

    return text
  }
}

nonisolated enum Hints {
  /// The recognition works best with a short list.
  private static let limit = 100

  /// The trigger, the open tasks and the names of the devices at home.
  static func all(_ language: ConversationLanguage, home: [String], tasks: [String] = []) -> [String] {
    Trigger.hints(for: language) + TriggerTraining.stops(language) + PomodoroCommand.hints + (tasks + home).prefix(limit)
  }
}
