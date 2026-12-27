import AVFAudio
import AlarmKit
import Foundation
import UserNotifications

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
  /// iOS does not tell whether the local network was asked for, and about notifications not at once. So the app
  /// remembers it.
  private static let networkKey = "hasAskedForLocalNetwork"
  private static let notificationsKey = "hasAskedForNotifications"

  init(defaults: UserDefaults) { self.defaults = defaults }

  func isAsked(_ permission: AppPermission) -> Bool {
    switch permission {
    case .microphone: AVAudioApplication.shared.recordPermission != .undetermined
    case .localNetwork: defaults.bool(forKey: Self.networkKey)
    case .location: LocationQuestion.status != .notAsked
    case .alarms: AlarmManager.shared.authorizationState != .notDetermined
    case .notifications: defaults.bool(forKey: Self.notificationsKey)
    }
  }

  func status(of permission: AppPermission) async -> AppPermission.Status {
    guard isAsked(permission) else { return .notAsked }

    switch permission {
    case .microphone: return AVAudioApplication.shared.recordPermission == .granted ? .granted : .turnedOff
    case .localNetwork: return await LocalNetworkCheck.run()
    case .location: return LocationQuestion.status
    case .alarms: return AlarmManager.shared.authorizationState == .authorized ? .granted : .turnedOff
    case .notifications:
      let status = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus

      return status == .authorized ? .granted : status == .notDetermined ? .notAsked : .turnedOff
    }
  }

  func request(_ permission: AppPermission) async -> AppPermission.Status {
    switch permission {
    case .microphone: _ = await AVAudioApplication.requestRecordPermission()
    case .localNetwork: defaults.set(true, forKey: Self.networkKey)
    case .location: await LocationQuestion().ask()
    case .alarms: _ = try? await AlarmManager.shared.requestAuthorization()
    case .notifications:
      _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
      defaults.set(true, forKey: Self.notificationsKey)
    }

    return await status(of: permission)
  }
}
