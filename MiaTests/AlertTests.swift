import Foundation
import Testing

@testable import Mia

final class StubAlarms: SystemAlarms {
  var isAllowed = true
  private(set) var set: [UUID: Date] = [:]

  func set(_ alert: Alert) async { set[alert.id] = alert.date }

  func remove(_ id: UUID) { set[id] = nil }
}

final class StubReminders: ReminderBook {
  var isAllowed = true
  private(set) var entries: [String: String] = [:]

  func add(_ text: String, at date: Date) async -> String? {
    guard isAllowed else { return nil }

    let id = "entry \(entries.count)"
    entries[id] = text

    return id
  }

  func remove(_ id: String) { entries[id] = nil }
}

struct AlertStoreTests {
  private final class Clock { var now = Date(timeIntervalSince1970: 1_798_322_400) }

  private let clock = Clock()
  private let alarms = StubAlarms()
  private let reminders = StubReminders()
  private let name = UUID().uuidString

  private func store(isLive: Bool = false) -> AlertStore {
    AlertStore(
      defaults: emptyDefaults(name), alarms: alarms, reminders: reminders,
      now: isLive ? { .now } : { [clock] in clock.now })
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
    #expect(alarms.set.count == 2)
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
    #expect(alarms.set[timer.id] == clock.now.addingTimeInterval(300))
    #expect(await store.change(7, left: 300) == nil)
  }

  @Test func aReminderGoesToTheListOfThePhone() async {
    let store = store()
    let date = clock.now.addingTimeInterval(86_400)
    await store.addReminder("call", at: date)

    #expect(Array(reminders.entries.values) == ["call"])
    #expect(alarms.set.isEmpty)
    #expect(await store.change(1, left: 5) == nil)

    #expect(store.cancel([1]).count == 1)
    #expect(reminders.entries.isEmpty)
  }

  @Test func withoutTheListTheAlarmReminds() async {
    reminders.isAllowed = false
    await store().addReminder("call", at: clock.now.addingTimeInterval(100))

    #expect(alarms.set.count == 1)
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
    #expect(store.alerts.isEmpty && alarms.set.isEmpty)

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

    #expect(alarms.set.count == 1)
    #expect(store.due.isEmpty && calls == 0)
  }

  @Test func ringsItselfWhenThePhoneMayNot() async {
    alarms.isAllowed = false
    let store = store(isLive: true)
    var calls = 0
    store.start(isAudible: { false }, onDue: { calls += 1 })
    await store.addTimer(0.2, text: "eggs")
    await store.addReminder("call", at: .now.addingTimeInterval(0.25))
    await wait { store.alerts.isEmpty }

    #expect(store.due.map(\.text) == ["eggs"])
    #expect(calls == 1)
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

  /// It comes while the user may already be speaking.
  @Test func theCueIsShort() {
    #expect(Double(Chime.cue().count) / PokkaVoice.sampleRate < 0.5)
    #expect(Chime.samples().count > 2 * Chime.cue().count)
  }
}

struct AlertToolTests {
  private let store = AlertStore(defaults: emptyDefaults(), alarms: StubAlarms(), reminders: StubReminders())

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

  @Test func changesAndCancels() async throws {
    _ = try await SetTimerTool(store: store).run(["seconds": 600, "label": "a"])

    #expect(try await ChangeTimerTool(store: store).run(["number": 1, "seconds_left": 60]) == "Changed.")
    #expect(try await ChangeTimerTool(store: store).run(["number": 2, "seconds_left": 60]).hasPrefix("Error"))
    #expect(try await CancelAlertTool(store: store).run(["numbers": [2]]).hasPrefix("Error"))
    #expect(try await CancelAlertTool(store: store).run(["numbers": [1]]) == "Cancelled.")
    #expect(store.alerts.isEmpty)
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
}
