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

  @Test(arguments: [
    "", "Мия спит", "эй, милая", "Эй, а где Мия", "мимия", "премия", "Академия", "Мумия вернулась", "Heya, Maria",
  ])
  func ignoresOtherSpeech(text: String) {
    #expect(Trigger.command(in: text) == nil)
  }
}

struct QuietTriggerTests {
  private func heard(_ text: String, _ others: String...) -> Heard { Heard(text: text, isFinal: false, others: others) }

  @Test func otherReadingsCount() {
    #expect(Trigger.command(in: heard("Какая погода", "Ты какая погода", "Эй, Мия, какая погода")) == "какая погода")
    #expect(Trigger.command(in: heard("Эй, Мия, открой", "Эй, милая")) == "открой")
    #expect(Trigger.command(in: heard("Какая погода", "Какая погода?")) == nil)
    #expect(Trigger.command(in: heard("Мия, открой"), after: "вот. Эй,") == "открой")
  }

  @Test(arguments: ["Ты Мия включи свет", "Siri, Мия, включи свет", "ты мия, включи свет"])
  func quietCallsCountAtTheStart(text: String) { #expect(Trigger.command(in: heard(text)) == "включи свет") }

  @Test(arguments: ["Ты меня поняла", "а ты, Мия, где", "Мия, включи свет", "Siri, включи свет", "И Мия тоже", "ты"])
  func theRestDoesNot(text: String) { #expect(Trigger.command(in: heard(text)) == nil) }

  /// Real readings of «Эй, Мия» from a few metres away on 28.12.2026. Only 5 of 16 calls were understood before.
  @Test(arguments: [
    ["эми", "Эми"], ["Эне", "Эме"], ["не", "э не", "и не", "эй не", "это не"], ["эй нет", "эй", "нет"],
    ["Эми", "эми", "Эмме", "Энеа"], ["Эмме", "Эми"],
  ])
  func hearsTheOwnerFromAfar(readings: [String]) {
    #expect(Trigger.command(in: Heard(text: readings[0], isFinal: true, others: readings)) == "")
    let longer = readings.map { $0 + " какая погода" }
    #expect(Trigger.command(in: Heard(text: longer[0], isFinal: true, others: longer)) == "какая погода")
  }

  @Test func aFollowUpKeepsItsFirstWords() {
    var tracker = PhraseTracker(mode: .listening, now: 0)
    #expect(tracker.hear(heard("Эй, не надо"), now: 0) == [.partial("Эй, не надо")])
  }

  @Test(arguments: [
    "не какая погода", "нет", "э не знаю", "это не так", "я сказал эй не надо", "позвони Эми", "и Эмме", "эй ты",
  ])
  func ordinaryWordsDoNotCall(text: String) { #expect(Trigger.command(in: heard(text)) == nil) }

  @Test func theTrainingStartsWithTheTrigger() {
    for language in ConversationLanguage.allCases {
      let phrases = TriggerTraining.phrases(language)

      #expect(phrases.count > 10 && Set(phrases).count == phrases.count)
      #expect(phrases.dropLast(3).allSatisfy { Trigger.command(in: $0) != nil })
      #expect(TriggerTraining.stops(language).allSatisfy { Goodbye.silencesABell($0) })
    }
  }

  @Test func theTrackerNoticesACallItDidNotNeed() {
    var tracker = PhraseTracker(mode: .listening, now: 0)
    _ = tracker.hear(heard("ещё пять минут"), now: 1)
    #expect(!tracker.isCalled)
    _ = tracker.hear(heard("Эй, Мия, ещё пять минут"), now: 1.1)
    #expect(tracker.isCalled)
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

  /// "Create a task for today" was taken for the whole request while the owner was thinking of the words.
  @Test(arguments: [
    "Создай задачу на сегодня.", "Запиши", "Поставь мне новую задачу на завтра", "Напомни мне завтра в 9 утра",
    "Напомни в пятницу", "Включи свет на", "Купить молоко и", "Create a task for today", "Remind me tomorrow at 10",
    "Turn on the",
  ])
  func waitsLongerForTheRestOfARequest(text: String) {
    var tracker = PhraseTracker(mode: .listening, now: 0)
    _ = tracker.hear(final(text), now: 1)

    #expect(tracker.tick(now: 3) == nil)
    #expect(tracker.tick(now: 3.6) == .phrase(text))
  }

  @Test(arguments: [
    "Создай задачу на сегодня, полить цветы", "Какие задачи на сегодня?", "На завтра", "Сегодня", "Да", "Включи свет",
    "Напомни завтра позвонить", "Поставь таймер на десять минут", "Create a task to call the bank", "Which tasks today",
  ])
  func aWholeRequestEndsAsBefore(text: String) {
    var tracker = PhraseTracker(mode: .listening, now: 0)
    _ = tracker.hear(final(text), now: 1)

    #expect(tracker.tick(now: 2.2) == .phrase(text))
  }

  @Test func theRestAfterAPauseBelongsToTheRequest() {
    var tracker = PhraseTracker(mode: .listening, now: 0)
    _ = tracker.hear(final("Создай задачу на сегодня."), now: 1)
    #expect(tracker.tick(now: 2.8) == nil)
    _ = tracker.hear(final("Полить цветы."), now: 3)

    #expect(tracker.tick(now: 3.9) == nil)
    #expect(tracker.tick(now: 4.2) == .phrase("Создай задачу на сегодня. Полить цветы."))
  }

  /// A follow-up may start with the trigger too.
  @Test func dropsTheTriggerFromAFollowUp() {
    var tracker = PhraseTracker(mode: .listening, now: 0)

    #expect(tracker.hear(final("Эй, Мия, а завтра?"), now: 1) == [.partial("а завтра?")])
  }
}
