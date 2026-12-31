import Foundation
import Testing

@testable import Mia

/// Plays a prepared text for every listening period, then stays silent.
private final class StubEar: Listening {
  enum Step { case hears(String), fails(EarError), silent, pieces([String]) }

  private var steps: [Step]
  private(set) var count = 0
  var level: Float = 0
  let soundEnd = 0.0
  /// Where the sound of a phrase was asked for.
  private(set) var starts: [Double] = []

  func sound(since start: Double) -> [Float] {
    starts.append(start)

    return []
  }

  init(_ steps: [Step]) { self.steps = steps }

  func listen(_ language: ConversationLanguage, hints: [String]) -> AsyncThrowingStream<Heard, any Error> {
    count += 1
    let step = steps.isEmpty ? Step.silent : steps.removeFirst()
    let (stream, continuation) = AsyncThrowingStream.makeStream(of: Heard.self)

    switch step {
    case .hears(let text): continuation.yield(Heard(text: text, isFinal: true))
    case .fails(let error): continuation.finish(throwing: error)
    case .silent: break
    case .pieces(let texts): for text in texts { continuation.yield(Heard(text: text, isFinal: true)) }
    }

    return stream
  }
}

/// Writes these texts one after the other, the last one again and again.
private final class StubWriter: Writing {
  private var texts: [String?]
  var isReady = true

  init(_ texts: [String?]) { self.texts = texts }

  func text(of samples: [Float]) async -> String? { texts.count > 1 ? texts.removeFirst() : texts.first ?? nil }
}

struct TalkTests {
  private final class Log {
    var asked: [String] = []
    var interruptions = 0
    var quiet = 0
    var cues = 0
  }

  private let log = Log()

  private func talk(
    _ ear: StubEar, writer: StubWriter? = nil, renewal: Double = 600, answers: Bool = true, isAsking: Bool = false,
    answerTime: Duration = .zero
  )
    -> Talk
  {
    let pace = Talk.Pace(
      phrase: .init(pause: 0.03, patience: 0.12), tick: .milliseconds(5), writing: .milliseconds(5), renewal: renewal,
      retries: [.milliseconds(5)])

    return Talk(
      ear: ear, writer: writer, pace: pace, language: { .russian },
      answer: { [log] text in
        log.asked.append(text)
        try? await Task.sleep(for: answerTime)

        return answers
      }, isAsking: { isAsking }, interrupt: { [log] in log.interruptions += 1 }, cue: { [log] in log.cues += 1 },
      onQuiet: { [log] in log.quiet += 1 })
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
    #expect(talk.calls == 1)
    // Only the trigger is confirmed by a sound, the second phrase needed none.
    #expect(log.cues == 1)

    // Nothing more is said, so the trigger is needed again.
    await wait { talk.phase == .waiting }
    #expect(talk.phase == .waiting)
    #expect(log.quiet >= 1)
    talk.stop()
  }

  @Test func takesTheWordsFromTheWriter() async {
    let ear = StubEar([.hears("Эй, Мия, дилит ол май")])
    let talk = talk(ear, writer: StubWriter(["Hey Mia, delete", "Hey Mia, delete all my tasks."]))
    talk.start()
    await wait { !log.asked.isEmpty }

    #expect(log.asked == ["delete all my tasks."])
    #expect(talk.calls == 1)
    #expect(ear.starts.allSatisfy { $0 == 0 })
    talk.stop()
  }

  @Test func theWriterAloneIsEnoughAfterATap() async {
    let ear = StubEar([.silent])
    let talk = talk(ear, writer: StubWriter(["", "Turn on", "Turn on the light"]))
    talk.tap()
    talk.tap()
    await wait { !log.asked.isEmpty }

    #expect(log.asked.first == "Turn on the light")
    talk.stop()
  }

  @Test func withoutAWorkingWriterTheRecognitionIsUsed() async {
    let ear = StubEar([.hears("Эй, Мия, включи свет")])
    let talk = talk(ear, writer: StubWriter([nil]))
    talk.start()
    await wait { !log.asked.isEmpty }

    #expect(log.asked == ["включи свет"])
    talk.stop()
  }

