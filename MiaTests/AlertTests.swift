import Foundation
import SwiftData
import Testing

@testable import Mia

final class StubPhone: PhoneAlerts {
  var isAllowed = true
  private(set) var set: [UUID: Date] = [:]
  private(set) var stopped: [UUID] = []
  private(set) var shown: [String] = []

  func isAllowed(for alert: Alert) -> Bool { isAllowed }

  func set(_ alert: Alert) async { set[alert.id] = alert.date }

  func remove(_ id: UUID) { set[id] = nil }

  func stop(_ series: UUID) { stopped.append(series) }

  func show(_ alert: Alert) { shown.append(alert.text) }
}

struct AlertStoreTests {
  private final class Clock { var now = Date(timeIntervalSince1970: 1_798_322_400) }

  private let clock = Clock()
  private let phone = StubPhone()
  private let container = Database.open(isStored: false)

  private func store(isLive: Bool = false) -> AlertStore {
    AlertStore(container, phone: phone, now: isLive ? { .now } : { [clock] in clock.now })
  }

  private func wait(_ condition: () -> Bool) async {
    for _ in 0..<600 where !condition() { try? await Task.sleep(for: .milliseconds(5)) }
  }

  @Test func runsSeveralTimersInTheOrderTheyEnd() async {
    let store = store()
    await store.addTimer(600, text: "pasta")
    await store.addTimer(60, text: "eggs")

    #expect(store.alerts.map(\.text) == ["eggs", "pasta"])
    #expect(store.alerts.map(\.number) == [2, 1])
    #expect(phone.set.count == 2)
    #expect(store.text().contains("1 | timer | pasta | set for 10:00 | 10:00 left"))
  }

  @Test func aFreeNumberIsUsedAgain() async {
    let store = store()

    for text in ["a", "b", "c"] { await store.addTimer(60, text: text) }

    #expect(store.cancel([2]).map(\.text) == ["b"])
    #expect(await store.addTimer(60, text: "d").number == 2)
    #expect(store.cancel([9]).isEmpty)
  }

  /// Every timer used to change its digits at a moment of its own.
  @Test func endsOnAWholeSecond() async {
    let store = store()
    clock.now = Date(timeIntervalSince1970: 1_798_322_400.4)
    await store.addTimer(60, text: "a")
    clock.now = Date(timeIntervalSince1970: 1_798_322_400.7)
    await store.addTimer(60, text: "b")
    #expect(store.alerts.map(\.date.timeIntervalSince1970) == [1_798_322_460, 1_798_322_461])

    _ = await store.change(1, left: 90)
    #expect(store.alerts.last?.date.timeIntervalSince1970 == 1_798_322_491)
  }

  @Test func changesTheRemainingTime() async {
    let store = store()
    let timer = await store.addTimer(60, text: "eggs")

    #expect(await store.change(1, left: 300) != nil)
    #expect(store.alerts.first?.date == clock.now.addingTimeInterval(300))
    #expect(phone.set[timer.id] == clock.now.addingTimeInterval(300))
    #expect(await store.change(7, left: 300) == nil)
  }

  @Test func aReminderIsSetOnThePhoneToo() async {
    let store = store()
    let date = clock.now.addingTimeInterval(86_400)
    let reminder = await store.addReminder("call", at: date)

    #expect(phone.set == [reminder.id: date])
    #expect(store.reminders.map(\.text) == ["call"])
    #expect(await store.change(1, left: 5) == nil)

    #expect(store.cancel([1]).count == 1)
    #expect(phone.set.isEmpty && store.reminders.isEmpty)
  }

  @Test func theSameReminderIsKeptOnce() async {
    let store = store()
    let date = clock.now.addingTimeInterval(100)
    let first = await store.addReminder("call", at: date)

    #expect(await store.addReminder("call", at: date) == first)
    await store.addReminder("call", at: date.addingTimeInterval(60))
    #expect(store.reminders.count == 2)
  }

  @Test func aReminderStaysUntilItIsTickedOff() async {
    let first = store()
    first.start(isAudible: { true }, onDue: {})
    let reminder = await first.addReminder("call", at: clock.now.addingTimeInterval(-1))
    await first.addTimer(-1, text: "eggs")
    await wait { first.due.count == 2 }

    #expect(first.reminders.isEmpty)
    #expect(first.past.map(\.text) == ["call"])

    clock.now += 600
    let second = store()
    #expect(second.past == [reminder] && second.alerts.isEmpty)

    second.remove(reminder.id)
    #expect(second.past.isEmpty && store().past.isEmpty)
  }

