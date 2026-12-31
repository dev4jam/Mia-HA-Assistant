import Foundation
import Testing

@testable import Mia

private let start = Date(timeIntervalSince1970: 1_798_322_400)

private func minutes(_ count: Double) -> Date { start.addingTimeInterval(count * 60) }

struct PomodoroPlanTests {
  private let pomodoro = Pomodoro(text: "", start: start)

  @Test func fourRoundsWithALongBreakAtTheEnd() {
    #expect(Pomodoro.parts.map { $0.length / 60 } == [25, 5, 25, 5, 25, 5, 25, 15])
    #expect(Pomodoro.parts.indices.map(Pomodoro.round) == [1, 1, 2, 2, 3, 3, 4, 4])
    #expect(pomodoro.calls.count == 8 && Set(pomodoro.calls).count == 8)
  }

  @Test(arguments: [(0.0, 0), (24.9, 0), (25, 1), (29.9, 1), (30, 2), (114.9, 6), (115, 7), (129.9, 7)])
  func theTimeTellsThePart(minute: Double, index: Int) { #expect(pomodoro.index(at: minutes(minute)) == index) }

  @Test func isOverAfterTheLongBreak() {
    #expect(pomodoro.index(at: minutes(130)) == nil && pomodoro.left(at: minutes(130)) == 0)
    #expect(pomodoro.event(after: 7) == .over(worked: 4) && pomodoro.event(after: 0) == .part(1))
  }

  @Test func theClockOfThePhoneWasSetBack() {
    #expect(pomodoro.index(at: minutes(-10)) == 0 && pomodoro.left(at: minutes(-10)) == 1_500)
  }

  @Test func sharesOfTheRim() {
    #expect(pomodoro.share(of: 0, at: minutes(27.5)) == 1)
    #expect(pomodoro.share(of: 1, at: minutes(27.5)) == 0.5)
    #expect(pomodoro.share(of: 2, at: minutes(27.5)) == 0)
  }

  @Test func aPauseStopsTheTime() {
    var held = pomodoro
    held.hold(at: minutes(10))
    held.hold(at: minutes(12))
    #expect(held.left(at: minutes(100)) == 900 && held.index(at: minutes(100)) == 0)

    held.goOn(at: minutes(100))
    #expect(held.pause == nil && held.left(at: minutes(100)) == 900 && held.end(of: 0) == minutes(115))
  }

  @Test func skippedWorkIsNotCounted() {
    var skipping = pomodoro
    skipping.skip(at: minutes(3))
    #expect(skipping.index(at: minutes(3)) == 1 && skipping.left(at: minutes(3)) == 300)
    #expect(skipping.worked(at: minutes(3)) == 0)

    // The break after it, and then a whole round.
    skipping.skip(at: minutes(4))
    #expect(skipping.index(at: minutes(4)) == 2 && skipping.worked(at: minutes(29)) == 1)
  }

  @Test func skippingEndsAPause() {
    var held = pomodoro
    held.hold(at: minutes(10))
    held.skip(at: minutes(50))
    #expect(held.pause == nil && held.index(at: minutes(50)) == 1 && held.end(of: 1) == minutes(55))
  }
}

struct PomodoroStoreTests {
  private final class Clock { var now = start }
  private final class Log { var events: [Pomodoro.Event] = [] }

  private let clock = Clock()
  private let phone = StubPhone()
  private let defaults = emptyDefaults()
  private let log = Log()

  private func store(isLive: Bool = false) -> PomodoroStore {
    PomodoroStore(
      defaults: defaults, phone: phone, words: Strings.Speech(.english).pomodoro,
      now: isLive ? { .now } : { [clock] in clock.now })
  }

  /// A cycle whose running part has only a moment left.
  private func ending(_ index: Int, in left: TimeInterval) -> Pomodoro {
    let before = Pomodoro.parts[...index].reduce(0) { $0 + $1.length }

    return Pomodoro(text: "", start: .now.addingTimeInterval(left - before))
  }

  private func wait(_ condition: () -> Bool) async {
    for _ in 0..<800 where !condition() { try? await Task.sleep(for: .milliseconds(5)) }
  }

