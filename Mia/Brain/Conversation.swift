import Foundation
import Observation

nonisolated struct ChatMessage: Identifiable, Equatable, Sendable {
  enum Status: Equatable { case waiting, writing, done, failed(BrainError), stopped }

  let id: UUID
  let role: ChatTurn.Role
  var text: String
  var status: Status
  /// The text without what must stay on the phone. `nil` when all of it may be sent.
  var shared: String?

  init(id: UUID = UUID(), role: ChatTurn.Role, text: String = "", status: Status = .done) {
    self.id = id
    self.role = role
    self.text = text
    self.status = status
  }

  mutating func add(_ piece: String) {
    if let shared { self.shared = shared + piece }

    text += piece
  }

  /// `instead` is what a model reads in this place. With nothing there it would take the question for an open one and
  /// do it again.
  mutating func add(secret: String, instead: String) {
    shared = (shared ?? text) + instead
    text += secret
  }

  /// What a model may see.
  var forModel: String { shared ?? text }
}

/// The current conversation and the request that is running in it.
@Observable
final class Conversation {
  /// What stays the same for a model from its first request to its answer. Claude checks this.
  private struct Frame {
    let model: Model
    let instructions: Instructions.Parts
    let groups: [ToolGroup]
  }

  /// What one answer has collected so far.
  private struct Run {
    var role: ModelRole
    var model = "-"
    var input: [InputItem]
    var actions: [String] = []
    var frame: Frame?
  }

  // MARK: - Properties

  private(set) var messages: [ChatMessage]
  private(set) var isAnswering = false
  /// The language of the running or the latest answer: the one of the question.
  @ObservationIgnored private(set) var language: ConversationLanguage

  @ObservationIgnored private let client: any ModelClient
  @ObservationIgnored private let settings: AppSettings
  @ObservationIgnored private let log: RequestLog
  @ObservationIgnored private let persona: Persona
  @ObservationIgnored private let speaker: Speaking
  @ObservationIgnored private let tools: ToolRunner
  @ObservationIgnored private let home: HomeService
  @ObservationIgnored private let alerts: () -> String
  @ObservationIgnored private let whereabouts: () -> String?
  /// What the phone can do by itself. Without it everything goes to a model.
  @ObservationIgnored private let local: LocalBrain?
  @ObservationIgnored private let fillers = Fillers()
  @ObservationIgnored private var task: Task<Void, Never>?

  /// Older messages are not sent, which keeps answers quick.
  private nonisolated static let historyLimit = 20
  /// A model that keeps calling tools is stopped here.
  private static let maxRounds = 8

  // MARK: - Initialization

  init(
    client: any ModelClient, settings: AppSettings, log: RequestLog, persona: Persona, speaker: Speaking,
    tools: ToolRunner, home: HomeService, alerts: @escaping () -> String = { "" },
    whereabouts: @escaping () -> String? = { nil }, local: LocalBrain? = nil,
    messages: [ChatMessage] = []
  ) {
    self.client = client
    self.settings = settings
    language = settings.language
    self.log = log
    self.persona = persona
    self.speaker = speaker
    self.tools = tools
    self.home = home
    self.alerts = alerts
    self.whereabouts = whereabouts
    self.local = local
    self.messages = messages
  }

  #if DEBUG
    /// Only for the running app, not for tests and labs.
    @ObservationIgnored var journal: DialogJournal?
  #endif

  // MARK: - Interface

