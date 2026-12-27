import Foundation

/// Decides from recognized text when Mia was called and when a phrase is over. Holds no audio and no clock.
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
  private let timing: Timing
  /// Final text of the current phrase, or the last words before a trigger.
  private var settled = ""
  private var current = ""
  private var lastText = ""
  private var lastChange: Double

  // MARK: - Interface

  init(mode: Mode, now: Double, timing: Timing = Timing()) {
    self.mode = mode
    self.timing = timing
    lastChange = now
  }

  mutating func hear(_ heard: Heard, now: Double) -> [Event] {
    current = heard.text
    var events: [Event] = []

    if mode == .waiting, let command = Trigger.command(in: heard, after: settled) {
      mode = .listening
      isCalled = true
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

    if text != lastText {
      lastText = text
      lastChange = now
      events.append(.partial(text))
    }

    return events
  }

  /// Call a few times a second.
  mutating func tick(now: Double) -> Event? {
    guard mode == .listening else { return nil }

    if SpokenText.hasWords(lastText) {
      let pause = OpenRequest.isOpen(lastText) ? max(timing.pause, timing.openPause) : timing.pause

      return now - lastChange >= pause ? .phrase(lastText) : nil
    }

    return now - lastChange >= timing.patience ? .silence : nil
  }

  // MARK: - Private

  private static func join(_ first: String, _ second: String) -> String {
    [first, second]
      .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
      .filter { !$0.isEmpty }
      .joined(separator: " ")
  }
}
