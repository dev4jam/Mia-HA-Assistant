import Foundation
import Observation

/// The spoken conversation: waits for the trigger, hears a phrase, lets it be answered and listens for more.
@Observable
final class Talk {
  enum Phase: Equatable {
    case off
    /// Only «Эй, Мия» counts.
    case waiting
    case listening
    case answering
    /// A timer or a reminder is due: Mia says it again and again and listens in between.
    case ringing
  }

  /// What rings. `text` is `nil` when there is nothing left to say.
  struct Bell {
    var text: () -> String? = { nil }
    /// How long it goes on when nobody answers.
    var time: () -> TimeInterval = { 0 }
    /// Returns when the sound and the words are over.
    var ring: (String) async -> Void = { _ in }
    var silence: () -> Void = {}
  }

  struct Pace {
    var phrase = PhraseTracker.Timing()
    var tick = Duration.milliseconds(150)
    /// How long Mia listens for "stop" before she rings again.
    var bellPause: Double = 3.5
    /// Recognition starts afresh after this time without a call.
    var renewal: Double = 600
    /// Waiting times after failures in a row. The last one repeats.
    var retries: [Duration] = [.seconds(1), .seconds(3), .seconds(10), .seconds(30)]
  }

  private enum Outcome: Equatable {
    case phrase(String, isCalled: Bool)
    case silence
    case renewal
    case failure(EarError)
    case stopped
  }

  private enum Signal {
    case heard(Heard)
    case tick
    case failed(EarError)
  }

  // MARK: - Properties

  private(set) var phase = Phase.off
  /// What the user is saying or has just said.
  private(set) var words = ""
  /// Why Mia does not hear, until she hears again.
  private(set) var problem: EarError?
  private(set) var failures = 0
  private(set) var renewals = 0

  @ObservationIgnored private let ear: Listening
  @ObservationIgnored private let pace: Pace
  @ObservationIgnored private let language: () -> ConversationLanguage
  @ObservationIgnored private let hints: () -> [String]
  @ObservationIgnored private let answer: (String) async -> Bool
  @ObservationIgnored private let interrupt: () -> Void
  @ObservationIgnored private let onQuiet: () -> Void
  @ObservationIgnored private let bell: Bell
  @ObservationIgnored private var task: Task<Void, Never>?

  // MARK: - Initialization

  /// `answer` returns when the answer has been said, `false` when there is none. `onQuiet` marks the end of
  /// a conversation.
  init(
    ear: Listening, pace: Pace = Pace(), language: @escaping () -> ConversationLanguage,
    hints: @escaping () -> [String] = { [] }, answer: @escaping (String) async -> Bool,
    interrupt: @escaping () -> Void, onQuiet: @escaping () -> Void, bell: Bell = Bell()
  ) {
    self.ear = ear
    self.pace = pace
    self.language = language
    self.hints = hints
    self.answer = answer
    self.interrupt = interrupt
    self.onQuiet = onQuiet
    self.bell = bell
  }

  // MARK: - Interface

  func start() {
    guard phase == .off else { return }

    run(.waiting)
  }

  func stop() {
    let wasAnswering = phase == .answering
    let wasRinging = phase == .ringing
    task?.cancel()
    task = nil
    phase = .off
    words = ""

    if wasAnswering || wasRinging { interrupt() }

    if wasRinging { bell.silence() }

    onQuiet()
  }

  /// Something is due. A phrase or an answer is not cut off: it rings right after.
  func ring() {
    if phase == .waiting || (phase == .listening && words.isEmpty) { run(.waiting) }
  }

  /// Interrupts an answer, starts listening without the trigger, or stops listening.
  func tap() {
    switch phase {
    case .off: start()
    case .waiting: run(.listening)
    case .listening:
      onQuiet()
      run(.waiting)
    case .answering:
      interrupt()
      onQuiet()
      run(.listening)
    case .ringing:
      interrupt()
      bell.silence()
      run(.waiting)
    }
  }

  // MARK: - Private

  private func run(_ mode: PhraseTracker.Mode) {
    task?.cancel()
    phase = mode == .waiting ? .waiting : .listening
    words = ""
    task = Task { await converse(mode) }
  }