  /// `isSpoken` answers aloud, whatever the setting for typed messages says.
  func send(_ text: String, to role: ModelRole, models: [Model], isSpoken: Bool? = nil) {
    let text = text.trimmingCharacters(in: .whitespacesAndNewlines)

    guard !text.isEmpty, !isAnswering else { return }

    messages.append(ChatMessage(role: .user, text: text))
    let answer = ChatMessage(role: .assistant, status: .waiting)
    let history = Self.history(messages)
    language =
      messages.lazy.reversed().filter { $0.role == .user }.compactMap { ConversationLanguage.of($0.text) }.first
      ?? settings.language
    messages.append(answer)
    isAnswering = true

    let isSpoken = isSpoken ?? settings.speaksTypedAnswers
    task = Task {
      await Steps.$current.withValue(Steps()) {
        await Said.$words.withValue(Said.words(in: history)) {
          await ConversationLanguage.$current.withValue(language) {
            await run(history, role: role, models: models, answerID: answer.id, isSpoken: isSpoken)
          }
        }
      }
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
      .map { ChatTurn(role: $0.role, content: $0.forModel) }
  }

  // MARK: - Private

  private func run(_ history: [ChatTurn], role: ModelRole, models: [Model], answerID: UUID, isSpoken: Bool) async {
    let clock = ContinuousClock()
    let start = clock.now
    var run = Run(role: role, input: history.map(InputItem.message))
    var firstText: Duration?
    var outcome: ChatMessage.Status = .done

    Trace.note("asked", "\(isSpoken ? "aloud" : "typed"), \(role): \(history.last?.content ?? "")")

    if isSpoken { speaker.begin(language) }

    do {
      let put = { (change: (inout ChatMessage) -> Void) in
        self.update(answerID) {
          change(&$0)
          $0.status = .writing
        }
      }
      let say = { (piece: String) in
        if firstText == nil { firstText = start.duration(to: clock.now) }
        if isSpoken { self.speaker.add(piece) }
        put { $0.add(piece) }
      }
      let whisper = { (secret: String) in
        if firstText == nil { firstText = start.duration(to: clock.now) }
        if isSpoken { self.speaker.add(secret) }
        let instead = Strings.Speech(self.language).appleShared + " "
        put { $0.add(secret: secret, instead: instead) }
      }
      var isComplete = false

      if let text = history.last?.content, let answer = await tools.answer(text) {
        run.input.append(.message(ChatTurn(role: .user, content: answer.output)))
        run.actions += [answer.action].compactMap(\.self)

        if let secret = answer.secret { whisper(secret) }

        if let confirmation = answer.confirmation { say(confirmation) }

        isComplete = answer.confirmation != nil || (answer.secret != nil && Consent.isAll(of: text))
      }

      if !isComplete, let text = history.last?.content, let said = local?.runPomodoro(text, language) {
        run.actions.append("pomodoro")
        say(said)
        isComplete = true
      }

      if !isComplete, let question = missing(in: history) {
        say(question)
        isComplete = true
      }

      if !isComplete { await waitForHome() }

      if !isComplete, let text = history.last?.content, let call = home.command(in: text, language) {
        let result = await Steps.measure(call.name) { await tools.run(call) }
        run.input += [.call(call), .output(id: call.id, text: result.output)]
        run.actions += [result.action].compactMap(\.self)

        // When it has not worked, the model sees what was tried and explains it.
        if let confirmation = result.confirmation {
          say(confirmation)
          isComplete = true
        }
      }

      if !isComplete, role == .fast { isComplete = await runLocally(&run, history, onText: say) }

      // The user hears at once that this takes a while.
      if !isComplete, isSpoken { speaker.add(fillers.next(isLookup: run.role == .fast, language) + " ") }

      for _ in 0..<Self.maxRounds where !isComplete {
        isComplete = try await round(&run, models: models, onText: say, onSecret: whisper)
      }

      if !isComplete { throw BrainError.interrupted }
    } catch {
      outcome = Self.status(for: error)
    }

    if isSpoken {
      speaker.end()
      // For the next request, while this answer is being said.
      if let local { Task { await local.prepare() } }
    }

    Trace.note("answer", "\(outcome): \(messages.last { $0.id == answerID }?.text ?? "")")
    Trace.note("answer", "steps: \(Steps.current?.list.joined(separator: ", ") ?? "")")
    update(answerID) { $0.status = outcome }
    #if DEBUG
      journal?.add(asked: history.last?.content ?? "", answer: messages.last { $0.id == answerID }, input: run.input)
    #endif
    log.add(
      RequestLog.Entry(
        date: .now, model: run.model, role: run.role, firstText: firstText,
        total: start.duration(to: clock.now), isSuccess: outcome == .done,
        actions: run.actions.isEmpty ? nil : run.actions, steps: Steps.current?.list))
  }

  /// Does on the phone what the phone understands in full. Otherwise it chooses the model: measured on 28.12.2026, the
  /// fast one looks things up 2-5 s sooner, but a question it only hands over, which costs 2 s.
  private func runLocally(_ run: inout Run, _ history: [ChatTurn], onText: (String) -> Void) async -> Bool {
    guard let local, let text = history.last?.content else { return false }

    // An answer to a question of Mia means nothing by itself.
    if history.dropLast().last?.content.hasSuffix("?") == true {
      run.role = .expert

      return false
    }

    switch await Steps.measure("local", { await local.understand(text, language) }) {
    case .unknown, .lookup: return false
    case .hard:
      run.role = .expert

      return false
    case .say(let text):
      onText(text)

      return true
    case .calls(let calls):
      var confirmations: [String] = []

      for call in calls {
        let result = await Steps.measure(call.name) { await tools.run(call) }
        run.input += [.call(call), .output(id: call.id, text: result.output)]
        run.actions += [result.action].compactMap(\.self)

        // The model sees what was done and what was not, and goes on from there.
        guard let confirmation = result.confirmation else {
          run.role = .expert

          return false
        }

        if !confirmations.contains(confirmation) { confirmations.append(confirmation) }
      }

      onText(confirmations.joined(separator: " "))

      return true
    }
  }

  /// Asks at once for what a request lacks. After a question of Mia the words may be the answer to it.
  private func missing(in history: [ChatTurn]) -> String? {
    guard let text = history.last?.content, let kind = OpenRequest.kind(of: text),
      history.dropLast().last?.content.hasSuffix("?") != true
    else { return nil }

    return Strings.Speech(language).question(kind)
  }

  /// One answer of a model and the tools it asks for. Returns `true` when nothing is left to do.
  private func round(
    _ run: inout Run, models: [Model], onText: (String) -> Void, onSecret: (String) -> Void
  ) async throws -> Bool {
    let frame = try run.frame ?? frame(for: run.role, models)
    run.frame = frame
    run.model = frame.model.displayName
    let question = Question(
      model: frame.model, instructions: frame.instructions, input: run.input, groups: frame.groups,
      hasWebSearch: settings.usesWebSearch, effort: settings.effort(for: run.role),
      silence: run.role == .fast ? 30 : 120)
    let reply = try await Steps.measure("answer") { try await client.answer(question, onText: onText) }
    let calls = reply.calls

    if run.role == .fast, calls.contains(where: { $0.name == ExpertTool.name }) {
      run.role = .expert
      run.frame = nil
      run.input.removeAll(where: \.isThought)

      return false
    }

    if !reply.blocks.isEmpty { run.input.append(.thought(model: frame.model.slug, blocks: reply.blocks)) }

    var confirmations: [String] = []
    var secrets: [String] = []
    var needsAnswer = reply.isPaused

    for call in calls {
      try Task.checkCancellation()
      let result = await Steps.measure(call.name) { await tools.run(call) }
      run.input += [.call(call), .output(id: call.id, text: result.output)]
      run.actions += [result.action].compactMap(\.self)

      if let secret = result.secret {
        if !secrets.contains(secret) { secrets.append(secret) }
      } else if let confirmation = result.confirmation {
        if !confirmations.contains(confirmation) { confirmations.append(confirmation) }
      } else {
        needsAnswer = true
      }
    }

    if !secrets.isEmpty { onSecret(secrets.joined(separator: " ") + (needsAnswer ? " " : "")) }

    if needsAnswer { return false }

    // Everything has worked, and the model has already said how to put it.
    if !confirmations.isEmpty { onText((secrets.isEmpty ? "" : " ") + confirmations.joined(separator: " ")) }

    return true
  }

  /// The list of devices is kept up to date elsewhere. Only right after the start there may be none yet.
  private func waitForHome() async {
    guard home.prompt.isEmpty else { return }

    let loading = Task { await home.refresh() }
    await Steps.measure("home") { _ = try? await Deadline.run(.seconds(3)) { await loading.value } }
  }

  private func frame(for role: ModelRole, _ models: [Model]) throws(BrainError) -> Frame {
    guard let model = role.model(chosen: settings.model(for: role), in: models) else { throw .noModel }

    let groups = role == .expert ? tools.groups.map(Self.withoutExpert) : tools.groups

    return Frame(
      model: model,
      instructions: Instructions.parts(
        persona: persona.prompt, manner: settings.manner, home: home.prompt, alerts: alerts(),
        whereabouts: whereabouts() ?? "", language: language, now: .now),
      groups: groups.filter { !$0.tools.isEmpty })
  }

  private nonisolated static func withoutExpert(_ group: ToolGroup) -> ToolGroup {
    ToolGroup(name: group.name, summary: group.summary, tools: group.tools.filter { $0.name != ExpertTool.name })
  }

  private static func status(for error: Error) -> ChatMessage.Status {
    Trace.note("answer", "error: \(error)")

    if error is CancellationError || (error as? URLError)?.code == .cancelled { return .stopped }

    return .failed(error as? BrainError ?? .network)
  }

  private func update(_ id: UUID, _ change: (inout ChatMessage) -> Void) {
    guard let index = messages.lastIndex(where: { $0.id == id }) else { return }

    change(&messages[index])
  }
}
