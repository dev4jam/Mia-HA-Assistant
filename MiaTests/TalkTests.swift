import Foundation
import Testing

@testable import Mia

/// Plays a prepared text for every listening period, then stays silent.
private final class StubEar: Listening {
  enum Step { case hears(String), fails(EarError), silent }

  private var steps: [Step]
  private(set) var count = 0
  var level: Float = 0

  init(_ steps: [Step]) { self.steps = steps }

  func listen(_ language: ConversationLanguage, hints: [String]) -> AsyncThrowingStream<Heard, any Error> {
    count += 1
    let step = steps.isEmpty ? Step.silent : steps.removeFirst()
    let (stream, continuation) = AsyncThrowingStream.makeStream(of: Heard.self)

    switch step {
    case .hears(let text): continuation.yield(Heard(text: text, isFinal: true))
    case .fails(let error): continuation.finish(throwing: error)
    case .silent: break
    }

    return stream
  }
}

struct TalkTests {
  private final class Log {
    var asked: [String] = []
    var interruptions = 0
    var quiet = 0
  }

  private let log = Log()

  private func talk(_ ear: StubEar, renewal: Double = 600, answers: Bool = true, answerTime: Duration = .zero)
    -> Talk
  {
    let pace = Talk.Pace(
      phrase: .init(pause: 0.03, patience: 0.12), tick: .milliseconds(5), renewal: renewal,
      retries: [.milliseconds(5)])

    return Talk(
      ear: ear, pace: pace, language: { .russian },
      answer: { [log] text in
        log.asked.append(text)
        try? await Task.sleep(for: answerTime)

        return answers
      }, interrupt: { [log] in log.interruptions += 1 }, onQuiet: { [log] in log.quiet += 1 })
  }

  private func wait(_ condition: () -> Bool) async {
    for _ in 0..<600 where !condition() { try? await Task.sleep(for: .milliseconds(5)) }
  }

  @Test func answersAPhraseAndListensForMore() async {
    let ear = StubEar([.hears("Эй, Мия, включи свет"), .hears("И музыку")])
    let talk = talk(ear)
    talk.start()
    #expect(talk.phase == .waiting)
    await wait { log.asked.count == 2 }

    #expect(log.asked == ["включи свет", "И музыку"])

    // Nothing more is said, so the trigger is needed again.
    await wait { talk.phase == .waiting }
    #expect(talk.phase == .waiting)
    #expect(log.quiet >= 1)
    talk.stop()
  }

  @Test func ignoresSpeechWithoutTheTrigger() async {
    let ear = StubEar([.hears("Включи свет")])
    let talk = talk(ear)
    talk.start()
    try? await Task.sleep(for: .milliseconds(200))

    #expect(log.asked.isEmpty)
    #expect(talk.phase == .waiting)
    talk.stop()
    #expect(talk.phase == .off)
  }

  @Test func aTapStartsListeningWithoutTheTrigger() async {
    let ear = StubEar([.silent, .hears("Какая погода")])
    let talk = talk(ear)
    talk.start()
    await wait { ear.count == 1 }
    talk.tap()
    await wait { !log.asked.isEmpty }

    #expect(log.asked == ["Какая погода"])
    talk.stop()
  }

  @Test func aTapInterruptsAnAnswer() async {
    let ear = StubEar([.hears("Эй, Мия, расскажи сказку")])
    let talk = talk(ear, answerTime: .seconds(20))
    talk.start()
    await wait { talk.phase == .answering }
    #expect(talk.words == "расскажи сказку")
    talk.tap()

    #expect(log.interruptions == 1)
    #expect(talk.phase == .listening)
    await wait { talk.phase == .waiting }
    #expect(talk.phase == .waiting)
    talk.stop()
    #expect(log.interruptions == 1)
  }

  @Test func stoppingInterruptsAnAnswer() async {
    let ear = StubEar([.hears("Эй, Мия, расскажи сказку")])
    let talk = talk(ear, answerTime: .seconds(20))
    talk.start()
    await wait { talk.phase == .answering }
    talk.stop()

    #expect(log.interruptions == 1)
    #expect(talk.phase == .off)
  }

