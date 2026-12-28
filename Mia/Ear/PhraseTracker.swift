import Foundation

/// Decides from recognized text when Mia was called and when a phrase is over. Holds no audio and no clock.
///
/// With a writer the recognition only finds the trigger. What was said and whether it is over comes from `write`.
nonisolated struct PhraseTracker: Sendable {
  enum Mode: Equatable, Sendable {
    /// Only the trigger counts, everything else is forgotten.
    case waiting
    /// Everything said is for Mia.
    case listening
  }

  enum Event: Equatable, Sendable {
    /// The trigger was heard.
    case called
    case partial(String)
    case phrase(String)
    /// Nothing was said in time.
    case silence
  }

  struct Timing: Equatable, Sendable {
    /// Silence that ends a phrase.
    var pause = 1.1
    /// The same when the phrase cannot be all: "create a task for today".
    var openPause = 2.5
    /// How long Mia waits for the first word.
    var patience = 8.0
  }

  // MARK: - Properties

  private(set) var mode: Mode
  /// The trigger was heard, also when it was not needed.
  private(set) var isCalled = false
  /// Where the phrase begins, in seconds of sound. A bit early, because the call may be in two pieces.
  private(set) var start = 0.0
  private let timing: Timing
  private var isWritten: Bool
  /// When the sound of the latest written text was taken.
  private var lastWriting = 0.0
  /// Every version of the phrase. Two that take turns are not somebody who still talks.
  private var versions: Set<String> = []
  /// Final text of the current phrase, or the last words before a trigger.
  private var settled = ""
  private var current = ""
  private var lastText = ""
  private var lastChange: Double

  // MARK: - Interface

  init(mode: Mode, now: Double, timing: Timing = Timing(), isWritten: Bool = false) {
    self.mode = mode
    self.timing = timing
    self.isWritten = isWritten
    lastChange = now
  }

  mutating func hear(_ heard: Heard, now: Double) -> [Event] {
    current = heard.text
    var events: [Event] = []

    if mode == .waiting, let command = Trigger.command(in: heard, after: settled) {
      mode = .listening
      isCalled = true
      start = max(0, heard.start - 1)
      settled = ""
      current = command
      lastChange = now
      events.append(.called)
    } else if mode == .listening, settled.isEmpty, let command = Trigger.command(in: heard, isExact: !isCalled) {
      // The same words come again until they are final, each time with the trigger.
      isCalled = true
      current = command
    }

    if heard.isFinal {
      settled = Self.join(settled, current)
      current = ""
    }

    if mode == .waiting {
      settled = settled.split(separator: " ").suffix(2).joined(separator: " ")

      return events
    }

    let text = Self.join(settled, current)

    if !isWritten, text != lastText {
      lastText = text
      lastChange = now
      events.append(.partial(text))
    }

    return events
  }

  /// All of the phrase as the writer has it. `time` is when it got the sound.
  mutating func write(_ text: String, time: Double) -> Event? {
    guard mode == .listening, isWritten else { return nil }

    let written = text
    var text = Trigger.body(of: written, isCalled: isCalled)

    // Only the call was said, and it was written as something else.
    if isCalled, text == written, !SpokenText.hasWords(settled + current), text.split(separator: " ").count <= 2 {
      text = ""
    }

    // In a quiet room the writer makes up an "Okay." or a "Mm-hmm." Then the recognition has nothing at all.
    if !SpokenText.hasWords(settled + current), Self.mayBeNoise(text) { text = "" }

    lastWriting = time

    if SpokenText.hasWords(text), versions.insert(text.lowercased().filter { $0.isLetter || $0.isNumber }).inserted {
      lastChange = time
    }

    guard text != lastText else { return nil }

    lastText = text

    return .partial(text)
  }

  /// The writer does not work. The recognition has the words as well.
  mutating func stopWriting(now: Double) -> Event? {
    isWritten = false
    lastText = Self.join(settled, current)
    lastChange = now

    return mode == .listening ? .partial(lastText) : nil
  }

  /// Call a few times a second.
  mutating func tick(now: Double) -> Event? {
    guard mode == .listening else { return nil }

    if SpokenText.hasWords(lastText) {
      let pause = OpenRequest.isOpen(lastText) ? max(timing.pause, timing.openPause) : timing.pause

      // Silence counts when it was written down and brought nothing new.
      return (isWritten ? lastWriting : now) - lastChange >= pause ? .phrase(lastText) : nil
    }

    return now - lastChange >= timing.patience ? .silence : nil
  }

  // MARK: - Private

  private static let murmurs: Set = ["oh", "ohh", "okay", "ok", "mm", "mmm", "hm", "hmm", "uh", "um", "huh", "yeah"]

  /// One word or a murmur. The writer makes up nothing longer from noise.
  private static func mayBeNoise(_ text: String) -> Bool {
    let words = text.lowercased().split { !$0.isLetter && !$0.isNumber }

    return words.count <= 1 || words.allSatisfy { murmurs.contains(String($0)) }
  }

  private static func join(_ first: String, _ second: String) -> String {
    [first, second]
      .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
      .filter { !$0.isEmpty }
      .joined(separator: " ")
  }
}
