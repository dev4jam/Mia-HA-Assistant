import Foundation
import Testing

@testable import Mia

struct LogMelTests {
  /// The numbers come from the reference in Python, which GigaAM reads correctly.
  @Test func matchesTheReference() {
    let samples = (0..<800).map { index in
      let time = Double(index) / LogMel.rate

      return Float(0.3 * sin(2 * .pi * 440 * time) + 0.1 * sin(2 * .pi * 3_000 * time))
    }
    let rows = LogMel().rows(of: samples)
    #expect(rows.count == 4 * LogMel.bands)

    for (band, frame, value) in [(5, 1, -6.8817), (11, 2, 5.5885), (12, 0, 6.0998)] {
      #expect(abs(Double(rows[frame * LogMel.bands + band]) - value) < 0.05)
    }
  }

  @Test func needsAWholeFrame() {
    #expect(LogMel().rows(of: [Float](repeating: 0, count: 319)).isEmpty)
    #expect(LogMel.frames(of: 320) == 1)
    #expect(LogMel.frames(of: GigaModel.samples) == GigaModel.frames)
  }
}

struct RecentSoundTests {
  private let second = Int(LogMel.rate)

  @Test func findsSoundByTime() {
    var sound = RecentSound()
    let session = sound.begin()
    sound.add([Float](repeating: 1, count: second), of: session)
    sound.add([Float](repeating: 2, count: second), of: session)

    #expect(sound.since(1) == [Float](repeating: 2, count: second))
    #expect(sound.since(-1).count == 2 * second)
    #expect(sound.since(5).isEmpty)
  }

  @Test func forgetsWhatIsOldAndKeepsTheTime() {
    var sound = RecentSound()
    let session = sound.begin()

    for value in 0..<200 { sound.add([Float](repeating: Float(value), count: second), of: session) }

    #expect(sound.since(0).count <= 90 * second)
    #expect(sound.since(199) == [Float](repeating: 199, count: second))
    #expect(sound.since(180).first == 180)
    #expect(sound.end == 200)
  }
}

extension RecentSoundTests {
  /// On 28.12.2026 a text dictated minutes before was taken for the next thing said to Mia.
  @Test func anotherListeningKnowsNothingOfTheOneBefore() {
    var sound = RecentSound()
    let old = sound.begin()
    sound.add([1, 2, 3], of: old)
    let new = sound.begin()

    #expect(sound.since(0).isEmpty)
    sound.add([4], of: old)
    #expect(sound.since(0).isEmpty)
    sound.add([5], of: new)
    #expect(sound.since(0) == [5])
  }
}

struct PhraseWriterTests {
  /// Says how many seconds it got.
  private final class Counter: Writing {
    var isReady = true
    var fails = false

    func text(of samples: [Float]) async -> String? {
      fails ? nil : samples.isEmpty ? "" : "\(Int((Double(samples.count) / LogMel.rate).rounded()))"
    }
  }

  private let second = Int(LogMel.rate)

  @Test func cutsALongPhraseWhereItIsQuiet() async {
    var samples = [Float](repeating: 0.5, count: 40 * second)

    for index in 20 * second..<20 * second + second / 4 { samples[index] = 0 }

    #expect(PhraseWriter.cut(samples) == 20 * second + second / 8)
    #expect(PhraseWriter.cut(Array(samples.prefix(26 * second))) == nil)

    let sound = samples
    let writer = PhraseWriter(Counter(), from: 0, end: 0) { Array(sound.dropFirst(Int($0 * LogMel.rate))) }
    #expect(await writer.text() == "20 20")
    // The first part is not written again.
    #expect(await writer.text() == "20 20")
  }

  /// On 28.12.2026 a call was in one piece with murmurs from more than a minute before. Every writing read all of the
  /// memory again and put the murmurs in front once more.
  @Test func aCallAtTheEndOfALongPieceIsNotReadFromTheBeginningOfIt() async {
    var sound = RecentSound()
    let session = sound.begin()

    for _ in 0..<100 { sound.add([Float](repeating: 0.1, count: second), of: session) }

    let writer = PhraseWriter(Counter(), from: 5, end: sound.end) { sound.since($0) }
    #expect(await writer.text() == "10")
    sound.add([Float](repeating: 0.1, count: 2 * second), of: session)
    #expect(await writer.text() == "12")
  }

  @Test func saysWhenTheModelDoesNotWork() async {
    let counter = Counter()
    counter.fails = true
    #expect(await PhraseWriter(counter, from: 0, end: 0) { _ in [1] }.text() == nil)
  }

  @Test func isNotReadyWithoutTheDownload() async {
    let writer = Writer { nil }
    await writer.prepare()
    #expect(!writer.isReady)
    #expect(await writer.text(of: [0]) == nil)
  }

  @Test func putsThePiecesOfWordsTogether() {
    #expect(GigaModel.text(["▁Уд", "али", "▁все", "."]) == "Удали все.")
    #expect(GigaModel.text([]) == "")
  }
}

struct WrittenPhraseTests {
  private func tracker(_ mode: PhraseTracker.Mode = .listening) -> PhraseTracker {
    PhraseTracker(mode: mode, now: 0, timing: .init(pause: 1, openPause: 2, patience: 8), isWritten: true)
  }

