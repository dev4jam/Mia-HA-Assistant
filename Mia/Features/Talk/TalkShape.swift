import SwiftUI

nonisolated enum TalkMood: Equatable {
  case off, waiting, listening, thinking, speaking

  init(phase: Talk.Phase, isSpeaking: Bool) {
    self =
      switch phase {
      case .off: .off
      case .waiting: .waiting
      case .listening: .listening
      case .answering: isSpeaking ? .speaking : .thinking
      }
  }
}

/// Three soft petals that breathe while waiting and follow the sound otherwise.
struct TalkShape: View {
  @Environment(AppModel.self) private var model
  @Environment(\.accessibilityReduceMotion) private var reducesMotion
  let mood: TalkMood

  private var level: Double {
    switch mood {
    case .listening: Double(model.ear.level)
    case .speaking: Double(model.speaker.player.level)
    default: 0
    }
  }

  /// A slow picture while nothing happens keeps the phone cool.
  private var interval: Double { mood == .waiting || mood == .off ? 1 / 12 : 1 / 40 }

  var body: some View {
    TimelineView(.animation(minimumInterval: interval, paused: mood == .off || reducesMotion)) { context in
      TalkDrawing(time: context.date.timeIntervalSinceReferenceDate, level: level, mood: mood)
    }
    .animation(.easeOut(duration: 0.15), value: level)
    .animation(.smooth(duration: 0.6), value: mood)
    .accessibilityHidden(true)
  }
}

struct TalkDrawing: View {
  let time: Double
  let level: Double
  let mood: TalkMood

  var body: some View {
    ZStack {
      ForEach(0..<3, id: \.self) { index in
        Petal(turn: time * speed + Double(index) * 2.1, wave: 0.05 + level * 0.16)
          .fill(mood.colors[index].opacity(0.75))
          .rotationEffect(.degrees(time * speed * 14 * (index == 1 ? -1 : 1)))
          .blendMode(.screen)
      }
    }
    .blur(radius: 7)
    .scaleEffect(scale)
    .opacity(mood == .waiting ? 0.4 : mood == .off ? 0.2 : 1)
  }

  private var speed: Double {
    switch mood {
    case .off: 0
    case .waiting: 0.5
    case .listening: 1.1
    case .thinking: 2.6
    case .speaking: 1.6
    }
  }

  private var scale: Double {
    switch mood {
    case .off, .waiting: 0.52 + 0.02 * sin(time)
    case .thinking: 0.62 + 0.04 * sin(time * 3)
    case .listening, .speaking: 0.7 + level * 0.3
    }
  }
}

extension TalkMood {
  var colors: [Color] {
    switch self {
    case .off, .waiting:
      [Color(red: 0.85, green: 0.62, blue: 0.45), Color(red: 0.70, green: 0.42, blue: 0.38), Color(white: 0.5)]
    case .listening:
      [Color(red: 0.20, green: 0.78, blue: 0.66), Color(red: 0.16, green: 0.55, blue: 0.72), Color(white: 0.75)]
    case .thinking:
      [Color(red: 0.98, green: 0.76, blue: 0.34), Color(red: 0.90, green: 0.50, blue: 0.24), Color(white: 0.7)]
    case .speaking:
      [
        Color(red: 0.98, green: 0.45, blue: 0.32), Color(red: 0.90, green: 0.28, blue: 0.40),
        Color(red: 1, green: 0.80, blue: 0.55),
      ]
    }
  }
}

/// A closed line around a circle that waves in and out.
nonisolated struct Petal: Shape {
  var turn: Double
  var wave: Double

  var animatableData: Double {
    get { wave }
    set { wave = newValue }
  }

  func path(in rect: CGRect) -> Path {
    let center = CGPoint(x: rect.midX, y: rect.midY)
    let radius = min(rect.width, rect.height) / 2 * 0.8
    let count = 90
    var path = Path()

    for step in 0..<count {
      let angle = Double(step) / Double(count) * 2 * .pi
      let bend = sin(angle * 3 + turn) + 0.6 * sin(angle * 2 - turn * 1.3)
      let distance = radius * (1 + wave * bend)
      let point = CGPoint(x: center.x + cos(angle) * distance, y: center.y + sin(angle) * distance)

      if step == 0 { path.move(to: point) } else { path.addLine(to: point) }
    }

    path.closeSubpath()

    return path
  }
}

#if DEBUG
  #Preview {
    VStack {
      ForEach([TalkMood.waiting, .listening, .thinking, .speaking], id: \.self) {
        TalkDrawing(time: 3, level: 0.5, mood: $0).frame(width: 160, height: 160)
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(.black)
  }
#endif
