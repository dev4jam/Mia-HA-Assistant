import Foundation
import Observation

/// Keeps timers and reminders over restarts and tells when one is due.
@Observable
final class AlertStore {
  // MARK: - Properties

  /// Still to come, the next one first.
  private(set) var alerts: [Alert] = []
  /// Ringing right now.
  private(set) var due: [Alert] = []

  @ObservationIgnored private let defaults: UserDefaults
  @ObservationIgnored private let alarms: any SystemAlarms
  @ObservationIgnored private let reminders: any ReminderBook
  @ObservationIgnored private let now: () -> Date
  @ObservationIgnored private var isAudible: () -> Bool = { false }
  @ObservationIgnored private var onDue: () -> Void = {}
  @ObservationIgnored private var waiting: Task<Void, Never>?
  @ObservationIgnored private var ended: [(alert: Alert, date: Date)] = []

  private static let key = "alerts"
  /// The alarm of the phone is taken back this long before the time, when the app is going to ring itself.
  private static let headStart: TimeInterval = 1
  /// Something that ended while the app was closed is not said later than this.
  private static let lateness: TimeInterval = 60
  /// "Five more minutes" is possible this long after the end.
  private static let memory: TimeInterval = 180

  // MARK: - Initialization

  init(
    defaults: UserDefaults, alarms: any SystemAlarms = PhoneAlarms(), reminders: any ReminderBook = AppleReminders(),
    now: @escaping () -> Date = { .now }
  ) {
    self.defaults = defaults
    self.alarms = alarms
    self.reminders = reminders
    self.now = now
    alerts = defaults.data(forKey: Self.key).flatMap { try? JSONDecoder().decode([Alert].self, from: $0) } ?? []
    alerts.removeAll { now().timeIntervalSince($0.date) > Self.lateness }
  }

  // MARK: - Interface

  /// `isAudible` tells whether the app can ring itself right now. Otherwise the alarm of the phone does it.
  func start(isAudible: @escaping () -> Bool, onDue: @escaping () -> Void) {
    self.isAudible = isAudible
    self.onDue = onDue
    schedule()
  }

  @discardableResult
  func addTimer(_ length: TimeInterval, text: String) async -> Alert {
    let alert = Alert(
      id: UUID(), number: freeNumber, kind: .timer(length: length), text: text, date: end(in: length))
    insert(alert)
    await alarms.set(alert)

    return alert
  }

  /// The entry in Apple's Reminders reaches all devices of the user. Without the permission the alarm of the phone
  /// stands in for it.
  @discardableResult
  func addReminder(_ text: String, at date: Date) async -> Alert {
    var alert = Alert(id: UUID(), number: freeNumber, kind: .reminder, text: text, date: date)
    // Held before the wait, so that two at once do not get the same number.
    insert(alert)
    alert.entry = await reminders.add(text, at: date)

    guard let index = alerts.firstIndex(where: { $0.id == alert.id }) else { return alert }

    alerts[index].entry = alert.entry
    save()

    if alert.entry == nil { await alarms.set(alert) }

    return alert
  }

  /// Gives a running timer another remaining time.
  func change(_ number: Int, left: TimeInterval) async -> Alert? {
    guard let index = alerts.firstIndex(where: { $0.number == number && $0.isTimer }) else { return nil }

    alarms.remove(alerts[index].id)
    var alert = alerts.remove(at: index)
    alert.date = end(in: left)
    insert(alert)
    await alarms.set(alert)

    return alert
  }

  func cancel(_ numbers: [Int]) -> [Alert] {
    let cancelled = alerts.filter { numbers.contains($0.number) }

    for alert in cancelled {
      alarms.remove(alert.id)

      if let entry = alert.entry { reminders.remove(entry) }
    }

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

  // MARK: - Private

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

  private func save() { defaults.set(try? JSONEncoder().encode(alerts), forKey: Self.key) }

  /// Sleeps until the next one. The sleep ends late when the app was in the background, so the time is read again.
  private func schedule() {
    waiting?.cancel()

    guard let next = alerts.first else { return }

    waiting = Task { [weak self] in
      guard let self, await sleep(until: next.date.addingTimeInterval(-Self.headStart)) else { return }

      let rings = isAudible() || !isLeftToThePhone(next.id)

      if rings { alarms.remove(next.id) }

      guard await sleep(until: next.date) else { return }

      ring(rings)
    }
  }

  /// Whether something outside the app calls: the alarm of the phone or Apple's Reminders.
  private func isLeftToThePhone(_ id: UUID) -> Bool {
    alarms.isAllowed || alerts.contains { $0.id == id && $0.entry != nil }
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
    save()

    let fresh = isLoud ? over.filter { time.timeIntervalSince($0.date) <= Self.lateness } : []
    ended += over.filter { alert in !fresh.contains { $0.id == alert.id } }.map { ($0, time) }

    if !fresh.isEmpty {
      for alert in fresh { alarms.remove(alert.id) }

      due += fresh
      onDue()
    }

    schedule()
  }
}
