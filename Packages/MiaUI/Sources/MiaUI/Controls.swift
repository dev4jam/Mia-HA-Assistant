import MiaTheme
import SwiftUI

/// A small label in capitals, outlined or filled.
public struct Pill: View {
  @Environment(\.sizeFactor) private var factor
  private let text: String
  private let isStrong: Bool

  public init(_ text: String, isStrong: Bool = false) {
    self.text = text
    self.isStrong = isStrong
  }

  public var body: some View {
    Text(text)
      .scaledFont(Typography.pill)
      .textCase(.uppercase)
      .lineLimit(1)
      .minimumScaleFactor(0.7)
      .foregroundStyle(isStrong ? Color.onStrong : .textPrimary)
      .padding(.horizontal, 10 * factor)
      .padding(.vertical, 5 * factor)
      .background {
        if isStrong { Capsule().fill(Color.strong) } else { Capsule().strokeBorder(Color.outline) }
      }
  }
}

public struct SoftToggleStyle: ToggleStyle {
  public init() {}

  public func makeBody(configuration: Configuration) -> some View {
    Button {
      configuration.isOn.toggle()
    } label: {
      HStack {
        configuration.label

        Spacer(minLength: Spacing.md)

        Circle()
          .fill(.clear)
          .raised(.low, in: .circle, fill: configuration.isOn ? .strong : .surface)
          .padding(4)
          .frame(width: 32, height: 32)
          .frame(width: 58, alignment: configuration.isOn ? .trailing : .leading)
          .sunken(in: .capsule)
      }
    }
    .animation(.snappy(duration: 0.2), value: configuration.isOn)
    .accessibilityRepresentation { Toggle(isOn: configuration.$isOn) { configuration.label } }
  }
}

public struct SoftProgressStyle: ProgressViewStyle {
  public init() {}

  public func makeBody(configuration: Configuration) -> some View {
    if let value = configuration.fractionCompleted {
      VStack(alignment: .leading, spacing: Spacing.sm) {
        configuration.label
          .captionStyle()

        GeometryReader { area in
          Capsule()
            .fill(Color.strong)
            .frame(width: max(8, area.size.width * min(1, value)))
        }
        .padding(2)
        .frame(height: 12)
        .sunken(in: .capsule)
        .animation(.smooth, value: value)
      }
    } else {
      ProgressView().progressViewStyle(.circular)
    }
  }
}

/// A row that shows the chosen value and opens a menu.
public struct SoftMenu<Value: Hashable>: View {
  private let title: String
  private let options: [(value: Value, title: String)]
  @Binding private var selection: Value

  public init(_ title: String, selection: Binding<Value>, options: [(value: Value, title: String)]) {
    self.title = title
    self.options = options
    _selection = selection
  }

  public var body: some View {
    Menu {
      Picker(title, selection: $selection) {
        ForEach(options, id: \.value) { Text($0.title).tag($0.value) }
      }
    } label: {
      HStack(spacing: Spacing.sm) {
        Text(title)

        Spacer(minLength: Spacing.sm)

        Text(options.first { $0.value == selection }?.title ?? "-")
          .foregroundStyle(Color.textSecondary)

        Image(systemName: "chevron.up.chevron.down")
          .font(.caption.weight(.semibold))
          .foregroundStyle(Color.textSecondary)
          .accessibilityHidden(true)
      }
      .foregroundStyle(Color.textPrimary)
      .contentShape(.rect)
    }
  }
}

/// A choice between two or three values that are all visible.
public struct SoftSegments<Value: Hashable>: View {
  private let title: String
  private let options: [(value: Value, title: String)]
  @Binding private var selection: Value
  @Namespace private var space

  public init(_ title: String, selection: Binding<Value>, options: [(value: Value, title: String)]) {
    self.title = title
    self.options = options
    _selection = selection
  }

  public var body: some View {
    HStack(spacing: 0) {
      ForEach(options, id: \.value) { option in
        let isChosen = option.value == selection

        Button {
          selection = option.value
        } label: {
          Text(option.title)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(isChosen ? Color.onStrong : .textSecondary)
            .frame(maxWidth: .infinity, minHeight: 36)
            .background {
              if isChosen { Capsule().fill(Color.strong).matchedGeometryEffect(id: "chosen", in: space) }
            }
            .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
      }
    }
    .padding(4)
    .sunken(in: .capsule)
    .animation(.snappy(duration: 0.2), value: selection)
    .accessibilityElement(children: .contain)
    .accessibilityLabel(title)
  }
}
