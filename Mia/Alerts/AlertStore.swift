import Foundation
import Observation
import SwiftData

/// Keeps timers and reminders over restarts and tells when one is due.
@Observable
final class AlertStore {
  // MARK: - Properties

  /// Still to come, the next one first.
  private(set) var alerts: [Alert] = []
  /// Ringing right now.
  private(set) var due: [Alert] = []
  /// Reminders whose time has come. They stay until the user ticks them off.
  private(set) var past: [Alert] = []

  /// Reminders still to come.
  var reminders: [Alert] { alerts.filter { !$0.isTimer } }

  @ObservationIgnored private let book: AlertBook
  @ObservationIgnored private let phone: any PhoneAlerts
  @ObservationIgnored private let now: () -> Date
  @ObservationIgnored private var isAudible: () -> Bool = { false }
  @ObservationIgnored private var onDue: () -> Void = {}
  @ObservationIgnored private var waiting: Task<Void, Never>?
  @ObservationIgnored private var ended: [(alert: Alert, date: Date)] = []

  /// The call of the phone is taken back this long before the time, when the app is going to ring itself.
  private static let headStart: TimeInterval = 1
  /// Something that ended while the app was closed is not said later than this.
  private static let lateness: TimeInterval = 60
  /// "Five more minutes" is possible this long after the end.
  private static let memory: TimeInterval = 180

  // MARK: - Initialization

  init(
    _ container: ModelContainer, phone: any PhoneAlerts, now: @escaping () -> Date = { .now }
  ) {
    book = AlertBook(container)
    self.phone = phone
    self.now = now
    let saved = book.load().sorted { $0.date < $1.date }
    let isOver = { (alert: Alert) in now().timeIntervalSince(alert.date) > Self.lateness }
    alerts = saved.filter { !isOver($0) }

    for alert in saved where isOver(alert) && !alert.isTimer { finish(alert) }

    save()
  }

  // MARK: - Interface

  /// `isAudible` tells whether the app can ring itself right now. Otherwise the phone does it.
  func start(isAudible: @escaping () -> Bool, onDue: @escaping () -> Void) {
    self.isAudible = isAudible
    self.onDue = onDue
    schedule()
    // The phone knows only a few times ahead.
    setOnPhone(reminders.filter { $0.repeats != nil })
  }

  @discardableResult
  func addTimer(_ length: TimeInterval, text: String) async -> Alert {
    let alert = Alert(
      id: UUID(), number: freeNumber, kind: .timer(length: length), text: text, date: end(in: length))
    insert(alert)
    await phone.set(alert)

    return alert
  }

  /// The same one twice is never wanted.
  @discardableResult
  func addReminder(_ text: String, at date: Date, every rule: Repeat.Rule? = nil) async -> Alert {
    let alert = reminder(UUID(), text, date, rule.map { Repeat(rule: $0, anchor: date) })
    let known = reminders.first {
      $0.text == text && $0.date == alert.date && $0.repeats?.rule == rule
    }

    if let known { return known }

    insert(alert)
    await phone.set(alert)

    return alert
  }

  /// A new text or time, also for one whose time has come: then it waits again.
  func change(_ id: UUID, text: String, date: Date, every rule: Repeat.Rule? = nil) async {
    guard let old = (alerts + past).first(where: { $0.id == id && !$0.isTimer }) else { return }

    takeBack(old)
    alerts.removeAll { $0.id == id }
    past.removeAll { $0.id == id }
    let series = old.repeats?.series ?? UUID()
    let alert = reminder(id, text, date, rule.map { Repeat(rule: $0, anchor: date, series: series) })
    insert(alert)
    await phone.set(alert)
  }

  /// Takes a reminder off the list. Before its time one that repeats is gone for good, after it only this once.
  func remove(_ id: UUID) {
    if let coming = alerts.first(where: { $0.id == id }) { takeBack(coming) } else { phone.remove(id) }

    alerts.removeAll { $0.id == id }
    past.removeAll { $0.id == id }
    save()
    schedule()
  }

  /// Gives a running timer another remaining time.
  func change(_ number: Int, left: TimeInterval) async -> Alert? {
    guard let index = alerts.firstIndex(where: { $0.number == number && $0.isTimer }) else { return nil }

    phone.remove(alerts[index].id)
    var alert = alerts.remove(at: index)
    alert.date = end(in: left)
    insert(alert)
    await phone.set(alert)

    return alert
  }