  @Test func tellsThePhoneAboutEveryChange() async {
    let store = store()
    store.begin("report")
    await wait { phone.set.count == 8 }

    #expect(phone.set.values.sorted() == [25, 30, 55, 60, 85, 90, 115, 130].map(minutes))
    #expect(store.current?.text == "report" && store.index == 0)
    #expect(store.text() == "- | pomodoro | report | work, round 1 of 4, 25:00 left")
  }

  @Test func aPauseTakesTheCallsBack() async {
    let store = store()
    store.begin("")
    await wait { phone.set.count == 8 }
    clock.now = minutes(10)
    store.hold()
    #expect(phone.set.isEmpty && store.text().hasSuffix("15:00 left, paused"))

    clock.now = minutes(60)
    store.goOn()
    await wait { phone.set.count == 8 }
    #expect(phone.set.values.min() == minutes(75))
  }

  @Test func stopsWithTheRoundsThatWereDone() async {
    let store = store()
    store.begin("")
    clock.now = minutes(56)
    #expect(store.stop() == 2)
    try? await Task.sleep(for: .milliseconds(50))
    #expect(store.current == nil && phone.set.isEmpty && store.stop() == 0 && store.text().isEmpty)
    #expect(self.store().current == nil)
  }

  /// The plan of the first start was still being made.
  @Test func aQuickSecondStartLeavesOnePlan() async {
    let store = store()
    store.begin("a")
    store.begin("b")
    store.skip()
    await wait { phone.set.count == 7 }
    try? await Task.sleep(for: .milliseconds(50))

    #expect(phone.set.count == 7 && Set(phone.set.keys).isSubset(of: Set(store.current?.calls ?? [])))
  }

  @Test func goesOnAfterTheAppWasClosed() {
    store().begin("report")
    clock.now = minutes(31)
    let next = store()
    #expect(next.current?.text == "report" && next.index == 2)

    clock.now = minutes(131)
    #expect(store().current == nil)
  }

  @Test func skipsToTheNextPart() {
    let store = store()
    #expect(store.skip() == nil)
    store.begin("")
    #expect(store.skip() == .part(1) && store.index == 1)

    for _ in 2...7 { store.skip() }

    #expect(store.index == 7 && store.skip() == .over(worked: 0) && store.current == nil)
  }

  @Test func theNextPartBeginsByItselfWithASignal() async {
    PomodoroStore.save(ending(0, in: 2), in: defaults)
    let store = store(isLive: true)
    store.start(isAudible: { true }, isFree: { true }) { [log] in log.events.append($0) }
    #expect(store.index == 0)
    await wait { !log.events.isEmpty }

    #expect(log.events == [.part(1)] && store.index == 1 && store.current != nil)
    #expect(phone.shown == ["Break, five minutes."])
  }

  @Test func theLastBreakEndsIt() async {
    PomodoroStore.save(ending(7, in: 2), in: defaults)
    let store = store(isLive: true)
    store.start(isAudible: { true }, isFree: { true }) { [log] in log.events.append($0) }
    await wait { !log.events.isEmpty }

    #expect(log.events == [.over(worked: 4)] && store.current == nil)
  }

  /// The phone calls by itself, so there must not be a second signal.
  @Test func isSilentWhenItCannotBeHeard() async {
    PomodoroStore.save(ending(0, in: 2), in: defaults)
    let store = store(isLive: true)
    store.start(isAudible: { false }, isFree: { true }) { [log] in log.events.append($0) }
    await wait { store.index == 1 }
    try? await Task.sleep(for: .milliseconds(300))

    #expect(store.index == 1 && log.events.isEmpty && phone.shown.isEmpty)
  }

  @Test func theSignalWaitsUntilNobodySpeaks() async {
    final class Room { var isFree = false }

    let room = Room()
    PomodoroStore.save(ending(0, in: 2), in: defaults)
    let store = store(isLive: true)
    store.start(isAudible: { true }, isFree: { room.isFree }) { [log] in log.events.append($0) }
    await wait { store.index == 1 }
    try? await Task.sleep(for: .milliseconds(300))
    #expect(log.events.isEmpty)

    room.isFree = true
    await wait { !log.events.isEmpty }
    #expect(log.events == [.part(1)])
  }

  // MARK: - What Mia says