  @Test func aReminderCanBeChangedBeforeAndAfterItsTime() async {
    let store = store()
    let reminder = await store.addReminder("call", at: clock.now.addingTimeInterval(100))
    let later = clock.now.addingTimeInterval(500)
    await store.change(reminder.id, text: "write", date: later)

    #expect(store.reminders.map(\.text) == ["write"] && phone.set == [reminder.id: later])

    clock.now += 1_000
    let next = self.store()
    let new = clock.now.addingTimeInterval(50)
    await next.change(reminder.id, text: "write", date: new)
    #expect(next.past.isEmpty && next.reminders.map(\.date) == [new])

    let timer = await next.addTimer(60, text: "eggs")
    await next.change(timer.id, text: "x", date: new)
    #expect(next.alerts.contains(timer))
  }

  @Test func aRepeatedReminderComesBack() async throws {
    let store = store()
    let anchor = clock.now
    let alert = await store.addReminder("water", at: anchor.addingTimeInterval(1), every: .daily)
    store.start(isAudible: { true }, onDue: {})
    clock.now += 2
    await wait { !store.past.isEmpty }

    let next = try #require(store.reminders.first)
    #expect(store.past.map(\.id) == [alert.id] && next.id != alert.id && next.text == "water")
    #expect(Calendar.current.dateComponents([.day], from: alert.date, to: next.date).day == 1)
    #expect(store.editable(store.past[0]) == next)
    await wait { phone.set[next.id] != nil }
    #expect(phone.set[next.id] == next.date)

    // Ticked off is only this once.
    store.remove(alert.id)
    #expect(store.reminders == [next] && phone.stopped.isEmpty)

    #expect(store.cancel([next.number]).count == 1)
    #expect(store.reminders.isEmpty && phone.stopped == [next.repeats?.series])
  }

  /// A week without the app is one reminder to tick off, not seven.
  @Test func aRepeatedReminderCatchesUpAfterAWeek() async throws {
    let first = store()
    await first.addReminder("water", at: clock.now.addingTimeInterval(60), every: .daily)
    clock.now += 7 * 86_400 + 600

    for _ in 0..<2 {
      let again = store()
      #expect(again.past.count == 1 && again.reminders.count == 1)
      #expect(try abs(#require(again.past.first).date.timeIntervalSince(clock.now)) <= 3_600 + 600)
      #expect(try #require(again.reminders.first).date > clock.now)
    }

    clock.now += 86_400
    #expect(store().past.count == 1)
  }

  @Test func theRepetitionCanBeChanged() async throws {
    let store = store()
    let date = clock.now.addingTimeInterval(600)
    let alert = await store.addReminder("water", at: date, every: .weekly)
    await store.addReminder("water", at: date, every: .weekly)
    #expect(store.reminders.count == 1)

    await store.change(alert.id, text: "water", date: date, every: .monthly)
    #expect(self.store().reminders.map(\.repeats?.rule) == [.monthly])

    await store.change(alert.id, text: "water", date: date)
    #expect(self.store().reminders.map(\.repeats) == [nil] && phone.stopped.count == 2)
  }

  @Test func survivesARestartWithoutWhatIsLongOver() async {
    let first = store()
    await first.addTimer(60, text: "eggs")
    await first.addTimer(6_000, text: "bread")
    clock.now += 600

    #expect(store().alerts.map(\.text) == ["bread"])
  }

  @Test func ringsItselfAndTakesTheAlarmBack() async {
    let store = store(isLive: true)
    var calls = 0
    store.start(isAudible: { true }, onDue: { calls += 1 })
    await store.addTimer(0.2, text: "eggs")
    await store.addTimer(0.25, text: "pasta")
    #expect(store.due.isEmpty)
    await wait { store.due.count == 2 }

    #expect(store.due.map(\.text) == ["eggs", "pasta"])
    #expect(calls >= 1)
    #expect(store.alerts.isEmpty && phone.set.isEmpty)
    #expect(phone.shown == ["eggs", "pasta"])

    store.silence()
    #expect(store.due.isEmpty)
    #expect(store.text().contains("just ended | timer | eggs"))
  }