  @Test(arguments: ["Okay.", "Ohh.", "Mm-hmm.", "Да.", "Oh. Okay."])
  func aMadeUpWordInAQuietRoomIsNotAPhrase(text: String) {
    var tracker = tracker(.listening)
    #expect(tracker.write(text, time: 1) == nil)
    #expect(tracker.write(text, time: 3) == nil)
    #expect(tracker.tick(now: 3) == nil)
    #expect(tracker.tick(now: 8.1) == .silence)
  }

  @Test func aShortAnswerCountsWhenTheRecognitionHeardSomethingToo() {
    var tracker = tracker(.listening)
    #expect(tracker.write("Да.", time: 1) == nil)
    _ = tracker.hear(Heard(text: "Да", isFinal: true), now: 1.2)
    #expect(tracker.write("Да.", time: 1.4) == .partial("Да."))
    _ = tracker.write("Да.", time: 2.5)
    #expect(tracker.tick(now: 2.5) == .phrase("Да."))
  }

  @Test func endsWhenNothingNewWasWritten() {
    var tracker = tracker()
    #expect(tracker.write("Turn off", time: 1) == .partial("Turn off"))
    #expect(tracker.write("Turn off the light.", time: 1.5) == .partial("Turn off the light."))
    // The clock alone does not end it: maybe the writer is slow.
    #expect(tracker.tick(now: 9) == nil)
    #expect(tracker.write("Turn off the light.", time: 2.6) == nil)
    #expect(tracker.tick(now: 2.7) == .phrase("Turn off the light."))
  }

  @Test func twoVersionsThatTakeTurnsAreNotNewWords() {
    var tracker = tracker()

    for (index, text) in ["будет ли дождь", "будет или дождь", "Будет ли дождь?", "будет или дождь"].enumerated() {
      _ = tracker.write(text, time: 1 + Double(index) * 0.5)
    }

    #expect(tracker.tick(now: 2.6) == .phrase("будет или дождь"))
  }

  @Test func theRecognitionOnlyFindsTheTrigger() {
    var tracker = tracker(.waiting)
    #expect(tracker.write("что-то", time: 1) == nil)
    #expect(tracker.hear(Heard(text: "Эй, Мия, дилит", isFinal: false, start: 5), now: 6) == [.called])
    #expect(tracker.start == 4)
    #expect(tracker.hear(Heard(text: "Эй, Мия, дилит ол", isFinal: true, start: 5), now: 6.5).isEmpty)
    #expect(tracker.write("так вот. Hey Mia, delete all", time: 6.6) == .partial("delete all"))
  }

  @Test func theCallAloneIsNotAPhrase() {
    var tracker = tracker(.waiting)
    _ = tracker.hear(Heard(text: "Эй, Мия", isFinal: true, start: 2), now: 3)
    #expect(tracker.write("Эй, Миа.", time: 3.2) == nil)
    #expect(tracker.write("Эй, Миа.", time: 5) == nil)
    #expect(tracker.tick(now: 5) == nil)
    #expect(tracker.tick(now: 11.1) == .silence)
  }

  @Test func aCallThatWasWrittenAsAnotherWordIsNotAPhrase() {
    var tracker = tracker(.waiting)
    _ = tracker.hear(Heard(text: "Эмия", isFinal: true, start: 2), now: 3)
    #expect(tracker.write("Ну да.", time: 3.2) == nil)
    _ = tracker.hear(Heard(text: "стоп", isFinal: false, start: 4), now: 5)
    #expect(tracker.write("Стоп.", time: 5.1) == .partial("Стоп."))
  }

  @Test func goesOnWithTheRecognitionWhenTheWriterFails() {
    var tracker = tracker()
    _ = tracker.hear(Heard(text: "включи свет", isFinal: true), now: 1)
    #expect(tracker.stopWriting(now: 1.5) == .partial("включи свет"))
    #expect(tracker.tick(now: 2.6) == .phrase("включи свет"))
  }

  @Test(arguments: [
    ("Эй, Миа, включи свет", true, "включи свет"), ("Мия, включи свет", true, "включи свет"),
    ("Эй, Нина, включи свет", true, "включи свет"), ("Эмиа.", true, ""), ("Имия, стоп", true, "стоп"), ("Эй", true, ""),
    ("включи свет", true, "включи свет"),
    ("Мия - красивое имя", false, "Мия - красивое имя"), ("Эй, не надо", false, "Эй, не надо"), ("", true, ""),
  ])
  func leavesTheCallOut(text: String, isCalled: Bool, body: String) {
    #expect(Trigger.body(of: text, isCalled: isCalled) == body)
  }
}

struct MessageLanguageTests {
  @Test(arguments: [
    ("Удали всё", ConversationLanguage.russian), ("Напомни про meeting", .russian), ("ёж", .russian),
    ("Delete all my tasks", .english), ("What's up", .english), ("ok", nil), ("12", nil), ("", nil),
  ])
  func isFoundInTheText(text: String, language: ConversationLanguage?) {
    #expect(ConversationLanguage.of(text) == language)
  }
}
