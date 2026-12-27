import Foundation
import Testing

@testable import Mia

struct TriggerTests {
  @Test(arguments: [
    ("Эй, Мия, включи свет", "включи свет"),
    ("эй мия закрой гараж.", "закрой гараж."),
    ("Эй Мия", ""),
    ("ну вот. Эй, Мия! Какая погода?", "Какая погода?"),
    ("Hey Mia, close the garage", "close the garage"),
    ("Эймия выключи", "выключи"),
    ("Эмия сколько времени", "сколько времени"),
    ("Эй, Мия, нет, эй, Мия, стоп", "стоп"),
  ])
  func findsTheCommand(text: String, command: String) {
    #expect(Trigger.command(in: text) == command)
  }

  @Test(arguments: ["", "Мия спит", "эй, милая", "Эй, а где Мия", "мимия", "премия", "Академия", "Мумия вернулась", "Heya, Maria"])
  func ignoresOtherSpeech(text: String) {
    #expect(Trigger.command(in: text) == nil)
  }
}

struct PhraseTrackerTests {
  private func partial(_ text: String) -> Heard { Heard(text: text, isFinal: false) }

  private func final(_ text: String) -> Heard { Heard(text: text, isFinal: true) }

  @Test func ignoresSpeechWithoutTheTrigger() {
    var tracker = PhraseTracker(mode: .waiting, now: 0)

    #expect(tracker.hear(final("Сегодня в новостях"), now: 1) == [])
    #expect(tracker.tick(now: 100) == nil)
    #expect(tracker.mode == .waiting)
  }

  @Test func hearsTheTriggerAndTheCommandInOneBreath() {
    var tracker = PhraseTracker(mode: .waiting, now: 0)

    #expect(tracker.hear(partial("Эй, Мия"), now: 1) == [.called])
    #expect(tracker.hear(partial("Эй, Мия, включи"), now: 1.3) == [.partial("включи")])
    #expect(tracker.hear(final("Эй, Мия, включи свет."), now: 1.6) == [.partial("включи свет.")])
    #expect(tracker.tick(now: 2.5) == nil)
    #expect(tracker.tick(now: 2.8) == .phrase("включи свет."))
  }

  @Test func hearsATriggerSplitBetweenPieces() {
    var tracker = PhraseTracker(mode: .waiting, now: 0)
    _ = tracker.hear(final("ну и вот. Эй,"), now: 1)

    #expect(tracker.hear(partial("Мия, стоп"), now: 1.2) == [.called, .partial("стоп")])
  }

  @Test func joinsFinalPiecesOfOnePhrase() {
    var tracker = PhraseTracker(mode: .listening, now: 0)
    _ = tracker.hear(final("Включи свет"), now: 1)
    _ = tracker.hear(partial("на"), now: 1.5)
    _ = tracker.hear(final("на кухне"), now: 1.8)

    #expect(tracker.tick(now: 3) == .phrase("Включи свет на кухне"))
  }

  @Test func theSameTextDoesNotDelayTheEnd() {
    var tracker = PhraseTracker(mode: .listening, now: 0)
    _ = tracker.hear(partial("Да"), now: 1)

    #expect(tracker.hear(final("Да"), now: 2) == [])
    #expect(tracker.tick(now: 2.2) == .phrase("Да"))
  }

  @Test func givesUpWhenNothingIsSaid() {
    var tracker = PhraseTracker(mode: .waiting, now: 0)
    _ = tracker.hear(final("Эй, Мия."), now: 10)

    #expect(tracker.tick(now: 17) == nil)
    #expect(tracker.tick(now: 18.1) == .silence)
  }

  @Test func punctuationIsNotAPhrase() {
    var tracker = PhraseTracker(mode: .listening, now: 0)
    _ = tracker.hear(final("."), now: 1)

    #expect(tracker.tick(now: 3) == nil)
  }

  /// A follow-up may start with the trigger too.
  @Test func dropsTheTriggerFromAFollowUp() {
    var tracker = PhraseTracker(mode: .listening, now: 0)

    #expect(tracker.hear(final("Эй, Мия, а завтра?"), now: 1) == [.partial("а завтра?")])
  }
}