  @Test func aWriterThatIsNotLoadedIsLeftOut() async {
    let ear = StubEar([.hears("Эй, Мия, включи свет")])
    let writer = StubWriter(["что-то другое"])
    writer.isReady = false
    let talk = talk(ear, writer: writer)
    talk.start()
    await wait { !log.asked.isEmpty }

    #expect(log.asked == ["включи свет"])
    talk.stop()
  }

  @Test func ignoresSpeechWithoutTheTrigger() async {
    let ear = StubEar([.hears("Включи свет")])
    let talk = talk(ear)
    talk.start()
    try? await Task.sleep(for: .milliseconds(200))

    #expect(log.asked.isEmpty)
    #expect(log.cues == 0)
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

  /// Without a question before it is just talk, and she goes on listening.
  @Test(arguments: [(false, ["привет", "свет"]), (true, ["привет", "Молодец, да", "свет"])])
  func okayIsOnlyAnsweredAfterAQuestion(isAsking: Bool, asked: [String]) async {
    let ear = StubEar([.hears("Эй, Мия, привет"), .hears("Молодец, да"), .hears("свет")])
    let talk = talk(ear, isAsking: isAsking)
    talk.start()
    await wait { log.asked.last == "свет" && talk.phase == .waiting }

    #expect(log.asked == asked)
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
    var said: [String] = []
    var length = Duration.milliseconds(10)
    var time: TimeInterval = 10
  }

  private func ringing(_ ear: StubEar, _ bell: Bell) -> Talk {
    let pace = Talk.Pace(
      phrase: .init(pause: 0.03, patience: 0.12), tick: .milliseconds(5), bellPause: 0.05, bellDelay: .zero,
      retries: [.milliseconds(5)])

    return Talk(
      ear: ear, pace: pace, language: { .russian },
      answer: { [log] text in
        log.asked.append(text)

        return false
      }, interrupt: { [log] in log.interruptions += 1 }, onQuiet: {},
      bell: Talk.Bell(
        text: { bell.due }, time: { bell.time },
        ring: { text in
          bell.rings += 1

          if let text { bell.said.append(text) }

          try? await Task.sleep(for: bell.length)
        }, silence: { bell.due = nil }))
  }

  @Test func ringsUntilSomebodySaysStop() async {
    let bell = Bell()
    let ear = StubEar([.pieces(["разговор в комнате", "Время вышло"])])
    let talk = ringing(ear, bell)
    talk.start()
    await wait { bell.rings == 7 }
    #expect(talk.phase == .ringing)

    // One listening all the time, and the words only now and then.
    #expect(ear.count == 1)
    #expect(bell.said.count == 2)
    talk.stop()
  }

  /// The word came while the bell was still ringing, and Mia did not hear it.
  @Test func stopIsHeardWhileItRings() async {
    let bell = Bell()
    bell.length = .seconds(20)
    let talk = ringing(StubEar([.hears("Время вышло. Стоп")]), bell)
    talk.start()
    await wait { bell.due == nil }

    #expect(bell.due == nil && bell.rings <= 1)
    #expect(log.interruptions == 1 && log.asked.isEmpty)
    await wait { talk.phase == .waiting }
    #expect(talk.phase == .waiting)
    talk.stop()
  }

  @Test func ringsOnWithoutTheMicrophoneAndListensAgain() async {
    let bell = Bell()
    let talk = ringing(StubEar([.fails(.failed), .hears("Стоп")]), bell)
    talk.start()
    await wait { bell.due == nil }

    #expect(bell.due == nil && bell.rings >= 1)
    talk.stop()
  }

  @Test func somethingNewIsSaidAtOnce() async {
    let bell = Bell()
    let talk = ringing(StubEar([]), bell)
    talk.start()
    await wait { bell.rings == 2 }
    bell.due = "Время вышло: пирог"
    await wait { bell.said.count == 2 }

    #expect(bell.said == ["Время вышло", "Время вышло: пирог"])
    talk.stop()
  }

  @Test func aRequestEndsTheBellAndIsAnswered() async {
    let bell = Bell()
    let talk = ringing(StubEar([.hears("Эй, Мия, ещё пять минут")]), bell)
    talk.start()
    await wait { !log.asked.isEmpty }

    #expect(log.asked == ["ещё пять минут"])
    #expect(bell.due == nil && bell.rings <= 1)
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
      bell: Talk.Bell(text: { due }, time: { 10 }, ring: { _ in rings += 1 }, silence: { due = nil }))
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

  @Test(arguments: [
    "Стоп", "Стоп!", "выключи", "Хорошо, спасибо", "Мия, хватит", "Окей", "понял, иду", "да выключи ты его",
    "Остановись",
  ])
  func silencesABell(text: String) { #expect(Goodbye.silencesABell(text)) }

  @Test(arguments: ["", "Мия", "хорошо, а что на ужин", "ну да", "ты идёшь есть", "настольная лампа"])
  func doesNotSilenceABell(text: String) { #expect(!Goodbye.silencesABell(text)) }

  @Test func doesNotStopAtHerOwnWords() {
    #expect(!Goodbye.silencesABell("Время вышло выключить духовку", besides: "Время вышло: выключить духовку."))
    #expect(Goodbye.silencesABell("выключить духовку стоп", besides: "Время вышло: выключить духовку."))
  }

  @Test func saysWhatIsDue() {
    let timer = Alert(id: UUID(), number: 1, kind: .timer(length: 60), text: "макароны", date: .now)
    let reminder = Alert(id: UUID(), number: 2, kind: .reminder, text: "позвонить", date: .now)
    let plain = Alert(id: UUID(), number: 3, kind: .timer(length: 60), text: "", date: .now)

    #expect(Strings.Speech(.russian).due([timer, reminder]) == "Время вышло: макароны. Напоминаю: позвонить.")
    #expect(Strings.Speech(.english).due([plain]) == "Time is up.")
  }

  // MARK: - Words

  @Test(arguments: ["Стоп", "спасибо, Мия", "Thank you!", "Хватит."])
  func goodbye(text: String) { #expect(Goodbye.isAll(of: text)) }

  @Test(arguments: ["", "Мия", "стоп музыка", "спасибо, а ещё закрой шторы", "you"])
  func notGoodbye(text: String) { #expect(!Goodbye.isAll(of: text)) }

  @Test(arguments: [
    "Okay.", "Хорошо, спасибо", "ладно", "Понял, Мия", "да", "Да-да.", "Yes", "Молодец!", "Ну ты молодец", "Good girl",
    "Nice job", "Супер, спасибо",
  ])
  func receipt(text: String) { #expect(Goodbye.isReceipt(text)) }

  @Test(arguments: [
    "", "ну", "Окей, включи свет", "стоп", "хорошо, а завтра", "да, включи", "yes please do it", "очень",
  ])
  func notReceipt(text: String) { #expect(!Goodbye.isReceipt(text)) }

  @Test func hintsHaveTheNamesOfDevices() {
    #expect(
      Hints.all(.russian, home: ["Lamp", "лампа", "Garage"])
        == [
          "Эй, Мия", "Мия", "Эмия", "стоп", "хватит", "выключи", "помодоро", "pomodoro", "Lamp", "лампа", "Garage",
        ])
    #expect(Hints.all(.russian, home: ["Lamp"], tasks: ["Полить цветы"]).suffix(2) == ["Полить цветы", "Lamp"])
    #expect(Hints.all(.english, home: []) == ["Hey Mia", "Mia", "stop", "enough", "turn it off", "помодоро", "pomodoro"])
  }

  @Test func runLogKeepsOneHeader() throws {
    let file = emptyFolder().appendingPathExtension("csv")
    try Data("time,event\n".utf8).write(to: file)
    let log = RunLog(file: file)
    log.add("a")
    log.add("b")

    #expect(try String(contentsOf: file, encoding: .utf8) == RunLog.header + "\na\nb\n")
  }
}
