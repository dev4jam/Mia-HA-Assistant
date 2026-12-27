import Foundation
import Observation

nonisolated struct ChatMessage: Identifiable, Equatable, Sendable {
  enum Status: Equatable { case waiting, writing, done, failed(BrainError), stopped }

  let id: UUID
  let role: ChatTurn.Role
  var text: String
  var status: Status

  init(id: UUID = UUID(), role: ChatTurn.Role, text: String = "", status: Status = .done) {
    self.id = id
    self.role = role
    self.text = text
    self.status = status
  }
}

/// The current conversation and the request that is running in it.
@Observable
final class Conversation {
  // MARK: - Properties

  private(set) var messages: [ChatMessage]
  private(set) var isAnswering = false

  @ObservationIgnored private let client: ResponsesClient
  @ObservationIgnored private let settings: AppSettings
  @ObservationIgnored private let log: RequestLog
  @ObservationIgnored private let persona: Persona
  @ObservationIgnored private let speaker: Speaking
  @ObservationIgnored private var task: Task<Void, Never>?

  /// Older messages are not sent, which keeps answers quick.
  private nonisolated static let historyLimit = 20

  // MARK: - Initialization

  init(
    client: ResponsesClient, settings: AppSettings, log: RequestLog, persona: Persona, speaker: Speaking,
    messages: [ChatMessage] = []
  ) {
    self.client = client
    self.settings = settings
    self.log = log
    self.persona = persona
    self.speaker = speaker
    self.messages = messages
  }

  // MARK: - Interface

  func send(_ text: String, to role: ModelRole, models: [Model]) {
    let text = text.trimmingCharacters(in: .whitespacesAndNewlines)

    guard !text.isEmpty, !isAnswering else { return }

    messages.append(ChatMessage(role: .user, text: text))
    let answer = ChatMessage(role: .assistant, status: .waiting)
    let history = Self.history(messages)
    messages.append(answer)
    isAnswering = true

    task = Task {
      await run(history, role: role, models: models, answerID: answer.id)
      isAnswering = false
    }
  }

  func stop() {
    task?.cancel()
    speaker.stop()
  }

  func clear() {
    guard !isAnswering else { return }

    messages = []
  }

  /// Waits for the running answer. Used by tests.
  func finish() async { await task?.value }

  /// What the model gets: the latest messages with text, starting with one from the user.
  nonisolated static func history(_ messages: [ChatMessage]) -> [ChatTurn] {
    messages
      .filter { !$0.text.isEmpty }
      .suffix(historyLimit)
      .drop { $0.role == .assistant }
      .map { ChatTurn(role: $0.role, content: $0.text) }
  }

  // MARK: - Private

  private func run(_ history: [ChatTurn], role: ModelRole, models: [Model], answerID: UUID) async {
    guard let model = role.model(chosen: settings.model(for: role), in: models) else {
      update(answerID) { $0.status = .failed(.noModel) }

      return
    }

    let clock = ContinuousClock()
    let start = clock.now
    var firstText: Duration?
    var outcome: ChatMessage.Status = .done
    let isSpoken = settings.speaksTypedAnswers

    if isSpoken { speaker.begin(settings.language) }

    do {
      let request = ModelRequest(
        model: model.slug,
        instructions: Instructions.text(persona: persona.prompt, language: settings.language, now: .now),
        input: history, effort: settings.effort(for: role))
      try await client.answer(request) { piece in
        if firstText == nil { firstText = start.duration(to: clock.now) }

        if isSpoken { speaker.add(piece) }

        update(answerID) {
          $0.text += piece
          $0.status = .writing
        }
      }
    } catch {
      outcome = Self.status(for: error)
    }

    if isSpoken { speaker.end() }

    update(answerID) { $0.status = outcome }
    log.add(
      RequestLog.Entry(
        date: .now, model: model.displayName, role: role, firstText: firstText,
        total: start.duration(to: clock.now), isSuccess: outcome == .done))
  }

  private static func status(for error: Error) -> ChatMessage.Status {
    if error is CancellationError || (error as? URLError)?.code == .cancelled { return .stopped }

    return .failed(error as? BrainError ?? .network)
  }

  private func update(_ id: UUID, _ change: (inout ChatMessage) -> Void) {
    guard let index = messages.lastIndex(where: { $0.id == id }) else { return }

    change(&messages[index])
  }
}