  @Test func endsWithoutAskingTheModel() async {
    let ear = StubEar([.hears("Эй, Мия, стоп")])
    let talk = talk(ear)
    talk.start()
    await wait { log.quiet > 0 }

    #expect(log.asked.isEmpty)
    #expect(log.quiet == 1)
    talk.stop()
  }

  @Test func afterAFailedAnswerTheTriggerIsNeeded() async {
    let ear = StubEar([.hears("Эй, Мия, привет"), .hears("разговор в комнате")])
    let talk = talk(ear, answers: false)
    talk.start()
    await wait { ear.count == 2 }
    try? await Task.sleep(for: .milliseconds(150))

    #expect(log.asked == ["привет"])
    talk.stop()
  }

  @Test func triesAgainWhenTheSoundIsLost() async {
    let ear = StubEar([.fails(.noSound), .fails(.failed), .hears("Эй, Мия, привет")])
    let talk = talk(ear)
    talk.start()
    await wait { !log.asked.isEmpty }

    #expect(log.asked == ["привет"])
    #expect(talk.failures == 2)
    #expect(talk.problem == nil)
    talk.stop()
  }

  @Test func givesUpWithoutPermission() async {
    let ear = StubEar([.fails(.noMicrophone)])
    let talk = talk(ear)
    talk.start()
    await wait { talk.phase == .off }

    #expect(talk.phase == .off)
    #expect(talk.problem == .noMicrophone)
    #expect(ear.count == 1)
  }

  @Test func startsAfreshAfterALongWait() async {
    let ear = StubEar([])
    let talk = talk(ear, renewal: 0.02)
    talk.start()
    await wait { talk.renewals >= 2 }

    #expect(talk.renewals >= 2)
    #expect(talk.failures == 0)
    talk.stop()
  }

  // MARK: - Ringing

  private final class Bell {
    var due: String? = "Время вышло"
    var rings = 0
    var time: TimeInterval = 10
  }

  private func ringing(_ ear: StubEar, _ bell: Bell) -> Talk {
    let pace = Talk.Pace(
      phrase: .init(pause: 0.03, patience: 0.12), tick: .milliseconds(5), bellPause: 0.05, retries: [.milliseconds(5)])

    return Talk(
      ear: ear, pace: pace, language: { .russian },
      answer: { [log] text in
        log.asked.append(text)

        return false
      }, interrupt: { [log] in log.interruptions += 1 }, onQuiet: {},
      bell: Talk.Bell(
        text: { bell.due }, time: { bell.time },
        ring: { _ in
          bell.rings += 1
          try? await Task.sleep(for: .milliseconds(10))
        }, silence: { bell.due = nil }))
  }

  @Test func ringsUntilSomebodySaysStop() async {
    let bell = Bell()
    let talk = ringing(StubEar([.silent, .hears("разговор в комнате"), .fails(.failed), .hears("Стоп")]), bell)
    talk.start()
    await wait { talk.phase == .ringing }
    #expect(talk.phase == .ringing)
    await wait { bell.due == nil }

    #expect(bell.rings == 4)
    #expect(log.asked.isEmpty)
    await wait { talk.phase == .waiting }
    #expect(talk.phase == .waiting)
    talk.stop()
  }

  @Test func aRequestEndsTheBellAndIsAnswered() async {
    let bell = Bell()
    let talk = ringing(StubEar([.hears("Эй, Мия, ещё пять минут")]), bell)
    talk.start()
    await wait { !log.asked.isEmpty }

    #expect(log.asked == ["ещё пять минут"])
    #expect(bell.due == nil && bell.rings == 1)
    talk.stop()
  }

  @Test func ringsWhileWaitingForTheTrigger() async {
    let bell = Bell()
    bell.due = nil
    let ear = StubEar([])
    let talk = ringing(ear, bell)
    talk.start()
    await wait { ear.count == 1 }
    bell.due = "Время вышло"
    talk.ring()
    await wait { bell.rings > 0 }

    #expect(talk.phase == .ringing)
    talk.tap()
    #expect(bell.due == nil && talk.phase == .waiting)
    #expect(log.interruptions == 1)
    talk.stop()
  }