  @Test func leavesItToTheAlarmWhenItCannotRing() async {
    let store = store(isLive: true)
    var calls = 0
    store.start(isAudible: { false }, onDue: { calls += 1 })
    await store.addTimer(0.2, text: "eggs")
    await wait { store.alerts.isEmpty }

    #expect(phone.set.count == 1)
    #expect(store.due.isEmpty && calls == 0)
  }

  @Test func ringsItselfWhenThePhoneMayNot() async {
    phone.isAllowed = false
    let store = store(isLive: true)
    var calls = 0
    store.start(isAudible: { false }, onDue: { calls += 1 })
    await store.addTimer(0.2, text: "eggs")
    await store.addReminder("call", at: .now.addingTimeInterval(0.25))
    await wait { store.alerts.isEmpty }

    #expect(store.due.map(\.text) == ["eggs", "call"])
    #expect(calls >= 1)
  }

  @Test func forgetsWhatEndedLongAgo() async {
    let store = store(isLive: false)
    store.start(isAudible: { true }, onDue: {})
    await store.addTimer(-1, text: "eggs")
    await wait { !store.due.isEmpty }
    store.silence()
    #expect(store.text().contains("eggs"))
    clock.now += 400
    #expect(store.text().isEmpty)
  }
}

struct RepeatTests {
  private let calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Australia/Hobart") ?? .gmt

    return calendar
  }()

  private func dates(_ rule: Repeat.Rule, _ anchor: String, _ count: Int, now: String? = nil) throws -> [String] {
    let zone = calendar.timeZone
    let anchor = try #require(AlertText.date(anchor, timeZone: zone))
    let repeats = Repeat(rule: rule, anchor: anchor)
    let now = now.flatMap { AlertText.date($0, timeZone: zone) } ?? .distantPast
    var date = try #require(repeats.first(now: now, calendar: calendar))
    var all = [date]

    while all.count < count {
      date = try #require(repeats.next(after: date, calendar: calendar))
      all.append(date)
    }

    return all.map {
      let parts = calendar.dateComponents([.month, .day, .hour, .minute], from: $0)

      return "\(parts.day ?? 0).\(parts.month ?? 0) \(parts.hour ?? 0):\(parts.minute ?? 0)"
    }
  }

  @Test func theLastDayOfEveryMonth() throws {
    #expect(
      try dates(.monthEnd, "2027-12-05T18:30", 5) == [
        "31.12 18:30", "31.1 18:30", "29.2 18:30", "31.3 18:30", "30.4 18:30",
      ])
    #expect(try dates(.monthEnd, "2026-12-31T09:00", 2, now: "2026-12-31T09:01") == ["31.1 9:0", "28.2 9:0"])
  }

  @Test func aDayOfTheMonth() throws {
    #expect(try dates(.monthly, "2026-12-13T09:00", 2, now: "2026-12-27T12:00") == ["13.1 9:0", "13.2 9:0"])
    // A short month takes its last day, and then it is the 31st again.
    #expect(try dates(.monthly, "2027-01-31T09:00", 4) == ["31.1 9:0", "28.2 9:0", "31.3 9:0", "30.4 9:0"])
  }

  @Test func weeksDaysAndYears() throws {
    #expect(try dates(.biweekly, "2026-12-30T10:00", 3) == ["30.12 10:0", "13.1 10:0", "27.1 10:0"])
    #expect(try dates(.weekly, "2026-12-30T10:00", 2) == ["30.12 10:0", "6.1 10:0"])
    #expect(try dates(.weekdays, "2027-01-01T08:00", 3) == ["1.1 8:0", "4.1 8:0", "5.1 8:0"])
    #expect(try dates(.weekdays, "2027-01-02T08:00", 1) == ["4.1 8:0"])
    #expect(try dates(.yearly, "2028-02-29T08:00", 2) == ["29.2 8:0", "28.2 8:0"])
    // The clocks change on the 4th of April, the time on the wall does not.
    #expect(try dates(.daily, "2027-04-03T09:00", 3) == ["3.4 9:0", "4.4 9:0", "5.4 9:0"])
  }
}

