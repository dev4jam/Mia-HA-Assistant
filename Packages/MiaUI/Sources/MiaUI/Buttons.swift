import MiaTheme
import SwiftUI

/// A wide button. `strong` is for the one main action of a screen.
public struct SoftButtonStyle: ButtonStyle {
  @Environment(\.isEnabled) private var isEnabled
  private let isStrong: Bool

  public init(isStrong: Bool = false) { self.isStrong = isStrong }

  public func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .font(Typography.headline)
      .foregroundStyle(isStrong ? Color.onStrong : configuration.role == .destructive ? .alert : .textPrimary)
      .padding(.horizontal, Spacing.xl)
      .frame(maxWidth: .infinity, minHeight: 54)
      .raised(.low, in: .capsule, fill: isStrong ? .strong : .surface)
      .opacity(isEnabled ? 1 : 0.4)
      .scaleEffect(configuration.isPressed ? 0.97 : 1)
      .contentShape(.capsule)
      .animation(.snappy(duration: 0.15), value: configuration.isPressed)
  }
}

/// A round button with an icon.
public struct SoftIconButtonStyle: ButtonStyle {
  @Environment(\.isEnabled) private var isEnabled
  private let isStrong: Bool
  private let size: CGFloat

  public init(isStrong: Bool = false, size: CGFloat = 52) {
    self.isStrong = isStrong
    self.size = size
  }

  public func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .labelStyle(.iconOnly)
      .font(.system(size: size * 0.36, weight: .medium))
      .foregroundStyle(isStrong ? Color.onStrong : .textPrimary)
      .frame(width: size, height: size)
      .raised(.low, in: .circle, fill: isStrong ? .strong : .surface)
      .opacity(isEnabled ? 1 : 0.4)
      .scaleEffect(configuration.isPressed ? 0.93 : 1)
      .contentShape(.circle)
      .animation(.snappy(duration: 0.15), value: configuration.isPressed)
  }
}

/// A row of a section that can be tapped.
public struct SoftRowButtonStyle: ButtonStyle {
  @Environment(\.isEnabled) private var isEnabled

  public init() {}

  public func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .foregroundStyle(configuration.role == .destructive ? Color.alert : .textPrimary)
      .frame(maxWidth: .infinity, alignment: .leading)
      .opacity(!isEnabled ? 0.4 : configuration.isPressed ? 0.5 : 1)
      .contentShape(.rect)
  }
}

#Preview {
  VStack(spacing: 24) {
    Button("Main") {}.buttonStyle(SoftButtonStyle(isStrong: true))
    Button("Other") {}.buttonStyle(SoftButtonStyle())
    Button("Icon", systemImage: "mic") {}.buttonStyle(SoftIconButtonStyle(isStrong: true))
  }
  .padding(40)
  .background(Color.surface)
}
