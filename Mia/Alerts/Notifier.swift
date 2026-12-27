import UIKit
import UserNotifications

/// Notifications of this phone. Nothing goes through a server.
final class Notifier {
  /// What a tap on a notification leads to.
  enum Kind: String { case reminder, timer, answer, problem }

  private(set) var isAllowed = false
  /// The user has tapped one, and the app is open again.
  var onTap: (Kind) -> Void = { _ in }
  private let center = UNUserNotificationCenter.current()
  private var delegate: Delegate?

  private nonisolated static let kind = "kind"

  /// Has to come before the app has finished launching, or a tap that starts the app is lost.
  func start() {
    let delegate = Delegate { [weak self] kind in self?.onTap(kind) }
    self.delegate = delegate
    center.delegate = delegate
    Task { await refresh() }
  }

  func refresh() async {
    let status = await center.notificationSettings().authorizationStatus
    isAllowed = status == .authorized || status == .provisional
  }

  /// One that repeats is planned some times ahead, for a time when the app is not running. The system has no rule for the
  /// last day of a month, and it keeps 64 notifications at most.
  func schedule(_ alert: Alert) async {
    await refresh()
    let content = content(of: alert)
    content.sound = .default
    await add(content, id: alert.id.uuidString, at: alert.date)

    guard let repeats = alert.repeats else { return }

    var date = alert.date

    for id in Self.ahead(repeats.series) {
      guard let next = repeats.next(after: date) else { return }

      date = next
      await add(content, id: id, at: next)
    }
  }

  func stop(_ series: UUID) {
    center.removePendingNotificationRequests(withIdentifiers: Self.ahead(series))
    center.removeDeliveredNotifications(withIdentifiers: Self.ahead(series))
  }

  func remove(_ id: UUID) {
    center.removePendingNotificationRequests(withIdentifiers: [id.uuidString])
    center.removeDeliveredNotifications(withIdentifiers: [id.uuidString])
  }

  /// At once and without a sound.
  func show(_ alert: Alert) { show(content(of: alert), id: alert.id.uuidString) }

  /// The next answer takes the place of the last one.
  func show(answer: String, to question: String) {
    show(content(question, answer, .answer), id: Kind.answer.rawValue)
  }

  func show(problem: String) {
    let content = content(Strings.Chat.title, problem, .problem)
    content.sound = .default
    show(content, id: Kind.problem.rawValue)
  }

  /// What has been read in the app need not stay on the lock screen.
  func clearConversation() {
    center.removeDeliveredNotifications(withIdentifiers: [Kind.answer.rawValue, Kind.problem.rawValue])
  }

  // MARK: - Private

  private static func ahead(_ series: UUID) -> [String] { (1...7).map { "\(series.uuidString)-\($0)" } }

  private func add(_ content: UNNotificationContent, id: String, at date: Date) async {
    let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
    try? await center.add(
      UNNotificationRequest(
        identifier: id, content: content, trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)))
  }

  private func show(_ content: UNNotificationContent, id: String) {
    guard UIApplication.shared.applicationState != .active else { return }

    center.add(UNNotificationRequest(identifier: id, content: content, trigger: nil))
  }

  private func content(of alert: Alert) -> UNMutableNotificationContent {
    alert.isTimer
      ? content(Strings.Reminders.timer, alert.text, .timer) : content(Strings.Reminders.one, alert.text, .reminder)
  }

  private func content(_ title: String, _ body: String, _ kind: Kind) -> UNMutableNotificationContent {
    let content = UNMutableNotificationContent()
    content.title = title
    content.body = body
    content.userInfo = [Self.kind: kind.rawValue]
    content.threadIdentifier = kind.rawValue

    return content
  }

  /// The system calls it on a thread of its own.
  private nonisolated final class Delegate: NSObject, UNUserNotificationCenterDelegate {
    private let onTap: @MainActor @Sendable (Kind) -> Void

    init(onTap: @escaping @MainActor @Sendable (Kind) -> Void) { self.onTap = onTap }

    func userNotificationCenter(
      _ center: UNUserNotificationCenter, willPresent notification: UNNotification,
      withCompletionHandler done: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
      // The app is open, so Mia says it herself.
      done([.banner, .list])
    }

    func userNotificationCenter(
      _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
      withCompletionHandler done: @escaping () -> Void
    ) {
      let kind = (response.notification.request.content.userInfo[Notifier.kind] as? String).flatMap(Kind.init)
      done()

      if let kind { Task { @MainActor [onTap] in onTap(kind) } }
    }
  }
}
