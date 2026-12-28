import Foundation
import FoundationModels

/// What user wants, as the small model of the phone understands it.
nonisolated enum LocalKind: String, CaseIterable, Sendable {
  case on, off, open, close, addTask, finishTask, deleteTask, moveTask, readTasks, setTimer, cancelTimer, readTimers
  case setReminder, cancelReminder, readReminders
  /// Something to look up: weather, prices, the state of a device.
  case lookup
  /// Something to think about.
  case talk
}

nonisolated struct LocalStep: Equatable, Sendable {
  let kind: LocalKind
  var what = ""
  var when = ""
}

/// Sorts a request on the phone, without the network.
nonisolated protocol LocalSorting: Sendable {
  /// Loads the model ahead of a request.
  func prepare() async
  /// `nil` when there is no model or it has failed. `isQuestion`: only the kind is of interest, which is twice as fast.
  func sort(_ text: String, isQuestion: Bool) async -> [LocalStep]?
}

/// Apple's model on this phone. It sorts well and copies words well (0.6-1.5 s on an iPhone 16 Pro Max), but it mixes up
/// "on" and "off" now and then and does not notice a "not". So nothing it says is done without `LocalRequest`.
actor AppleSorter: LocalSorting {
  @Generable
  fileprivate enum Kind: String {
    case on, off, open, close, addTask, finishTask, deleteTask, moveTask, readTasks, setTimer, cancelTimer, readTimers
    case setReminder, cancelReminder, readReminders, lookup, talk
  }

  @Generable
  fileprivate struct Step {
    let kind: Kind
    @Guide(description: "What it is about, words copied from the request, or empty")
    let what: String
    @Guide(description: "Day, time or length, words copied from the request, or empty")
    let when: String
  }

  @Generable
  fileprivate struct Plan {
    @Guide(description: "One step for each thing user wants", .count(1...4))
    let steps: [Step]
  }

  private var session: LanguageModelSession?

  /// Longer than this nobody commands a home, and a slow phone must not hold up the answer.
  private static let longest = 220
  private static let limit = Duration.seconds(4)

  static let instructions = """
    You sort what a user says to a voice assistant at home. The user speaks Russian or English. Think in English. Do \
    not answer the user, only sort.

    Kinds:
    on, off, open, close: a command to switch or move a device now
    addTask: write something down that has to be done or bought
    finishTask: a task has been done
    deleteTask: remove a task without doing it
    moveTask: a task gets another day
    readTasks: a question about the to-do list
    setTimer, cancelTimer, readTimers: a countdown
    setReminder: the user asks to be reminded («напомни»)
    cancelReminder, readReminders: about reminders
    lookup: questions about the weather, prices, the time, the state of a device, and commands to a device with a \
    number, a delay, a condition or a "not"
    talk: all the rest: advice, facts, jokes, feelings, how to do something. When unsure, talk

    Copy the words of the user in the language of the user. Never add anything the user has not said.

    Examples:
    «выключи лампу» → off, what "лампу"
    «открой окно и включи лампу» → open, what "окно"; on, what "лампу"
    «запиши на среду купить сыр и позвонить маме» → addTask "купить сыр" when "на среду"; addTask "позвонить маме" \
    when "на среду"
    «засеки 7 минут» → setTimer, what "", when "7 минут"
    "remind me on Monday at ten to call mum" → setReminder "call mum" when "on Monday at ten"
    «напомни завтра в семь про поезд» → setReminder "поезд" when "завтра в семь"
    «открыто ли окно» → lookup
    «включи обогреватель через час» → lookup
    «я открыл окно» → talk
    «как включить блютус» → talk
    """

  func prepare() async {
    guard session == nil, SystemLanguageModel.default.isAvailable else { return }

    // The usual guardrails refuse a plain command now and then.
    let session = LanguageModelSession(
      model: SystemLanguageModel(guardrails: .permissiveContentTransformations), instructions: Self.instructions)
    session.prewarm()
    self.session = session
  }

  func sort(_ text: String, isQuestion: Bool) async -> [LocalStep]? {
    guard text.count <= Self.longest else { return nil }

    await prepare()

    guard let session else { return nil }

    // Every request by itself: what was said before must not change it.
    self.session = nil

    do {
      let steps = try await Deadline.run(Self.limit) {
        isQuestion ? try await Self.kind(of: text, session) : try await Self.read(text, session)
      }

      if steps == nil { Trace.note("local", "too slow") }

      return steps
    } catch {
      Trace.note("local", "error: \(error)")

      return nil
    }
  }

  // MARK: - Private

  private static func kind(of text: String, _ session: LanguageModelSession) async throws -> [LocalStep] {
    let options = GenerationOptions(samplingMode: .greedy, maximumResponseTokens: 20)
    let kind = try await session.respond(to: text, generating: Kind.self, options: options).content

    return [LocalStep(kind: LocalKind(rawValue: kind.rawValue) ?? .talk)]
  }

  /// Most of the time goes into the words. For what the phone cannot do itself the first kind is enough.
  private static func read(_ text: String, _ session: LanguageModelSession) async throws -> [LocalStep] {
    let options = GenerationOptions(samplingMode: .greedy, maximumResponseTokens: 200)
    var steps: [LocalStep] = []

    for try await snapshot in session.streamResponse(to: text, generating: Plan.self, options: options) {
      let found = snapshot.content.steps ?? []

      if let first = found.first?.kind, first == .talk || first == .lookup {
        return [LocalStep(kind: LocalKind(rawValue: first.rawValue) ?? .talk)]
      }

      steps = found.compactMap { step in
        step.kind.flatMap { LocalKind(rawValue: $0.rawValue) }
          .map { LocalStep(kind: $0, what: step.what ?? "", when: step.when ?? "") }
      }
    }

    return steps
  }
}