  @Test func answersInRussian() {
    let store = PomodoroStore(defaults: defaults, phone: phone, words: { _ in "" })
    #expect(store.perform(.stop, .russian) == "Помодоро сейчас не идёт.")
    #expect(store.perform(.start("Отчёт"), .russian) == "Запустила помодоро. Двадцать пять минут работы.")
    #expect(store.current?.text == "Отчёт")
    #expect(store.perform(.status, .russian).hasPrefix("Работа, отрезок один из четырёх. Осталось двадцать "))
    #expect(store.perform(.start(""), .russian).hasPrefix("Помодоро уже идёт. Работа"))
    #expect(store.perform(.pause, .russian) == "Поставила на паузу.")
    #expect(store.perform(.status, .russian).hasPrefix("Пауза. Работа"))
    #expect(store.perform(.start(""), .russian).hasPrefix("Продолжаем. Работа") && store.current?.pause == nil)
    #expect(store.perform(.skip, .russian) == "Перерыв, пять минут.")
    #expect(store.perform(.skip, .russian) == "За работу, отрезок два из четырёх.")
    #expect(store.perform(.restart, .russian).hasPrefix("Запустила") && store.current?.text == "Отчёт")
    #expect(store.perform(.stop, .russian) == "Остановила помодоро.")
  }

  @Test func countsTheRoundsAloud() {
    let russian = Strings.Speech(.russian)
    let english = Strings.Speech(.english)
    #expect(russian.pomodoroStopped(2) == "Остановила помодоро. Отрезков сделано: два.")
    #expect(russian.pomodoro(.over(worked: 4)) == "Помодоро закончен. Отрезков сделано: четыре.")
    #expect(russian.pomodoro(.part(7)) == "Большой перерыв, пятнадцать минут.")
    #expect(english.pomodoro(.part(2)) == "Back to work, round two of four.")
    #expect(english.pomodoroStopped(0) == "Pomodoro is off.")
  }

  @Test func theModelCanRunItToo() async throws {
    let store = store()
    let tool = PomodoroTool(store: store)
    let said = try await tool.run(["action": "start", "task": "Report"])
    #expect(store.current?.text == "Report" && tool.confirmation(of: [:], result: said) == said)

    let wrong = try await tool.run(["action": "dance", "task": ""])
    #expect(tool.confirmation(of: [:], result: wrong) == nil && store.current != nil)
  }

  // MARK: - Sound

  @Test(arguments: [Pomodoro.Event.part(1), .part(2), .part(7), .over(worked: 4)])
  func theSignalsAreSoundWithoutOverload(event: Pomodoro.Event) {
    let samples = Chime.signal(event)
    #expect(samples.allSatisfy { abs($0) < 0.95 } && samples.contains { abs($0) > 0.2 })
  }

  @Test func workAndBreakSoundDifferent() {
    #expect(Chime.signal(.part(1)) != Chime.signal(.part(2)) && Chime.signal(.part(1)) == Chime.signal(.part(7)))
    #expect(Chime.signal(.over(worked: 1)) == Chime.samples())
  }
}

struct PomodoroCommandTests {
  private func command(_ text: String, isRunning: Bool = false, hasTimers: Bool = false) -> PomodoroCommand? {
    PomodoroCommand(text, isRunning: isRunning, hasTimers: hasTimers)
  }

