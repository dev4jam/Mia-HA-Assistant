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

/// A choice between a few steps on a line, with the name of the chosen one beside the title.
public struct SoftSlider: View {
  private let title: String
  private let steps: [String]
  @Binding private var step: Int

  private static let thumb: CGFloat = 32

  public init(_ title: String, step: Binding<Int>, steps: [String]) {
    self.title = title
    self.steps = steps
    _step = step
  }

  public var body: some View {
    VStack(spacing: Spacing.md) {
      HStack(spacing: Spacing.sm) {
        Text(title)

        Spacer(minLength: Spacing.sm)

        Text(steps.indices.contains(step) ? steps[step] : "-")
          .foregroundStyle(Color.textSecondary)
      }

      GeometryReader { area in
        let gap = max(1, (area.size.width - Self.thumb - 8) / CGFloat(max(1, steps.count - 1)))

        ZStack(alignment: .leading) {
          ForEach(steps.indices, id: \.self) { index in
            Circle()
              .fill(Color.outline)
              .frame(width: 6, height: 6)
              .frame(width: Self.thumb)
              .offset(x: 4 + CGFloat(index) * gap)
          }

          Circle()
            .fill(.clear)
            .raised(.low, in: .circle, fill: .strong)
            .padding(4)
            .frame(width: Self.thumb, height: Self.thumb)
            .offset(x: 4 + CGFloat(step) * gap)
        }
        .frame(width: area.size.width, height: area.size.height, alignment: .leading)
        .sunken(in: .capsule)
        .contentShape(.capsule)
        .onTapGesture { move(to: $0.x, gap: gap) }
        .gesture(SidewaysPan { move(to: $0, gap: gap) })
      }
      .frame(height: Self.thumb + 4)
    }
    .animation(.snappy(duration: 0.2), value: step)
    .sensoryFeedback(.selection, trigger: step)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(title)
    .accessibilityValue(steps.indices.contains(step) ? steps[step] : "")
    .accessibilityAdjustableAction { direction in
      switch direction {
      case .increment: step = min(steps.count - 1, step + 1)
      case .decrement: step = max(0, step - 1)
      @unknown default: break
      }
    }
  }

  private func move(to x: CGFloat, gap: CGFloat) {
    let nearest = Int(((x - 4 - Self.thumb / 2) / gap).rounded())
    step = min(steps.count - 1, max(0, nearest))
  }
}

/// A drag to the side. One that goes up or down is left to the page, so it can be scrolled from here.
private struct SidewaysPan: UIGestureRecognizerRepresentable {
  final class Coordinator: NSObject, UIGestureRecognizerDelegate {
    func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
      guard let pan = recognizer as? UIPanGestureRecognizer else { return false }

      let speed = pan.velocity(in: pan.view)

      return abs(speed.x) > abs(speed.y)
    }
  }

  let onMove: (CGFloat) -> Void

  func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

  func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
    let pan = UIPanGestureRecognizer()
    pan.delegate = context.coordinator

    return pan
  }

  func handleUIGestureRecognizerAction(_ recognizer: UIPanGestureRecognizer, context: Context) {
    if recognizer.state == .changed { onMove(context.converter.localLocation.x) }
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
