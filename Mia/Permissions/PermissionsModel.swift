import Foundation
import Observation

/// The permissions screen before everything else: all permissions in one list, one system question per tap on
/// Continue. Nothing is required, so Continue is never held back.
@Observable
final class PermissionsModel {
  /// What the line above Continue says.
  enum Hint: Equatable {
    /// Continue shows this question next.
    case prompt(AppPermission)
    /// Everything was asked and something was refused.
    case turnedOff
    case ready
  }

  // MARK: - Properties

  let permissions = AppPermission.allCases
  private(set) var statuses: [AppPermission: AppPermission.Status] = [:]
  /// The permission whose system question is open.
  private(set) var asking: AppPermission?
  /// Remembered, because iOS quits the app when a permission is changed in Settings, and the next launch has to bring
  /// the screen back until Continue leaves it. A permission that was never asked for brings it back as well.
  private(set) var isPassed: Bool

  @ObservationIgnored private let gate: any PermissionGate
  @ObservationIgnored private let defaults: UserDefaults

  static let passedKey = "hasPassedPermissions"

  // MARK: - Initialization

  init(gate: any PermissionGate, defaults: UserDefaults) {
    self.gate = gate
    self.defaults = defaults
    isPassed = defaults.bool(forKey: Self.passedKey) && AppPermission.allCases.allSatisfy(gate.isAsked)
  }

  // MARK: - Interface

  /// False while a system question is open, and until the first `refresh` has read where things stand.
  var canContinue: Bool { asking == nil && !statuses.isEmpty }

  var hint: Hint {
    if let next { return .prompt(next) }

    return statuses.values.contains(.turnedOff) ? .turnedOff : .ready
  }

  /// Reads where each permission stands: at launch, and when the user comes back from Settings.
  func refresh() async {
    guard !isPassed, asking == nil else { return }

    var fresh: [AppPermission: AppPermission.Status] = [:]

    for permission in permissions { fresh[permission] = await gate.status(of: permission) }

    // A question may have been opened meanwhile, its answer is newer.
    if asking == nil, !Task.isCancelled { statuses = fresh }
  }

  /// The next question that was not shown yet, one per tap. With none left, on to the app.
  func proceed() async {
    guard canContinue, !isPassed else { return }

    guard let permission = next else {
      isPassed = true
      defaults.set(true, forKey: Self.passedKey)

      return
    }

    asking = permission
    statuses[permission] = await gate.request(permission)
    asking = nil
  }

  // MARK: - Private

  private var next: AppPermission? { permissions.first { statuses[$0] == .notAsked } }
}
