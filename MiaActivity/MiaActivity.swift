import ActivityKit
import MiaTheme
import SwiftUI
import WidgetKit

@main
struct MiaActivityBundle: WidgetBundle {
  var body: some Widget { TalkActivityWidget() }
}

struct TalkActivityWidget: Widget {
  var body: some WidgetConfiguration {
    ActivityConfiguration(for: TalkActivity.self) { context in
      LockScreenRow(state: context.state, asleep: context.isStale ? context.attributes.asleep : nil)
        .padding(Spacing.lg)
        .activityBackgroundTint(Color.surface)
        .activitySystemActionForegroundColor(Color.textPrimary)
    } dynamicIsland: { context in
      DynamicIsland {
        DynamicIslandExpandedRegion(.bottom) {
          LockScreenRow(state: context.state, asleep: context.isStale ? context.attributes.asleep : nil)
            .environment(\.colorScheme, .dark)
        }
      } compactLeading: {
        StateSymbol(state: context.state, isAsleep: context.isStale)
      } compactTrailing: {
        if let timer = context.state.timer {
          CountdownText(timer: timer)
            .frame(maxWidth: 52)
        }
      } minimal: {
        StateSymbol(state: context.state, isAsleep: context.isStale)
      }
    }
  }
}

struct LockScreenRow: View {
  let state: TalkActivity.ContentState
  let asleep: String?

  var body: some View {
    HStack(spacing: Spacing.lg) {
      StateSymbol(state: state, isAsleep: asleep != nil)
        .font(.title3)
        .frame(width: 44, height: 44)
        .background(Color.surfaceSunken, in: .circle)

      VStack(alignment: .leading, spacing: 2) {
        if asleep == nil {
          Text(state.state)
            .font(Typography.pill)
            .textCase(.uppercase)
            .foregroundStyle(Color.textSecondary)
        }

        Text(asleep ?? state.text)
          .font(.subheadline)
          .foregroundStyle(Color.textPrimary)
          .lineLimit(3)
      }
      .frame(maxWidth: .infinity, alignment: .leading)

      if let timer = state.timer {
        VStack(alignment: .trailing, spacing: 2) {
          CountdownText(timer: timer)
            .font(Typography.title)
            .frame(width: 96)

          Text(timer.text)
            .font(Typography.caption)
            .foregroundStyle(Color.textSecondary)
            .lineLimit(1)
        }
        .frame(maxWidth: 110, alignment: .trailing)
      }
    }
  }
}

struct StateSymbol: View {
  let state: TalkActivity.ContentState
  let isAsleep: Bool

  var body: some View {
    Image(systemName: isAsleep ? "moon.zzz" : state.symbol)
      .foregroundStyle(state.isLive && !isAsleep ? Color.live : .textPrimary)
      .accessibilityLabel(state.state)
  }
}

struct CountdownText: View {
  let timer: TalkActivity.Countdown

  var body: some View {
    Text(timerInterval: timer.start...max(timer.start, timer.end), countsDown: true)
      .monospacedDigit()
      .multilineTextAlignment(.trailing)
      .minimumScaleFactor(0.5)
      .lineLimit(1)
  }
}
