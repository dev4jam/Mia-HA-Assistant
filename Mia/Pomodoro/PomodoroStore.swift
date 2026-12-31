import Foundation
import Observation

/// Runs one pomodoro from part to part and gives a signal at every change.
@Observable
final class PomodoroStore {
  // MARK: - Properties

  private(set) var current: Pomodoro?
  /// The running part. The screen and the Live Activity follow it.
  private(set) var index = 0

  @ObservationIgnored private let defaults: UserDefaults
  @ObservationIgnored private let phone: any PhoneAlerts
  @ObservationIgnored private let words: (Pomodoro.Event) -> String
  @ObservationIgnored private let now: () -> Date
  @ObservationIgnored private var isAudible: () -> Bool = { false }
  @ObservationIgnored private var isFree: () -> Bool = { true }
  @ObservationIgnored private var signal: (Pomodoro.Event) -> Void = { _ in }
  @ObservationIgnored private var waiting: Task<Void, Never>?
  @ObservationIgnored private var planning: Task<Void, Never>?
  @ObservationIgnored private var signalling: Task<Void, Never>?

  private static let key = "pomodoro"
  /// The call of the phone is taken back this long before the time, when the app is going to give the signal itself.
  private static let headStart: TimeInterval = 1
  /// After a longer sleep of the app the phone has already called.
  private static let lateness: TimeInterval = 5

  // MARK: - Initialization

  /// `words` is what the phone shows when it has to call by itself.
  init(
    defaults: UserDefaults, phone: any PhoneAlerts, words: @escaping (Pomodoro.Event) -> String,
    now: @escaping () -> Date = { .now }
  ) {
    self.defaults = defaults
    self.phone = phone
    self.words = words
    self.now = now
    let saved = defaults.data(forKey: Self.key).flatMap { try? JSONDecoder().decode(Pomodoro.self, from: $0) }

    if let saved, saved.calls.count == Pomodoro.parts.count, let index = saved.index(at: now()) {
      current = saved
      self.index = index
    } else {
      Self.save(nil, in: defaults)
    }
  }

  // MARK: - Interface

  /// `isAudible`: the app can give the signal itself. `isFree`: nobody speaks right now, neither the user nor Mia.
  func start(
    isAudible: @escaping () -> Bool, isFree: @escaping () -> Bool, signal: @escaping (Pomodoro.Event) -> Void
  ) {
    self.isAudible = isAudible
    self.isFree = isFree
    self.signal = signal
    schedule()
  }

  func begin(_ text: String) { use(Pomodoro(text: text, start: now())) }

  func hold() { change { $0.hold(at: now()) } }

  func goOn() { change { $0.goOn(at: now()) } }

  /// The next part begins at once. Returns what begins, and nothing without a pomodoro.
  @discardableResult
  func skip() -> Pomodoro.Event? {
    guard let current, let index = current.index(at: now()) else { return nil }

    var next = current
    next.skip(at: now())
    use(next)

    return next.event(after: index)
  }

  /// Returns how many rounds were done.
  @discardableResult
  func stop() -> Int {
    let worked = current?.worked(at: now()) ?? 0
    use(nil)

    return worked
  }

  /// The rest of the running part.
  func left() -> TimeInterval { current?.left(at: now()) ?? 0 }

  /// For the instructions of the model, in the form of the list of timers.
  func text() -> String {
    guard let current, let index = current.index(at: now()) else { return "" }

    let part =
      switch Pomodoro.parts[index].kind {
      case .work: "work, round \(Pomodoro.round(index)) of 4"
      case .rest: "break"
      case .longRest: "long break"
      }

    return "- | pomodoro | \(current.text) | \(part), \(Alert.clock(current.left(at: now()))) left"
      + (current.pause == nil ? "" : ", paused")
  }

  static func save(_ pomodoro: Pomodoro?, in defaults: UserDefaults) {
    defaults.set(pomodoro.flatMap { try? JSONEncoder().encode($0) }, forKey: key)
  }

  // MARK: - Private

  private func change(_ edit: (inout Pomodoro) -> Void) {
    guard var next = current else { return }

    edit(&next)
    use(next)
  }

  /// Everything the user changes comes through here.
  private func use(_ next: Pomodoro?) {
    signalling?.cancel()
    let old = current
    let index = next?.index(at: now())
    current = index == nil ? nil : next
    self.index = index ?? 0
    Self.save(current, in: defaults)
    plan(old)
    schedule()
  }

  /// Tells the phone when to call, for a time when the app is not running. One plan after the other: a slow call of the
  /// plan before must not come back.
  private func plan(_ old: Pomodoro?) {
    for id in old?.calls ?? [] { phone.remove(id) }

    let last = planning
    last?.cancel()
    let alerts = coming()
    planning = Task { [phone] in
      await last?.value

      for id in old?.calls ?? [] { phone.remove(id) }

      for alert in alerts where !Task.isCancelled { await phone.set(alert) }
    }
  }

  private func coming() -> [Alert] {
    guard let current, current.pause == nil else { return [] }

    return Pomodoro.parts.indices.dropFirst(index).map { call(current, $0) }
  }

  private func call(_ pomodoro: Pomodoro, _ index: Int) -> Alert {
    Alert(
      id: pomodoro.calls[index], number: 0, kind: .timer(length: Pomodoro.parts[index].length),
      text: words(pomodoro.event(after: index)), date: pomodoro.end(of: index))
  }

  private func schedule() {
    waiting?.cancel()

    guard let current, current.pause == nil else { return }

    let call = call(current, index)
    waiting = Task { [weak self] in
      guard let self, await sleep(until: call.date.addingTimeInterval(-Self.headStart)) else { return }

      let isOwn = isAudible() || !phone.isAllowed(for: call)

      if isOwn { phone.remove(call.id) }

      guard await sleep(until: call.date) else { return }

      pass(call, isOwn: isOwn)
    }
  }

  /// The sleep ends late when the app was in the background, so the time is read again.
  private func sleep(until date: Date) async -> Bool {
    while now() < date {
      let rest = min(date.timeIntervalSince(now()), 30)

      do { try await Task.sleep(for: .seconds(max(rest, 0.01))) } catch { return false }
    }

    return !Task.isCancelled
  }

  /// A part is over, the next one is already running.
  private func pass(_ call: Alert, isOwn: Bool) {
    guard let pomodoro = current else { return }

    let event = pomodoro.event(after: index)

    // Only the latest one stays on the screen of the phone.
    if index > 0 { phone.remove(pomodoro.calls[index - 1]) }

    if let next = pomodoro.index(at: now()) {
      index = next
    } else {
      current = nil
      index = 0
      Self.save(nil, in: defaults)
    }

    if isOwn, now().timeIntervalSince(call.date) <= Self.lateness {
      phone.show(call)
      give(event)
    }

    schedule()
  }

  /// Nobody is cut off: the signal waits until it is quiet.
  private func give(_ event: Pomodoro.Event) {
    signalling?.cancel()
    signalling = Task { [weak self] in
      while self?.isFree() == false {
        do { try await Task.sleep(for: .milliseconds(200)) } catch { return }
      }

      guard !Task.isCancelled else { return }

      self?.signal(event)
    }
  }
}