  func cancel(_ numbers: [Int]) -> [Alert] {
    let cancelled = alerts.filter { numbers.contains($0.number) }

    for alert in cancelled { takeBack(alert) }

    alerts.removeAll { numbers.contains($0.number) }
    save()
    schedule()

    return cancelled
  }

  /// Somebody has heard it.
  func silence() {
    ended += due.map { ($0, now()) }
    due = []
  }

  /// For the instructions of the model.
  func text() -> String {
    ended.removeAll { now().timeIntervalSince($0.date) > Self.memory }

    return AlertText.list(alerts, ended: ended.map(\.alert), now: now())
  }

  /// What an entry of the list stands for when it is opened: of a series the one that is still to come.
  func editable(_ alert: Alert) -> Alert {
    guard let series = alert.repeats?.series else { return alert }

    return alerts.first { $0.repeats?.series == series } ?? alert
  }

  // MARK: - Private

  private func reminder(_ id: UUID, _ text: String, _ date: Date, _ repeats: Repeat?) -> Alert {
    Alert(
      id: id, number: freeNumber, kind: .reminder, text: text, date: repeats?.first(now: now()) ?? date,
      repeats: repeats)
  }

  private func takeBack(_ alert: Alert) {
    phone.remove(alert.id)

    if let series = alert.repeats?.series { phone.stop(series) }
  }

  private func setOnPhone(_ alerts: [Alert]) {
    guard !alerts.isEmpty else { return }

    Task { for alert in alerts { await phone.set(alert) } }
  }

  /// The time of a reminder has come: it waits to be ticked off, and its next time is planned. Of a series only the last
  /// one waits, nobody wants to tick off a week of the same.
  @discardableResult
  private func finish(_ alert: Alert) -> Alert? {
    guard let repeats = alert.repeats else {
      past.append(alert)

      return nil
    }

    let isPlanned = alerts.contains { $0.repeats?.series == repeats.series }
    var over = alert

    if !isPlanned { over.date = repeats.last(from: alert.date, now: now()) }

    past.removeAll { $0.repeats?.series == repeats.series }
    past.append(over)

    guard !isPlanned, let date = repeats.next(after: over.date) else { return nil }

    let next = Alert(
      id: UUID(), number: freeNumber, kind: .reminder, text: alert.text, date: date, repeats: repeats)
    alerts.append(next)
    alerts.sort { $0.date < $1.date }

    return next
  }

  /// On a whole second, so that all timers and the dot on the dial move together.
  private func end(in length: TimeInterval) -> Date {
    Date(timeIntervalSince1970: now().addingTimeInterval(length).timeIntervalSince1970.rounded())
  }

  private var freeNumber: Int { (1...).first { number in !alerts.contains { $0.number == number } } ?? 0 }

  private func insert(_ alert: Alert) {
    alerts.append(alert)
    alerts.sort { $0.date < $1.date }
    save()
    schedule()
  }

  private func save() { book.save(alerts + past) }

  /// Sleeps until the next one. The sleep ends late when the app was in the background, so the time is read again.
  private func schedule() {
    waiting?.cancel()

    guard let next = alerts.first else { return }

    waiting = Task { [weak self] in
      guard let self, await sleep(until: next.date.addingTimeInterval(-Self.headStart)) else { return }

      let rings = isAudible() || !phone.isAllowed(for: next)

      if rings { phone.remove(next.id) }

      guard await sleep(until: next.date) else { return }

      ring(rings)
    }
  }

  private func sleep(until date: Date) async -> Bool {
    while now() < date {
      let rest = min(date.timeIntervalSince(now()), 30)

      do { try await Task.sleep(for: .seconds(max(rest, 0.01))) } catch { return false }
    }

    return !Task.isCancelled
  }

  private func ring(_ isLoud: Bool) {
    let time = now()
    let over = alerts.filter { $0.date <= time }
    alerts.removeAll { $0.date <= time }
    setOnPhone(over.filter { !$0.isTimer }.compactMap(finish))
    save()

    let fresh = isLoud ? over.filter { time.timeIntervalSince($0.date) <= Self.lateness } : []
    ended += over.filter { alert in !fresh.contains { $0.id == alert.id } }.map { ($0, time) }

    if !fresh.isEmpty {
      for alert in fresh {
        phone.remove(alert.id)
        phone.show(alert)
      }

      due += fresh
      onDue()
    }

    schedule()
  }
}
