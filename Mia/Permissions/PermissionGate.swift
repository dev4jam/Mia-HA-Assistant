import AVFAudio
import AlarmKit
import EventKit
import Foundation

/// Knows where each permission stands and can show its system question.
protocol PermissionGate: AnyObject {
  /// Whether the system question was shown before. Answers at once, for the first picture after the launch.
  func isAsked(_ permission: AppPermission) -> Bool
  func status(of permission: AppPermission) async -> AppPermission.Status
  /// Shows the system question and returns the answer.
  func request(_ permission: AppPermission) async -> AppPermission.Status
}

final class SystemPermissionGate: PermissionGate {
  private let defaults: UserDefaults
  /// iOS does not tell whether the local network was asked for, so the app remembers it.
  private static let networkKey = "hasAskedForLocalNetwork"

  init(defaults: UserDefaults) { self.defaults = defaults }

  func isAsked(_ permission: AppPermission) -> Bool {
    switch permission {
    case .microphone: AVAudioApplication.shared.recordPermission != .undetermined
    case .localNetwork: defaults.bool(forKey: Self.networkKey)
    case .location: LocationQuestion.status != .notAsked
    case .alarms: AlarmManager.shared.authorizationState != .notDetermined
    case .reminders: EKEventStore.authorizationStatus(for: .reminder) != .notDetermined
    }
  }

  func status(of permission: AppPermission) async -> AppPermission.Status {
    guard isAsked(permission) else { return .notAsked }

    switch permission {
    case .microphone: return AVAudioApplication.shared.recordPermission == .granted ? .granted : .turnedOff
    case .localNetwork: return await LocalNetworkCheck.run()
    case .location: return LocationQuestion.status
    case .alarms: return AlarmManager.shared.authorizationState == .authorized ? .granted : .turnedOff
    case .reminders:
      return EKEventStore.authorizationStatus(for: .reminder) == .fullAccess ? .granted : .turnedOff
    }
  }

  func request(_ permission: AppPermission) async -> AppPermission.Status {
    switch permission {
    case .microphone: _ = await AVAudioApplication.requestRecordPermission()
    case .localNetwork: defaults.set(true, forKey: Self.networkKey)
    case .location: await LocationQuestion().ask()
    case .alarms: _ = try? await AlarmManager.shared.requestAuthorization()
    case .reminders: _ = try? await EKEventStore().requestFullAccessToReminders()
    }

    return await status(of: permission)
  }
}
