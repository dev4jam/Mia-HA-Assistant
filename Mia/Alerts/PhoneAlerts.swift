import ActivityKit
import AlarmKit
import SwiftUI
import UserNotifications

/// What the phone does about timers and reminders when Mia cannot speak.
protocol PhoneAlerts: AnyObject {
  /// Whether the phone will call for this one by itself.
  func isAllowed(for alert: Alert) -> Bool
  func set(_ alert: Alert) async
  /// Takes back what was set and what is still on the screen.
  func remove(_ id: UUID)
  /// A reminder that repeats does not come any more.
  func stop(_ series: UUID)
  /// Mia says it aloud right now, this only puts it on the screen when the app is not open.
  func show(_ alert: Alert)
}

/// Timers ring as an alarm, also when the phone is silent. Reminders are notifications.
final class SystemAlerts: PhoneAlerts {
  private nonisolated struct Details: AlarmMetadata {}

  private let notifier: Notifier

  init(_ notifier: Notifier) { self.notifier = notifier }

  func isAllowed(for alert: Alert) -> Bool { usesAlarm(alert) || notifier.isAllowed }

  func set(_ alert: Alert) async {
    guard usesAlarm(alert) else { return await notifier.schedule(alert) }

    let title = LocalizedStringResource(stringLiteral: alert.text)
    let presentation =
      if #available(iOS 26.1, *) {
        AlarmPresentation.Alert(title: title)
      } else {
        AlarmPresentation.Alert(
          title: title,
          stopButton: AlarmButton(
            text: LocalizedStringResource(stringLiteral: Strings.Settings.ok), textColor: .white,
            systemImageName: "checkmark"))
      }
    let attributes = AlarmAttributes<Details>(presentation: AlarmPresentation(alert: presentation), tintColor: .blue)
    _ = try? await AlarmManager.shared.schedule(
      id: alert.id, configuration: .alarm(schedule: .fixed(alert.date), attributes: attributes))
  }

  func remove(_ id: UUID) {
    try? AlarmManager.shared.cancel(id: id)
    notifier.remove(id)
  }

  func stop(_ series: UUID) { notifier.stop(series) }

  func show(_ alert: Alert) { notifier.show(alert) }

  // MARK: - Private

  private func usesAlarm(_ alert: Alert) -> Bool {
    alert.isTimer && AlarmManager.shared.authorizationState == .authorized
  }
}