  private func converse(_ first: PhraseTracker.Mode) async {
    var mode = first
    var failuresInARow = 0

    while !Task.isCancelled {
      var asked: String?

      if bell.text() != nil {
        asked = await ringUntilHeard()

        guard !Task.isCancelled else { return }

        mode = .waiting
      }

      phase = mode == .waiting ? .waiting : .listening
      words = ""
      let outcome = if let asked { Outcome.phrase(asked, isCalled: true) } else { await hear(mode) }

      guard !Task.isCancelled else { return }

      if case .failure = outcome {} else { failuresInARow = 0 }

      switch outcome {
      case .phrase(let text, _) where Goodbye.isAll(of: text):
        mode = .waiting
      case .phrase(let text, _):
        phase = .answering
        words = text
        let isAnswered = await answer(text)
        mode = isAnswered ? .listening : .waiting
      case .silence:
        mode = .waiting
      case .renewal:
        renewals += 1
        mode = .waiting
      case .failure(let error):
        problem = error
        failures += 1

        guard error.isTemporary, let last = pace.retries.last else {
          phase = .off
          onQuiet()

          return
        }

        try? await Task.sleep(for: failuresInARow < pace.retries.count ? pace.retries[failuresInARow] : last)
        failuresInARow += 1
        mode = .waiting
      case .stopped:
        return
      }

      guard !Task.isCancelled else { return }

      if mode == .waiting { onQuiet() }
    }
  }

  /// Rings until somebody says "stop", taps, or the time is up. Other talk in the room does not count, but a new
  /// request does: it is returned.
  private func ringUntilHeard() async -> String? {
    let clock = ContinuousClock()
    let end = clock.now + .seconds(bell.time())
    var asked: String?

    while asked == nil, !Task.isCancelled, let text = bell.text() {
      phase = .ringing
      words = ""
      await bell.ring(text)

      guard !Task.isCancelled, clock.now < end else { break }

      switch await hear(.listening, patience: pace.bellPause) {
      case .phrase(let text, _) where Goodbye.silencesABell(text): bell.silence()
      case .phrase(let text, isCalled: true):
        bell.silence()
        asked = text
      case .failure: try? await Task.sleep(for: .seconds(pace.bellPause))
      default: break
      }
    }

    // After a tap the next conversation already runs, and what rings then is not for this one to end.
    if !Task.isCancelled { bell.silence() }

    return asked
  }

  /// Listens until something has to be done.
  private func hear(_ mode: PhraseTracker.Mode, patience: Double? = nil) async -> Outcome {
    let clock = ContinuousClock()
    let start = clock.now
    let now = { start.duration(to: clock.now) / .seconds(1) }
    var timing = pace.phrase

    if let patience { timing.patience = patience }

    var tracker = PhraseTracker(mode: mode, now: 0, timing: timing)
    let (signals, continuation) = AsyncStream.makeStream(of: Signal.self)
    let heard = ear.listen(language(), hints: hints())
    let reading = Task {
      do {
        for try await piece in heard { continuation.yield(.heard(piece)) }

        continuation.yield(.failed(.failed))
      } catch {
        continuation.yield(.failed(error as? EarError ?? .failed))
      }
    }
    let ticking = Task { [pace] in
      while !Task.isCancelled {
        try? await Task.sleep(for: pace.tick)
        continuation.yield(.tick)
      }
    }
    defer {
      reading.cancel()
      ticking.cancel()
      continuation.finish()
    }

    for await signal in signals {
      switch signal {
      case .heard(let piece):
        problem = nil

        for event in tracker.hear(piece, now: now()) {
          if event == .called { phase = .listening }

          if case .partial(let text) = event { words = text }
        }
      case .tick:
        switch tracker.tick(now: now()) {
        case .phrase(let text): return .phrase(text, isCalled: tracker.isCalled)
        case .silence: return .silence
        default: break
        }

        if tracker.mode == .waiting, now() > pace.renewal { return .renewal }
      case .failed(let error):
        return .failure(error)
      }
    }

    return .stopped
  }
}

nonisolated extension EarError {
  /// Worth another try without the user doing something.
  var isTemporary: Bool {
    switch self {
    case .noSound, .failed, .noSpeechFiles: true
    case .noMicrophone, .languageNotSupported: false
    }
  }
}

/// Words that end a conversation without asking a model.
nonisolated enum Goodbye {
  private static let words: Set = [
    "стоп", "хватит", "спасибо", "отмена", "всё", "все", "мия", "stop", "thanks", "thank", "you", "mia", "cancel",
  ]
  private static let empty: Set = ["мия", "mia", "you"]

  /// Enough to stop a bell, but in a conversation «выключи» may mean the light.
  private static let heard: Set = [
    "выключи", "выключай", "отключи", "слышу", "понял", "поняла", "ладно", "хорошо", "окей", "иду", "off", "ok", "okay",
    "enough",
  ]

  static func silencesABell(_ text: String) -> Bool {
    let said = text.lowercased().split { !$0.isLetter }.map(String.init)

    return isAll(of: text)
      || (said.count <= 4 && said.contains(where: heard.contains)
        && said.allSatisfy { heard.contains($0) || words.contains($0) })
  }

  static func isAll(of text: String) -> Bool {
    let said = text.lowercased().split { !$0.isLetter }.map(String.init)

    return !said.isEmpty && said.count <= 4 && said.allSatisfy(words.contains) && !said.allSatisfy(empty.contains)
  }
}