  @Test func doesNotCutOffAnAnswer() async {
    let ear = StubEar([.hears("Эй, Мия, привет")])
    var due: String?
    var rings = 0
    let talk = Talk(
      ear: ear, pace: .init(phrase: .init(pause: 0.03, patience: 0.12), tick: .milliseconds(5), bellPause: 0.05),
      language: { .russian },
      answer: { _ in
        try? await Task.sleep(for: .milliseconds(150))
        #expect(rings == 0)

        return true
      }, interrupt: {}, onQuiet: {},
      bell: Talk.Bell(text: { due }, time: { 0 }, ring: { _ in rings += 1 }, silence: { due = nil }))
    talk.start()
    await wait { talk.phase == .answering }
    due = "x"
    talk.ring()
    #expect(talk.phase == .answering)
    await wait { rings == 1 }

    #expect(rings == 1)
    talk.stop()
  }

  @Test func stopsByItselfAfterAWhile() async {
    let bell = Bell()
    bell.time = 0.1
    let talk = ringing(StubEar([]), bell)
    talk.start()
    await wait { bell.due == nil }

    #expect(bell.rings >= 2)
    talk.stop()
  }

  @Test(arguments: ["Стоп", "выключи", "Хорошо, спасибо", "Мия, хватит", "Окей", "понял, иду"])
  func silencesABell(text: String) { #expect(Goodbye.silencesABell(text)) }

  @Test(arguments: ["", "Мия", "выключи свет", "хорошо, а что на ужин", "ну да"])
  func doesNotSilenceABell(text: String) { #expect(!Goodbye.silencesABell(text)) }

  @Test func saysWhatIsDue() {
    let timer = Alert(id: UUID(), number: 1, kind: .timer(length: 60), text: "макароны", date: .now)
    let reminder = Alert(id: UUID(), number: 2, kind: .reminder, text: "позвонить", date: .now)
    let plain = Alert(id: UUID(), number: 3, kind: .timer(length: 60), text: "", date: .now)

    #expect(TalkTexts.russian.due([timer, reminder]) == "Время вышло: макароны. Напоминаю: позвонить.")
    #expect(TalkTexts.english.due([plain]) == "Time is up.")
  }

  // MARK: - Words

  @Test(arguments: ["Стоп", "спасибо, Мия", "Thank you!", "Хватит."])
  func goodbye(text: String) { #expect(Goodbye.isAll(of: text)) }

  @Test(arguments: ["", "Мия", "стоп музыка", "спасибо, а ещё закрой шторы", "you"])
  func notGoodbye(text: String) { #expect(!Goodbye.isAll(of: text)) }

  @Test func hintsHaveTheNamesOfDevices() {
    #expect(
      Hints.all(.russian, devices: "Lamp, лампа | light | Kitchen\nGarage | cover")
        == ["Эй, Мия", "Мия", "Lamp", "лампа", "Garage"])
    #expect(Hints.all(.english, devices: "") == ["Hey Mia", "Mia"])
  }

  @Test func runLogKeepsOneHeader() throws {
    let file = emptyFolder().appendingPathExtension("csv")
    let log = RunLog(file: file)
    log.add("a")
    log.add("b")

    #expect(try String(contentsOf: file, encoding: .utf8) == RunLog.header + "\na\nb\n")
  }
}

struct TalkTextsTests {
  @Test func wordsFollowTheLanguageOfTheConversation() {
    let russian = ConversationLanguage.russian.talkTexts
    let english = ConversationLanguage.english.talkTexts
    let problems: [EarError] = [.noMicrophone, .noSound, .languageNotSupported, .noSpeechFiles, .failed]
    let all = { (texts: TalkTexts) in
      [
        texts.hint, texts.ready, texts.listening, texts.thinking, texts.speaking, texts.ringing, texts.timerEnd,
        texts.reminder, texts.off, texts.muted,
        texts.mutedHint,
      ] + problems.map(texts.problem)
    }
    let hasLatin = { (text: String) in text.contains { $0.isASCII && $0.isLetter } }

    #expect(russian.hint == "Скажи «Эй, Мия»")
    #expect(all(russian).allSatisfy { !$0.isEmpty && !hasLatin($0) })
    #expect(all(english).allSatisfy(hasLatin))
    #expect(Trigger.command(in: "Эй, Мия") != nil && Trigger.command(in: "Hey Mia") != nil)
  }
}