/// Lists made by the version before repeated reminders have to open, or they would be gone.
struct DatabaseTests {
  enum Old {
    @Model final class AlertRecord {
      @Attribute(.unique) var id: UUID
      var number: Int
      var length: Double?
      var text: String
      var date: Date

      init(text: String) {
        id = UUID()
        number = 1
        self.text = text
        date = .distantFuture
      }
    }
  }

  @Test func opensTheListsOfTheVersionBefore() throws {
    let url = URL.temporaryDirectory.appending(path: "\(UUID().uuidString).store")

    do {
      let old = try ModelContainer(for: Old.AlertRecord.self, configurations: ModelConfiguration(url: url))
      old.mainContext.insert(Old.AlertRecord(text: "call"))
      try old.mainContext.save()
    }

    let schema = Schema(Database.models)
    let new = try ModelContainer(
      for: schema, configurations: ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none))
    #expect(AlertBook(new).load().map(\.text) == ["call"])
  }
}

struct AlertTextTests {
  private let zone = TimeZone(identifier: "Australia/Hobart") ?? .gmt

  @Test(arguments: [
    (0.0, "00:00"), (0.2, "00:01"), (272, "04:32"), (3_600, "1:00:00"), (3_872, "1:04:32"), (-5, "00:00"),
  ])
  func showsTheTimeLeft(seconds: Double, text: String) { #expect(Alert.clock(seconds) == text) }

  @Test(arguments: [
    ("2026-12-28T18:30", 18, 30), ("2026-12-28", 9, 0), ("2026-12-28T07:05:00", 7, 5), ("2026-12-28 07:05", 7, 5),
  ])
  func readsALocalTime(text: String, hour: Int, minute: Int) throws {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = zone
    let date = try #require(AlertText.date(text, timeZone: zone))
    let parts = calendar.dateComponents([.day, .hour, .minute], from: date)

    #expect(parts.day == 28 && parts.hour == hour && parts.minute == minute)
  }

  @Test(arguments: ["", "tomorrow", "2026-02-31", "2026-13-01", "2026-12-28T25:00", "18:30"])
  func refusesOddTimes(text: String) { #expect(AlertText.date(text, timeZone: zone) == nil) }

  @Test(arguments: [Chime.samples(), Chime.cue()])
  func theChimesAreSoundWithoutOverload(samples: [Float]) {
    #expect(samples.allSatisfy { abs($0) < 0.95 })
    #expect(samples.contains { abs($0) > 0.2 })
    #expect(abs(samples[0]) < 0.01 && abs(samples[samples.count - 1]) < 0.02)
  }

  /// The first cue was called harsh and ringing: it had loud overtones that do not belong to its note.
  @Test func theCueIsNearlyAPureTone() {
    let samples = Chime.cue()

    func strength(_ tone: Double) -> Double {
      var (real, other) = (0.0, 0.0)

      for (index, sample) in samples.enumerated() {
        let phase = 2 * Double.pi * tone * Double(index) / PokkaVoice.sampleRate
        real += Double(sample) * cos(phase)
        other += Double(sample) * sin(phase)
      }

      return (real * real + other * other).squareRoot()
    }

    let note = strength(523.25)
    #expect(stride(from: 1_000.0, to: 6_000, by: 10).allSatisfy { strength($0) < note * 0.12 })
  }

  /// It comes while the user may already be speaking.
  @Test func theCueIsShort() {
    #expect(Double(Chime.cue().count) / PokkaVoice.sampleRate < 0.5)
    #expect(Chime.samples().count > 2 * Chime.cue().count)
  }
}

struct AlertToolTests {
  private let store = AlertStore(Database.open(isStored: false), phone: StubPhone())

  @Test func setsATimerAndSaysTheWordsOfTheModel() async throws {
    let tool = SetTimerTool(store: store)
    let input: JSONValue = ["seconds": 600, "label": "макароны", "confirmation": "Поставила на десять минут"]
    let result = try await tool.run(input)

    #expect(store.alerts.first?.text == "макароны")
    #expect(tool.confirmation(of: input, result: result) == "Поставила на десять минут.")
  }

  @Test(arguments: [0, -5, 90_000])
  func refusesOddLengths(seconds: Int) async throws {
    let tool = SetTimerTool(store: store)
    let input: JSONValue = ["seconds": .number(Double(seconds)), "label": "x", "confirmation": "Поставила"]
    let result = try await tool.run(input)

    #expect(store.alerts.isEmpty)
    #expect(tool.confirmation(of: input, result: result) == nil)
  }

  @Test func readsWhatIsComingAndWhatIsNotTickedOff() async throws {
    let tool = ReadAlertsTool(store: store)
    #expect(try await tool.run([:]) == "No timers and no reminders.")

    store.start(isAudible: { true }, onDue: {})
    await store.addReminder("call", at: .now.addingTimeInterval(-1))
    await store.addReminder("write", at: .now.addingTimeInterval(600))

    for _ in 0..<600 where store.past.isEmpty { try? await Task.sleep(for: .milliseconds(5)) }

    let text = try await tool.run([:])
    #expect(text.contains("reminder | write") && text.contains("not ticked off | reminder | call"))
  }

  @Test func changesAndCancels() async throws {
    _ = try await SetTimerTool(store: store).run(["seconds": 600, "label": "a"])

    #expect(try await ChangeTimerTool(store: store).run(["number": 1, "seconds_left": 60]) == "Changed.")
    #expect(try await ChangeTimerTool(store: store).run(["number": 2, "seconds_left": 60]).hasPrefix("Error"))
    #expect(try await CancelAlertTool(store: store).run(["numbers": [2]]).hasPrefix("Error"))
    #expect(try await CancelAlertTool(store: store).run(["numbers": [1]]) == "Cancelled.")
    #expect(store.alerts.isEmpty)
  }

  /// "In two hours" was once confirmed as "tomorrow at eleven".
  @Test(arguments: [
    ("2026-12-27T23:18", "Напомню завтра в одиннадцать", nil), ("2026-12-27T23:18", "Напомню через два часа", "."),
    ("2026-12-27T23:18", "Напомню сегодня в одиннадцать", "."), ("2026-12-28T09:00", "Напомню завтра в девять", "."),
    ("2026-12-28T09:00", "I'll remind you today at nine", nil), ("2026-12-29T09:00", "Напомню послезавтра", "."),
    ("2026-12-29T09:00", "Напомню завтра", nil), ("2026-12-29T09:00", "Will do, the day after tomorrow", "."),
    ("2026-12-28T09:00", "Напомню послезавтра", nil),
  ])
  func neverConfirmsAnotherDay(time: String, words: String, end: String?) throws {
    let now = try #require(AlertText.date("2026-12-27T21:18"))
    let input: JSONValue = ["text": "x", "time": .string(time), "confirmation": .string(words)]

    #expect(
      SetReminderTool(store: store, now: { now }).confirmation(of: input, result: "Reminder 1 is set.")
        == end.map { words + $0 })
  }

  @Test func remindsOnlyInTheFuture() async throws {
    let now = try #require(AlertText.date("2026-12-27T12:00"))
    let tool = SetReminderTool(store: store, now: { now })

    #expect(try await tool.run(["text": "call", "time": "2099-12-28"]).contains("09:00"))
    #expect(try await tool.run(["text": "call", "time": "2026-12-27T11:00"]).hasPrefix("Error"))
    #expect(try await tool.run(["text": " ", "time": "2099-12-28"]).hasPrefix("Error"))
    #expect(try await tool.run(["text": "call", "time": "soon"]).hasPrefix("Error"))
    #expect(store.alerts.count == 1)
  }

  @Test func neverMakesUpAReminder() async throws {
    let result = try await SetReminderTool(store: store).run(["text": "Напоминание", "time": "2099-12-05T10:00"])

    #expect(result.contains("Nothing was added") && store.alerts.isEmpty)
  }

  @Test func remindsAgainAndAgain() async throws {
    let tool = SetReminderTool(store: store)
    let result = try await tool.run(["text": "Счета", "time": "2099-12-05T10:00", "repeat": "last_day_of_month"])

    #expect(result.contains("31 December 2099") && result.contains("repeats last_day_of_month"))
    #expect(store.text().hasSuffix("| repeats last_day_of_month"))
    // The first time may lie behind, the next one does not.
    #expect(try await !tool.run(["text": "x", "time": "2020-01-13T10:00", "repeat": "monthly"]).hasPrefix("Error"))
    #expect(try await tool.run(["text": "x", "time": "2099-12-05", "repeat": "hourly"]).hasPrefix("Error"))
    #expect(store.reminders.count == 2)
  }
}
