import ActivityKit
import AlarmKit
import EventKit
import SwiftUI

/// The alarms of the phone. They ring when Mia is closed or the phone is silent.
protocol SystemAlarms: AnyObject {
  var isAllowed: Bool { get }
  func set(_ alert: Alert) async
  func remove(_ id: UUID)
}

final class PhoneAlarms: SystemAlarms {
  private nonisolated struct Details: AlarmMetadata {}

  var isAllowed: Bool { AlarmManager.shared.authorizationState == .authorized }

  func set(_ alert: Alert) async {
    guard isAllowed else { return }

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

  func remove(_ id: UUID) { try? AlarmManager.shared.cancel(id: id) }
}

/// The list of reminders the user already has.
protocol ReminderBook: AnyObject {
  /// The id of the new entry, or `nil` when it could not be saved.
  func add(_ text: String, at date: Date) async -> String?
  func remove(_ id: String)
}

/// Apple's Reminders. iCloud takes the entry to the other devices of the user.
final class AppleReminders: ReminderBook {
  private let store = EKEventStore()

  func add(_ text: String, at date: Date) async -> String? {
    guard EKEventStore.authorizationStatus(for: .reminder) == .fullAccess else { return nil }

    guard let list = store.defaultCalendarForNewReminders() else { return nil }

    let reminder = EKReminder(eventStore: store)
    reminder.title = text
    reminder.calendar = list
    reminder.dueDateComponents = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: date)
    reminder.addAlarm(EKAlarm(absoluteDate: date))

    do { try store.save(reminder, commit: true) } catch { return nil }

    return reminder.calendarItemIdentifier
  }

  func remove(_ id: String) {
    guard let reminder = store.calendarItem(withIdentifier: id) as? EKReminder else { return }

    try? store.remove(reminder, commit: true)
  }
}
