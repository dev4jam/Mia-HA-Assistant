import MiaTheme
import MiaUI
import SwiftUI

/// One thing Mia can do, with something to say to try it.
nonisolated enum Ability: String, CaseIterable, Identifiable, Sendable {
  case pomodoro, timer, reminder, tasks, home, homeQuestion, weather, prices, memory, advice, web

  var id: Self { self }

  /// Whether the example needs no model of the network. `AbilityTests` checks it with the code that does the work.
  var staysOnDevice: Bool {
    switch self {
    case .pomodoro, .timer, .reminder, .tasks, .home: true
    case .homeQuestion, .weather, .prices, .memory, .advice, .web: false
    }
  }

  var symbol: String {
    switch self {
    case .pomodoro: "circle.dashed"
    case .timer: "timer"
    case .reminder: "bell"
    case .tasks: "checklist"
    case .home: "house"
    case .homeQuestion: "thermometer.medium"
    case .weather: "cloud.sun"
    case .prices: "chart.line.uptrend.xyaxis"
    case .memory: "bubble.left"
    case .advice: "questionmark.circle"
    case .web: "globe"
    }
  }
}

/// Examples of what to say, in the language of the conversation, and where each one is worked out.
struct AbilitySection: View {
  @Environment(AppModel.self) private var model

  var body: some View {
    SoftSection(Strings.Abilities.title, footer: Strings.Abilities.footer) {
      ForEach(Ability.allCases) {
        AbilityRow(ability: $0, example: Strings.Speech(model.settings.language).example($0))
      }
    }
  }
}

struct AbilityRow: View {
  let ability: Ability
  let example: String

  var body: some View {
    HStack(alignment: .top, spacing: Spacing.md) {
      Image(systemName: ability.symbol)
        .frame(width: 26)
        .accessibilityHidden(true)

      VStack(alignment: .leading, spacing: Spacing.xs) {
        Text(Strings.Abilities.title(ability))
          .headlineStyle()

        Text(example)
          .foregroundStyle(Color.textSecondary)

        Pill(
          ability.staysOnDevice ? Strings.Abilities.onDevice : Strings.Abilities.inCloud,
          isStrong: ability.staysOnDevice
        )
        .padding(.top, Spacing.xs)
      }
    }
    .accessibilityElement(children: .combine)
  }
}

#if DEBUG
  #Preview {
    ScrollView { AbilitySection().padding(Spacing.xl) }
      .background(Color.surface)
      .environment(AppModel.sample())
  }
#endif