  /// The first ones are what the recognition really wrote.
  @Test(arguments: [
    "Начни помодора.", "Запусти Помодора.", "Запусти таймер Помадора.", "Start a Poma Doro.", "Startup Amadoro.",
    "Начни помодоро", "Мия, запусти, пожалуйста, помодоро", "Давай начнём помодоро", "Помодоро", "Помодоро, старт",
    "Поставь таймер помодоро", "Включи режим помодоро", "Начни сессию помодоро", "Запусти помидор",
    "Start a pomodoro", "Hey Mia, start the pomodoro timer please", "Let's start a pomodoro", "Start pomodoro now",
  ])
  func starts(text: String) { #expect(command(text) == .start("")) }

  @Test(arguments: [
    ("Начни Помодора, сценарий Рилса.", "Сценарий Рилса"), ("Включи Помадора для презентации.", "Презентации"),
    ("Запусти помодоро по задаче разобрать почту", "Разобрать почту"),
    ("Start a Pomodoro for the real script.", "Real script"), ("Start a pomodoro on taxes", "Taxes"),
  ])
  func startsWithATask(text: String, task: String) { #expect(command(text) == .start(task)) }

  @Test(arguments: [
    ("Останови Помадора.", PomodoroCommand.stop), ("Закончи Помадора.", .stop), ("Стоп Помадора.", .stop),
    ("Поставь Помадора на паузу.", .pause), ("Помодора на паузу.", .pause), ("Продолжи Помодора.", .resume),
    ("Сними помодоро с паузы", .resume), ("Начни Помодора заново.", .restart), ("Пропусти перерыв.", .skip),
    ("Следующий отрезок.", .skip), ("Закончи перерыв", .skip), ("Сколько осталось до перерыва?", .status),
    ("Сколько осталось?", .status), ("Сколько ещё минут помодоро?", .status), ("Помодоро", .status),
    ("Закончи сессию", .stop), ("Останови таймер", .stop), ("Выключи помодоро", .stop),
    ("Stop the Pomodoro.", .stop), ("Pause the Pomodoro.", .pause), ("Resume the Poma Doro.", .resume),
    ("Skip the break.", .skip), ("Next Pomodoro.", .skip), ("How much time is left?", .status),
    ("Restart the Pomodoro.", .restart), ("End the session", .stop), ("Turn off the pomodoro", .stop),
    ("Start the pomodoro again", .restart), ("Start the pomodoro over", .restart),
  ])
  func runningOne(text: String, expected: PomodoroCommand) { #expect(command(text, isRunning: true) == expected) }

  /// Stopping one that does not run is answered at once as well.
  @Test func namedCommandsAreUnderstoodWithoutOne() {
    #expect(command("Останови помодоро") == .stop && command("Pause the pomodoro") == .pause)
  }

  /// Without the word, and without a pomodoro, these are about something else.
  @Test(arguments: [
    "Пропусти перерыв", "Следующий отрезок", "Сколько осталось?", "Останови таймер", "Закончи сессию",
    "How much time is left?", "Skip the break",
  ])
  func needsARunningOne(text: String) { #expect(command(text) == nil) }

  @Test func anotherTimerComesFirst() {
    #expect(command("Останови таймер", isRunning: true, hasTimers: true) == nil)
    #expect(command("Сколько осталось?", isRunning: true, hasTimers: true) == nil)
    #expect(command("Сколько осталось до перерыва?", isRunning: true, hasTimers: true) == .status)
    #expect(command("Останови помодоро", isRunning: true, hasTimers: true) == .stop)
  }

  @Test(arguments: [
    // Real ones.
    "Купи помидоры", "Запиши купить помидоры", "Поставь помидоры в духовку", "Сколько стоят помидоры?",
    "Buy tomatoes",
    // Not now, or not at all.
    "Не начинай помодоро", "Запусти помодоро через час", "Начни помодоро в девять", "Start a pomodoro at nine",
    "Напомни начать помодоро", "Начни помодоро, если я не занят",
    // Another length.
    "Начни помодоро на сорок минут", "Начни помодоро 50 минут",
    // Questions.
    "Как начать помодоро?", "Что такое помодоро?", "What is a pomodoro?", "How do I start a pomodoro?",
    // Something else as well.
    "Начни помодоро и выключи свет", "Останови помодоро и включи музыку", "Start a pomodoro and turn on the lamp",
    "Начни помодоро, выключи вентилятор",
    "", "Выключи свет", "Поставь таймер на пять минут",
  ])
  func leavesTheRest(text: String) {
    #expect(command(text) == nil)
    #expect(command(text, isRunning: true) == nil)
  }

  /// With a pomodoro on, daily words must not run into it.
  @Test(arguments: [
    "Выключи свет", "Останови музыку", "Следующая песня", "Поставь музыку на паузу", "Продолжи рассказ",
    "Сколько времени?", "Сколько осталось до Нового года?", "Начни сначала", "Next song", "Stop", "Стоп",
    "Сколько осталось денег?", "Дальше",
  ])
  func leavesOtherThingsAlone(text: String) { #expect(command(text, isRunning: true) == nil) }
}
