import MiaTheme
import MiaUI
import SwiftUI

/// The first screen: every permission in one card, a line that says what Continue does next, and Continue.
struct PermissionsView: View {
  @Environment(\.openURL) private var openURL
  @Environment(\.scenePhase) private var scenePhase
  let model: PermissionsModel

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: Spacing.xxl) {
        VStack(alignment: .leading, spacing: Spacing.md) {
          Text(Strings.Permissions.title)
            .titleStyle()
            .accessibilityAddTraits(.isHeader)

          Text(Strings.Permissions.subtitle)
            .font(Typography.body)
            .foregroundStyle(Color.textSecondary)
        }

        SoftSection {
          ForEach(model.permissions) { permission in
            PermissionRow(
              permission: permission, status: model.statuses[permission] ?? .notAsked,
              isAsking: model.asking == permission, onSettings: openSettings)
          }
        }
      }
      .padding(.horizontal, Spacing.xl)
      .padding(.vertical, Spacing.xxxl)
      .readableWidth()
    }
    .scrollBounceBehavior(.basedOnSize)
    .safeAreaInset(edge: .bottom) {
      VStack(spacing: Spacing.lg) {
        Text(model.hint.text)
          .captionStyle()
          .multilineTextAlignment(.center)
          .contentTransition(.opacity)

        Button(Strings.Permissions.proceed) {
          Task { await model.proceed() }
        }
        .buttonStyle(SoftButtonStyle(isStrong: true))
        .disabled(!model.canContinue)
      }
      .padding(.horizontal, Spacing.xl)
      .padding(.vertical, Spacing.lg)
      .readableWidth()
      .background(Color.surface)
    }
    .background(Color.surface.ignoresSafeArea())
    .animation(.smooth, value: model.statuses)
    .animation(.smooth, value: model.asking)
    // Also after a visit to the Settings app, where a permission may have changed.
    .task(id: scenePhase) {
      if scenePhase == .active { await model.refresh() }
    }
  }

  // MARK: - Private

  private func openSettings() {
    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
  }
}

/// The icon is dark once allowed and has a blue ring while its question is open. On the right: a tick once allowed,
/// a way to Settings once refused.
struct PermissionRow: View {
  let permission: AppPermission
  let status: AppPermission.Status
  let isAsking: Bool
  let onSettings: () -> Void

  var body: some View {
    HStack(spacing: Spacing.lg) {
      icon

      VStack(alignment: .leading, spacing: Spacing.xs) {
        Text(permission.title)
          .headlineStyle()

        Text(permission.reason)
          .captionStyle()
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .accessibilityElement(children: .combine)
      .accessibilityValue(status.label)

      switch status {
      case .notAsked, .unclear:
        EmptyView()
      case .granted:
        Image(systemName: "checkmark")
          .font(.headline)
          .transition(.scale.combined(with: .opacity))
          .accessibilityHidden(true)
      case .turnedOff:
        Button(Strings.Permissions.settings, systemImage: "gearshape", action: onSettings)
          .buttonStyle(SoftIconButtonStyle(size: 44))
          .transition(.opacity)
      }
    }
    .padding(.vertical, Spacing.sm)
  }

  private var icon: some View {
    Image(systemName: permission.symbol)
      .foregroundStyle(status == .granted ? Color.onStrong : .textPrimary)
      .frame(width: 48, height: 48)
      .background {
        if status == .granted { Circle().fill(Color.strong) } else { Color.clear.sunken(in: .circle) }
      }
      .overlay {
        Circle()
          .strokeBorder(Color.live, lineWidth: 2)
          .opacity(isAsking ? 1 : 0)
      }
      .accessibilityHidden(true)
  }
}

extension AppPermission {
  var title: String {
    switch self {
    case .microphone: Strings.Permissions.microphone
    case .localNetwork: Strings.Permissions.localNetwork
    case .location: Strings.Permissions.location
    case .alarms: Strings.Permissions.alarms
    case .notifications: Strings.Permissions.notifications
    }
  }

  var reason: String {
    switch self {
    case .microphone: Strings.Permissions.microphoneReason
    case .localNetwork: Strings.Permissions.localNetworkReason
    case .location: Strings.Permissions.locationReason
    case .alarms: Strings.Permissions.alarmsReason
    case .notifications: Strings.Permissions.notificationsReason
    }
  }

  var symbol: String {
    switch self {
    case .microphone: "mic"
    case .localNetwork: "house"
    case .location: "location"
    case .alarms: "alarm"
    case .notifications: "bell"
    }
  }
}

extension AppPermission.Status {
  /// What VoiceOver says.
  var label: String {
    switch self {
    case .notAsked: Strings.Permissions.notAsked
    case .granted: Strings.Permissions.allowed
    case .turnedOff: Strings.Permissions.notAllowed
    case .unclear: Strings.Permissions.unclear
    }
  }
}

extension PermissionsModel.Hint {
  var text: String {
    switch self {
    case .prompt(.microphone): Strings.Permissions.hintMicrophone
    case .prompt(.localNetwork): Strings.Permissions.hintLocalNetwork
    case .prompt(.location): Strings.Permissions.hintLocation
    case .prompt(.alarms): Strings.Permissions.hintAlarms
    case .prompt(.notifications): Strings.Permissions.hintNotifications
    case .turnedOff: Strings.Permissions.hintTurnedOff
    case .ready: Strings.Permissions.hintReady
    }
  }
}

#if DEBUG
  #Preview {
    PermissionsView(
      model: PermissionsModel(gate: SampleGate(), defaults: UserDefaults(suiteName: "sample") ?? .standard))
  }
#endif
