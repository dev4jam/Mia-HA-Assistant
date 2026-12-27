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
  /// What one answer has collected so far.
  private struct Run {
    var role: ModelRole
    var model = "-"
    var input: [InputItem]
    var actions: [String] = []
  }

  // MARK: - Properties

  private(set) var messages: [ChatMessage]
  private(set) var isAnswering = false

  @ObservationIgnored private let client: ResponsesClient
  @ObservationIgnored private let settings: AppSettings
  @ObservationIgnored private let log: RequestLog
  @ObservationIgnored private let persona: Persona
  @ObservationIgnored private let speaker: Speaking
  @ObservationIgnored private let tools: ToolRunner
  @ObservationIgnored private let home: HomeAssistant
  @ObservationIgnored private let alerts: () -> String
  @ObservationIgnored private var task: Task<Void, Never>?

  /// Older messages are not sent, which keeps answers quick.
  private nonisolated static let historyLimit = 20
  /// A model that keeps calling tools is stopped here.
  private static let maxRounds = 8

  // MARK: - Initialization

  init(
    client: ResponsesClient, settings: AppSettings, log: RequestLog, persona: Persona, speaker: Speaking,
    tools: ToolRunner, home: HomeAssistant, alerts: @escaping () -> String = { "" },
    messages: [ChatMessage] = []
  ) {
    self.client = client
    self.settings = settings
    self.log = log
    self.persona = persona
    self.speaker = speaker
    self.tools = tools
    self.home = home
    self.alerts = alerts
    self.messages = messages
  }

  // MARK: - Interface

  /// `isSpoken` answers aloud, whatever the setting for typed messages says.
  func send(_ text: String, to role: ModelRole, models: [Model], isSpoken: Bool? = nil) {
    let text = text.trimmingCharacters(in: .whitespacesAndNewlines)

    guard !text.isEmpty, !isAnswering else { return }

    messages.append(ChatMessage(role: .user, text: text))
    let answer = ChatMessage(role: .assistant, status: .waiting)
    let history = Self.history(messages)
    messages.append(answer)
    isAnswering = true

    let isSpoken = isSpoken ?? settings.speaksTypedAnswers
    task = Task {
      await run(history, role: role, models: models, answerID: answer.id, isSpoken: isSpoken)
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
    tools.forget()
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

  private func run(_ history: [ChatTurn], role: ModelRole, models: [Model], answerID: UUID, isSpoken: Bool) async {
    let clock = ContinuousClock()
    let start = clock.now
    var run = Run(role: role, input: history.map(InputItem.message))
    var firstText: Duration?
    var outcome: ChatMessage.Status = .done

    if isSpoken { speaker.begin(settings.language) }

    do {
      let say = { (piece: String) in
        if firstText == nil { firstText = start.duration(to: clock.now) }

        if isSpoken { self.speaker.add(piece) }

        self.update(answerID) {
          $0.text += piece
          $0.status = .writing
        }
      }
      var isComplete = false

      if let text = history.last?.content, let answer = await tools.answer(text) {
        run.input.append(.message(ChatTurn(role: .user, content: answer.output)))
        run.actions += [answer.action].compactMap(\.self)

        if let confirmation = answer.confirmation {
          say(confirmation)
          isComplete = true
        }
      }

      if !isComplete { await home.refresh() }

      for _ in 0..<Self.maxRounds where !isComplete {
        isComplete = try await round(&run, models: models, onText: say) {
          if isSpoken { speaker.add(Strings.Speech(settings.language).filler + " ") }
        }
      }

      if !isComplete { throw BrainError.interrupted }
    } catch {
      outcome = Self.status(for: error)
    }

    if isSpoken { speaker.end() }

    update(answerID) { $0.status = outcome }
    log.add(
      RequestLog.Entry(
        date: .now, model: run.model, role: run.role, firstText: firstText,
        total: start.duration(to: clock.now), isSuccess: outcome == .done,
        actions: run.actions.isEmpty ? nil : run.actions))
  }

  /// One answer of a model and the tools it asks for. Returns `true` when nothing is left to do.
  private func round(
    _ run: inout Run, models: [Model], onText: (String) -> Void, onExpert: () -> Void
  ) async throws -> Bool {
    guard let model = run.role.model(chosen: settings.model(for: run.role), in: models) else {
      throw BrainError.noModel
    }

    run.model = model.displayName
    let groups = run.role == .expert ? tools.groups.map(Self.withoutExpert) : tools.groups
    let request = ModelRequest(
      model: model.slug,
      instructions: Instructions.text(
        persona: persona.prompt, manner: settings.manner, devices: home.devices, alerts: alerts(),
        language: settings.language, now: .now),
      input: run.input,
      tools: RequestTools.json(groups.filter { !$0.tools.isEmpty }, hasWebSearch: settings.usesWebSearch),
      effort: settings.effort(for: run.role))
    let calls = try await client.answer(request, onText: onText)

    if run.role == .fast, calls.contains(where: { $0.name == ExpertTool.name }) {
      run.role = .expert
      onExpert()

      return false
    }

    var confirmations: [String] = []
    var needsAnswer = false

    for call in calls {
      try Task.checkCancellation()
      let result = await tools.run(call)
      run.input += [.call(call), .output(id: call.id, text: result.output)]
      run.actions += [result.action].compactMap(\.self)

      if let confirmation = result.confirmation {
        if !confirmations.contains(confirmation) { confirmations.append(confirmation) }
      } else {
        needsAnswer = true
      }
    }

    if needsAnswer { return false }

    // Everything has worked, and the model has already said how to put it.
    if !confirmations.isEmpty { onText(confirmations.joined(separator: " ")) }

    return true
  }

  private nonisolated static func withoutExpert(_ group: ToolGroup) -> ToolGroup {
    ToolGroup(name: group.name, summary: group.summary, tools: group.tools.filter { $0.name != ExpertTool.name })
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
