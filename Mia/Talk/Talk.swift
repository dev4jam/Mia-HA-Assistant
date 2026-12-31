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
    /// Returns when the sound and the words are over. Without words only the bell.
    var ring: (String?) async -> Void = { _ in }
    var silence: () -> Void = {}
  }

  struct Pace {
    var phrase = PhraseTracker.Timing()
    var tick = Duration.milliseconds(150)
    /// Between two writings of a phrase that is being said.
    var writing = Duration.milliseconds(250)
    /// The quiet between two bells.
    var bellPause: Double = 2.5
    var bellDelay = Duration.milliseconds(400)
    /// Recognition starts afresh after this time without a call.
    var renewal: Double = 600
    /// Waiting times after failures in a row. The last one repeats.
    var retries: [Duration] = [.seconds(1), .seconds(3), .seconds(10), .seconds(30)]
  }

  private enum Outcome: Equatable {
    case phrase(String, isCalled: Bool)
    case silence
    case bellStopped
    case renewal
    case failure(EarError)
    case stopped
  }

  private enum Signal {
    case heard(Heard)
    case tick
    /// The text and when its sound was taken. No text: the writer does not work.
    case written(String?, Double)
    case failed(EarError)
  }

  // MARK: - Properties

  private(set) var phase = Phase.off {
    didSet { if phase != oldValue { Trace.note("talk", "\(phase)") } }
  }
  /// What the user is saying or has just said.
  private(set) var words = "" {
    didSet { if words != oldValue, !words.isEmpty { Trace.note("hears", words) } }
  }
  /// Why Mia does not hear, until she hears again.
  private(set) var problem: EarError?
  private(set) var failures = 0
  private(set) var renewals = 0
  /// How often the trigger was heard. More than the user has called means false ones.
  private(set) var calls = 0

  @ObservationIgnored private let ear: Listening
  @ObservationIgnored private let writer: Writing?
  @ObservationIgnored private let pace: Pace
  @ObservationIgnored private let language: () -> ConversationLanguage
  @ObservationIgnored private let hints: () -> [String]
  @ObservationIgnored private let answer: (String) async -> Bool
  @ObservationIgnored private let isAsking: () -> Bool
  @ObservationIgnored private let interrupt: () -> Void
  @ObservationIgnored private let cue: () -> Void
  @ObservationIgnored private let onQuiet: () -> Void
  @ObservationIgnored private let bell: Bell
  @ObservationIgnored private var task: Task<Void, Never>?

  // MARK: - Initialization

  /// `answer` returns when the answer has been said, `false` when there is none. `cue` is the sound for "I am
  /// listening", it comes at once when the trigger is heard. `isAsking`: her last answer was a question. `onQuiet` marks the end of a conversation.
  init(
    ear: Listening, writer: Writing? = nil, pace: Pace = Pace(), language: @escaping () -> ConversationLanguage,
    hints: @escaping () -> [String] = { [] }, answer: @escaping (String) async -> Bool,
    isAsking: @escaping () -> Bool = { false }, interrupt: @escaping () -> Void, cue: @escaping () -> Void = {},
    onQuiet: @escaping () -> Void, bell: Bell = Bell()
  ) {
    self.ear = ear
    self.writer = writer
    self.pace = pace
    self.language = language
    self.hints = hints
    self.answer = answer
    self.isAsking = isAsking
    self.interrupt = interrupt
    self.cue = cue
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

  /// The sound may be back, for example after a call. Without a problem nothing changes.
  func retry() {
    if problem != nil, phase == .waiting || phase == .listening { run(.waiting) }
  }

  #if DEBUG
    /// Shows this as if it was heard, for samples of the screen.
    func pretend(_ phase: Phase, _ words: String) {
      problem = nil
      self.phase = phase
      self.words = words
    }
  #endif

  /// Interrupts an answer, starts listening without the trigger, or stops listening.
  func tap() {
    switch phase {
    case .off: start()
    case .waiting:
      // The signal of a pomodoro may be speaking.
      interrupt()
      run(.listening)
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
        Trace.note("talk", "the end: \(text)")
        mode = .waiting
      case .phrase(let text, _) where Goodbye.isReceipt(text) && !isAsking():
        // Just human talk. She says and does nothing and goes on listening for a while.
        Trace.note("talk", "needs no answer: \(text)")
        mode = .listening
      case .phrase(let text, _):
        phase = .answering
        words = text
        let isAnswered = await answer(text)
        mode = isAnswered ? .listening : .waiting
      case .silence, .bellStopped:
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

  /// Rings until somebody says "stop", taps, or the time is up. Listens all the time, also while it rings. Other talk
  /// in the room does not count, but a new request does: it is returned.
  private func ringUntilHeard() async -> String? {
    let end = ContinuousClock.now + .seconds(bell.time())
    phase = .ringing
    words = ""
    let ringing = Task { await repeatBell(until: end) }
    defer { ringing.cancel() }
    var asked: String?
    var isOver = false

    while !isOver, !Task.isCancelled, ContinuousClock.now < end, bell.text() != nil {
      let outcome = await hear(.waiting, patience: pace.bellPause, bellEnd: end) { [interrupt] in
        ringing.cancel()
        interrupt()
      }

      switch outcome {
      case .phrase(let text, _):
        asked = Goodbye.silencesABell(text) ? nil : text
        isOver = true
      case .failure: try? await Task.sleep(for: .seconds(pace.bellPause))
      default: isOver = true
      }
    }

    // After a tap the next conversation already runs, and what rings then is not for this one to end.
    guard !Task.isCancelled else { return nil }

    ringing.cancel()
    interrupt()
    bell.silence()

    return asked
  }

  /// The words come at first, for something new and every fifth time. The bell alone leaves more quiet to be heard in.
  private func repeatBell(until end: ContinuousClock.Instant) async {
    var said: String?
    var count = 0
    // The microphone starts first: a change of the sound session would cut the bell off.
    try? await Task.sleep(for: pace.bellDelay)

    while !Task.isCancelled, ContinuousClock.now < end, let text = bell.text() {
      if text != said { count = 0 }

      said = text
      await bell.ring(count.isMultiple(of: 5) ? text : nil)
      count += 1
      try? await Task.sleep(for: .seconds(pace.bellPause))
    }
  }

  /// Listens until something has to be done. With `bellEnd` it also ends at that time or when somebody has had enough
  /// of the bell. `onCalled` comes at once when the trigger is heard.
  private func hear(
    _ mode: PhraseTracker.Mode, patience: Double? = nil, bellEnd: ContinuousClock.Instant? = nil,
    onCalled: () -> Void = {}
  ) async -> Outcome {
    let clock = ContinuousClock()
    let start = clock.now
    let now = { start.duration(to: clock.now) / .seconds(1) }
    var timing = pace.phrase

    if let patience { timing.patience = patience }

    let writer = writer?.isReady == true ? writer : nil
    var tracker = PhraseTracker(mode: mode, now: 0, timing: timing, isWritten: writer != nil)
    let (signals, continuation) = AsyncStream.makeStream(of: Signal.self)
    let heard = ear.listen(language(), hints: hints())
    let reading = Task {
      do {
        for try await piece in heard { continuation.yield(.heard(piece)) }

        continuation.yield(.failed(.failed))
      } catch {
        if !(error is CancellationError) { Trace.note("ear", "error: \(error)") }

        continuation.yield(.failed(error as? EarError ?? .failed))
      }
    }
    let ticking = Task { [pace] in
      while !Task.isCancelled {
        try? await Task.sleep(for: pace.tick)
        continuation.yield(.tick)
      }
    }
    var writing: Task<Void, Never>?
    let write = { [ear, pace] (start: Double) in
      guard let writer else { return }

      writing = Task {
        let phrase = PhraseWriter(writer, from: start, end: ear.soundEnd, sound: ear.sound)
        var last: String?

        while !Task.isCancelled {
          let time = now()
          let text = await phrase.text()
          continuation.yield(.written(text, time))

          if let text, text != last { Trace.note("writer", text) }

          last = text

          if text == nil { return }

          try? await Task.sleep(for: pace.writing)
        }
      }
    }

    if mode == .listening { write(0) }

    defer {
      reading.cancel()
      ticking.cancel()
      writing?.cancel()
      continuation.finish()
    }

    for await signal in signals {
      switch signal {
      case .heard(let piece):
        problem = nil

        // What is said before the trigger stays out of the log.
        if tracker.mode == .listening { Trace.note("phone", piece.text) }

        for event in tracker.hear(piece, now: now()) {
          if event == .called {
            calls += 1
            Trace.note("called", piece.text)
            phase = .listening
            write(tracker.start)
            onCalled()
            cue()
          }

          if case .partial(let text) = event { words = text }
        }

        if bellEnd != nil, tracker.mode == .waiting,
          ([piece.text] + piece.others).contains(where: { Goodbye.silencesABell($0, besides: bell.text() ?? "") })
        {
          return .bellStopped
        }
      case .written(let text, let time):
        let event = if let text { tracker.write(text, time: time) } else { tracker.stopWriting(now: now()) }

        if case .partial(let text) = event { words = text }
      case .tick:
        switch tracker.tick(now: now()) {
        case .phrase(let text):
          Trace.note("phrase", text)

          return .phrase(text, isCalled: tracker.isCalled)
        case .silence: return .silence
        default: break
        }

        if tracker.mode == .waiting {
          if let bellEnd {
            if clock.now >= bellEnd { return .silence }
          } else if now() > pace.renewal {
            return .renewal
          }
        }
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
  /// «Окей», «да», «молодец»: without a question before they ask for nothing.
  private static let receipts: Set = [
    "окей", "ок", "ладно", "хорошо", "понял", "поняла", "понятно", "ясно", "отлично", "да", "ага", "угу", "молодец",
    "умница", "умничка", "супер", "класс", "классно", "круто", "здорово", "прекрасно", "замечательно", "прикольно",
    "правильно", "верно", "точно", "договорились", "принято", "годится", "ok", "okay", "fine", "great", "good", "yes",
    "yeah", "yep", "nice", "cool", "awesome", "perfect", "right", "alright", "sure", "excellent", "wonderful",
  ]
  /// May stand beside them.
  private static let beside: Set = [
    "ну", "вот", "и", "ты", "у", "меня", "моя", "какая", "очень", "просто", "так", "все", "девочка", "хорошая", "well",
    "very", "girl", "job", "it", "that", "is", "s", "oh", "ой", "о", "а",
  ]
  private static let empty: Set = ["мия", "mia", "you"]

  /// One of these anywhere stops a bell: nobody says them by chance while it rings.
  private static let strong = [
    "стоп", "хватит", "останов", "достаточно", "выключ", "отключ", "убери", "тихо", "тише", "замолч", "спасибо",
    "stop", "enough", "quiet", "thank", "cancel",
  ]
  /// These are ordinary words, so nothing else may stand beside them.
  private static let weak: Set = [
    "слышу", "понял", "поняла", "ладно", "хорошо", "окей", "иду", "готово", "off", "ok", "okay",
  ]
  private static let fillers: Set = ["таймер", "turn", "it", "the", "timer"]

  /// `announcement` is what Mia says herself, she must not stop at her own words.
  static func silencesABell(_ text: String, besides announcement: String = "") -> Bool {
    let own = Set(split(announcement))
    let said = split(text).filter { !own.contains($0) }

    return said.contains { word in strong.contains(where: word.hasPrefix) }
      || (said.count <= 4 && said.contains(where: weak.contains)
        && said.allSatisfy { weak.contains($0) || words.contains($0) || fillers.contains($0) })
  }

  private static func split(_ text: String) -> [String] { text.lowercased().split { !$0.isLetter }.map(String.init) }

  static func isReceipt(_ text: String) -> Bool {
    let said = split(text)

    return said.count <= 5 && said.contains(where: receipts.contains)
      && said.allSatisfy { receipts.contains($0) || words.contains($0) || beside.contains($0) }
  }

  static func isAll(of text: String) -> Bool {
    let said = split(text)

    return !said.isEmpty && said.count <= 4 && said.allSatisfy(words.contains) && !said.allSatisfy(empty.contains)
  }
}
