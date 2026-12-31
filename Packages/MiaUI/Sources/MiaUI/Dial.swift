import MiaTheme
import SwiftUI

/// What the dial shows.
public enum DialMode: Equatable, Sendable {
  /// Nothing moves.
  case still
  /// A dot goes round once a minute.
  case seconds
  /// A line runs in circles.
  case busy
  /// The marks follow the sound.
  case sound(isLive: Bool)
}

extension Date {
  /// Everything that counts seconds on the screen starts here, so it all moves at the same moment.
  public static let wholeSecond = Date(timeIntervalSince1970: 0)
}

/// A round dial with a groove. What moves in the groove shows what is going on.
public struct Dial<Center: View>: View {
  @Environment(\.accessibilityReduceMotion) private var reducesMotion
  private let mode: DialMode
  private let level: Double
  private let center: (CGFloat) -> Center

  /// `center` gets the width of the dial, to choose its fonts by it.
  public init(mode: DialMode, level: Double = 0, @ViewBuilder center: @escaping (CGFloat) -> Center) {
    self.mode = mode
    self.level = level
    self.center = center
  }

  /// One picture a second while nothing happens keeps the phone cool.
  private var interval: Double {
    switch mode {
    case .still, .seconds: 1
    case .busy, .sound: reducesMotion ? 0.5 : 1 / 40
    }
  }

  public var body: some View {
    GeometryReader { area in
      let size = min(area.size.width, area.size.height)
      let groove = size * 0.15

      ZStack {
        Color.clear.raised(in: .circle)

        Color.clear
          .sunken(in: .circle)
          .padding(size * 0.035)

        TimelineView(.periodic(from: .wholeSecond, by: interval)) { context in
          DialMarks(mode: mode, level: level, time: context.date.timeIntervalSince1970, groove: groove)
        }
        .padding(size * 0.035)

        Color.clear
          .raised(.low, in: .circle)
          .padding(size * 0.035 + groove)

        center(size)
          .frame(width: size * 0.52)
      }
      .frame(width: size, height: size)
      .position(x: area.size.width / 2, y: area.size.height / 2)
    }
    .aspectRatio(1, contentMode: .fit)
  }
}

struct DialMarks: View {
  let mode: DialMode
  let level: Double
  let time: Double
  let groove: CGFloat

  var body: some View {
    Canvas { context, size in
      // The drawing is made for 300 points.
      let scale = max(1, size.width / 300)
      let center = CGPoint(x: size.width / 2, y: size.height / 2)
      let middle = size.width / 2 - groove / 2

      drawMarks(context, center, middle, scale)

      switch mode {
      case .seconds:
        // The drawing comes a little after the full second. Rounded down, the dot sits on a mark.
        let turn = time.rounded(.down).truncatingRemainder(dividingBy: 60) / 60
        drawDot(context, at: point(center, middle, turn), size: 9 * scale)
      case .busy:
        let turn = (time * 0.7).truncatingRemainder(dividingBy: 1)
        var arc = Path()
        arc.addArc(
          center: center, radius: middle, startAngle: .degrees(turn * 360 - 180), endAngle: .degrees(turn * 360 - 90),
          clockwise: false)
        context.stroke(arc, with: .color(.live), style: StrokeStyle(lineWidth: 4 * scale, lineCap: .round))
        drawDot(context, at: point(center, middle, turn), size: 11 * scale)
      case .still, .sound:
        break
      }
    }
  }

  // MARK: - Private

  private func drawMarks(
    _ context: GraphicsContext, _ center: CGPoint, _ middle: CGFloat, _ scale: CGFloat
  ) {
    let count = 60

    for index in 0..<count {
      let turn = Double(index) / Double(count)
      var length: CGFloat = index.isMultiple(of: 15) ? 12 * scale : 3 * scale
      var color = Color.textDisabled

      if case .sound(let isLive) = mode {
        let wave = 0.55 + 0.45 * sin(Double(index) * 1.7 + time * 9) * sin(Double(index) * 0.6 - time * 5)
        length = 4 * scale + groove * 0.72 * level * wave
        color = isLive ? .live : .strong
      }

      var line = Path()
      line.move(to: point(center, middle - length / 2, turn))
      line.addLine(to: point(center, middle + length / 2, turn))
      context.stroke(line, with: .color(color), style: StrokeStyle(lineWidth: 2.5 * scale, lineCap: .round))
    }
  }

  private func drawDot(_ context: GraphicsContext, at point: CGPoint, size: CGFloat) {
    let rect = CGRect(x: point.x - size / 2, y: point.y - size / 2, width: size, height: size)
    context.fill(Path(ellipseIn: rect), with: .color(.live))
  }

  /// `turn` goes from 0 at the top once around to 1.
  private func point(_ center: CGPoint, _ radius: CGFloat, _ turn: Double) -> CGPoint {
    let angle = turn * 2 * .pi - .pi / 2

    return CGPoint(x: center.x + cos(angle) * radius, y: center.y + sin(angle) * radius)
  }
}

/// Parts of a longer time on the raised edge of the dial. Lay it over a `Dial` of the same size.
public struct DialRim: View {
  public struct Part: Equatable, Sendable {
    let length: Double
    /// How much of it is over, from 0 to 1.
    let share: Double

    public init(length: Double, share: Double) {
      self.length = length
      self.share = share
    }
  }

  private let parts: [Part]
  private let isStill: Bool

  /// `isStill`: the time stands still, so nothing is shown as going on.
  public init(parts: [Part], isStill: Bool = false) {
    self.parts = parts
    self.isStill = isStill
  }

  public var body: some View {
    Canvas { context, size in
      let side = min(size.width, size.height)
      let center = CGPoint(x: size.width / 2, y: size.height / 2)
      // The edge is 3.5 % of the dial wide.
      let line = side * 0.017
      let radius = side / 2 - side * 0.0175

      for (part, arc) in zip(parts, Self.arcs(parts.map(\.length), gap: (line + side * 0.012) / radius)) {
        func draw(to end: Double, _ color: Color) {
          var path = Path()
          path.addArc(
            center: center, radius: radius, startAngle: .radians(arc.lowerBound - .pi / 2),
            endAngle: .radians(end - .pi / 2), clockwise: false)
          context.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: line, lineCap: .round))
        }
        draw(to: arc.upperBound, .textDisabled.opacity(0.5))

        if part.share >= 1 {
          draw(to: arc.upperBound, .strong)
        } else if part.share > 0 {
          draw(
            to: arc.lowerBound + (arc.upperBound - arc.lowerBound) * part.share, isStill ? .textSecondary : .live)
        }
      }
    }
    .allowsHitTesting(false)
  }

  /// The parts once around, in radians from the top, with a gap between them.
  nonisolated static func arcs(_ lengths: [Double], gap: Double) -> [ClosedRange<Double>] {
    let total = lengths.reduce(0, +)

    guard total > 0 else { return [] }

    var start = 0.0

    return lengths.map { length in
      let end = start + length / total * 2 * .pi
      defer { start = end }
      let space = min(gap, end - start) / 2

      return (start + space)...(end - space)
    }
  }
}

#Preview {
  VStack(spacing: 30) {
    Dial(mode: .seconds) { _ in Text(verbatim: "10:10").font(Typography.clock) }
    Dial(mode: .sound(isLive: true), level: 0.7) { _ in Text(verbatim: "10:10").font(Typography.clock) }
  }
  .padding(60)
  .background(Color.surface)
}
