import MiaTheme
import MiaUI
import SwiftUI

/// The main screen: date, weather, the dial that shows what Mia is doing, and a few words.
struct TalkView: View {
  enum Page: String, Identifiable {
    case chat, settings

    var id: String { rawValue }
  }

  @Environment(AppModel.self) private var model
  @Environment(\.scenePhase) private var scenePhase
  @State private var page = TalkView.startPage
  @State private var isMuted = false
  @State private var isDimmed = false

  /// After this time without a word the screen goes dark until something happens.
  private static let timeToDim = Duration.seconds(90)

  private var timers: [Alert] { model.alerts.alerts.filter(\.isTimer) }

  private var isOn: Bool { scenePhase != .background && page == nil && !isMuted }

  var body: some View {
    VStack(spacing: Spacing.xl) {
      TalkHeader()

      TimerRow()

      Spacer(minLength: 0)

      Button(action: tap) { TalkStage(isMuted: isMuted) }
        .buttonStyle(.plain)
        .accessibilityHint(Strings.Talk.tapHint)

      Spacer(minLength: 0)

      TalkBar(isMuted: $isMuted, page: $page)
    }
    .padding(.horizontal, Spacing.xxl)
    .padding(.vertical, Spacing.lg)
    .background(Color.surface.ignoresSafeArea())
    .overlay {
      Color.black
        .opacity(isDimmed ? 0.8 : 0)
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }
    .animation(.smooth(duration: 1), value: isDimmed)
    .animation(.smooth(duration: 0.5), value: timers.map(\.id))
    .statusBarHidden()
    .sheet(item: $page) { page in
      switch page {
      case .chat: ChatView()
      case .settings: SettingsView()
      }
    }
    .task(id: "\(model.talk.phase) \(isOn) \(timers.isEmpty)") { await dimLater() }
    .onChange(of: isOn, initial: true) { model.setTalking(isOn) }
    .onDisappear { model.setTalking(false) }
  }

  // MARK: - Private

  private func tap() {
    if isMuted { isMuted = false } else { model.talk.tap() }
  }

  private func dimLater() async {
    isDimmed = false

    // A running timer is worth seeing from across the kitchen.
    guard model.talk.phase == .waiting, timers.isEmpty, (try? await Task.sleep(for: Self.timeToDim)) != nil
    else { return }

    isDimmed = true
  }

  private static var startPage: Page? {
    #if DEBUG
      switch UserDefaults.standard.string(forKey: "sample") {
      case "chat": .chat
      case "settings", "assistant", "soul", "voices", "home", "weather", "tasks": .settings
      default: nil
      }
    #else
      nil
    #endif
  }
}

struct TalkHeader: View {
  var body: some View {
    TimelineView(.everyMinute) { context in
      VStack(alignment: .leading, spacing: Spacing.md) {
        HStack {
          Text(Strings.Chat.title)
            .headlineStyle()

          Spacer()

          Pill(context.date.formatted(.dateTime.weekday(.abbreviated)))
        }

        Text(context.date, format: .dateTime.day(.twoDigits).month(.twoDigits))
          .displayStyle()

        TalkWeather(date: context.date)
      }
      .frame(maxWidth: .infinity, alignment: .leading)
    }
  }
}

/// Weather in one line. Its place is kept free from the start, so nothing moves when the report comes.
struct TalkWeather: View {
  @Environment(AppModel.self) private var model
  @State private var report: WeatherReport?
  /// Now, to tell day from night.
  let date: Date

  private var temperature: Double? { report?.now?.temperature ?? report?.days.first?.highest }

  var body: some View {
    WeatherLine(report: report, temperature: temperature, isNight: model.isNight(date))
      // Only the opacity is animated, the texts are in their places at once.
      .animation(.easeInOut(duration: 1)) { $0.opacity(temperature == nil ? 0 : 1) }
      .accessibilityHidden(temperature == nil)
      .task(id: "\(model.weather.source.id) \(model.weather.place?.id ?? "")") {
        while !Task.isCancelled {
          report = (try? await model.weather.report()) ?? report
          try? await Task.sleep(for: .seconds(1_800))
        }
      }
  }
}

/// Has the same height with and without a report.
struct WeatherLine: View {
  let report: WeatherReport?
  let temperature: Double?
  let isNight: Bool

  var body: some View {
    HStack(spacing: Spacing.md) {
      Text(report?.place ?? " ")
        .headlineStyle()

      Spacer()

      if let sky = report?.sky {
        Text(sky.emoji(isNight: isNight))
          .font(Typography.title)
          .accessibilityLabel(report?.summary ?? "")
      } else if let summary = report?.summary {
        Text(summary)
          .captionStyle()
      }

      Text(temperature.map(WeatherPreview.degrees) ?? " ")
        .font(Typography.title)
        .foregroundStyle(Color.textPrimary)
    }
    .lineLimit(1)
    .frame(height: 36)
    .padding(.horizontal, Spacing.xl)
    .padding(.vertical, Spacing.md)
    .sunken(in: .capsule)
    .accessibilityElement(children: .combine)
  }
}

/// The dial with the time, the state in a few words and the captions.
struct TalkStage: View {
  @Environment(AppModel.self) private var model
  let isMuted: Bool

  private var mood: TalkMood { TalkMood(phase: model.talk.phase, isSpeaking: model.speaker.isSpeaking) }

  private var texts: TalkTexts { model.settings.language.talkTexts }

  /// The timers need room above the dial.
  private var hasTimers: Bool { model.alerts.alerts.contains(where: \.isTimer) }

  private var level: Double {
    switch mood {
    case .listening: Double(model.ear.level)
    case .speaking, .ringing: Double(model.speaker.player.level)
    default: 0
    }
  }

  private var state: String {
    switch mood {
    case .off: isMuted ? texts.muted : texts.off
    case .waiting: texts.ready
    case .listening: texts.listening
    case .thinking: texts.thinking
    case .speaking: texts.speaking
    case .ringing: texts.ringing
    }
  }

  private var caption: String {
    if isMuted { return texts.mutedHint }

    if let problem = model.talk.problem { return texts.problem(problem) }

    switch mood {
    case .off: return ""
    case .ringing: return texts.due(model.alerts.due)
    case .waiting: return texts.hint
    case .listening, .thinking: return model.settings.showsCaptions ? model.talk.words : ""
    case .speaking: return model.settings.showsCaptions ? model.conversation.messages.last?.text ?? "" : ""
    }
  }

  var body: some View {
    VStack(spacing: Spacing.xl) {
      Dial(mode: mood.dial, level: level) {
        VStack(spacing: Spacing.sm) {
          Text(.now, style: .time)
            .clockStyle()
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .padding(.horizontal, Spacing.sm)

          Pill(state, isStrong: [.listening, .speaking, .ringing].contains(mood))
        }
      }
      .frame(maxWidth: 300)
      .animation(.easeOut(duration: 0.12), value: level)

      Text(caption)
        .font(.title3)
        .foregroundStyle(mood == .waiting || mood == .off ? Color.textSecondary : .textPrimary)
        .lineLimit(5)
        .truncationMode(.head)
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity, minHeight: hasTimers ? 60 : 110, alignment: .top)
    }
    .contentShape(.rect)
    .animation(.smooth, value: mood)
  }
}

/// The running timers with the time left. A tap cancels one.
struct TimerRow: View {
  @Environment(AppModel.self) private var model

  private var timers: [Alert] { model.alerts.alerts.filter(\.isTimer) }

  var body: some View {
    if !timers.isEmpty {
      ScrollView(.horizontal) {
        HStack(spacing: Spacing.md) {
          ForEach(timers) { TimerPill(timer: $0) }
        }
        .padding(.vertical, Spacing.xs)
      }
      .scrollIndicators(.hidden)
      .scrollBounceBehavior(.basedOnSize)
      .scrollClipDisabled()
      .transition(.opacity)
    }
  }
}

struct TimerPill: View {
  @Environment(AppModel.self) private var model
  @State private var isAsking = false
  let timer: Alert

  var body: some View {
    Button {
      isAsking = true
    } label: {
      VStack(alignment: .leading, spacing: 2) {
        TimelineView(.periodic(from: timer.date, by: 1)) { context in
          Text(Alert.clock(timer.date.timeIntervalSince(context.date)))
            .font(Typography.title)
            .monospacedDigit()
            .foregroundStyle(Color.textPrimary)
        }

        Text(timer.text)
          .captionStyle()
          .lineLimit(1)
      }
      .padding(.horizontal, Spacing.lg)
      .padding(.vertical, Spacing.sm)
      .raised(in: .capsule)
    }
    .buttonStyle(.plain)
    .accessibilityHint(Strings.Talk.cancelTimer)
    .confirmationDialog(timer.text, isPresented: $isAsking, titleVisibility: .visible) {
      Button(Strings.Talk.cancelTimer, role: .destructive) { _ = model.alerts.cancel([timer.number]) }
    }
  }
}

struct TalkBar: View {
  @Binding var isMuted: Bool
  @Binding var page: TalkView.Page?

  var body: some View {
    HStack {
      Button(Strings.Talk.chat, systemImage: "keyboard") { page = .chat }
        .buttonStyle(SoftIconButtonStyle())

      Spacer()

      Button(isMuted ? Strings.Talk.unmute : Strings.Talk.mute, systemImage: isMuted ? "mic.slash.fill" : "mic.fill") {
        isMuted.toggle()
      }
      .buttonStyle(SoftIconButtonStyle(isStrong: !isMuted, size: 64))

      Spacer()

      Button(Strings.Chat.settings, systemImage: "gearshape") { page = .settings }
        .buttonStyle(SoftIconButtonStyle())
    }
    .padding(Spacing.md)
    .raised(in: .capsule)
    .frame(maxWidth: 320)
  }
}

nonisolated enum TalkMood: Equatable {
  case off, waiting, listening, thinking, speaking, ringing

  init(phase: Talk.Phase, isSpeaking: Bool) {
    self =
      switch phase {
      case .off: .off
      case .waiting: .waiting
      case .listening: .listening
      case .answering: isSpeaking ? .speaking : .thinking
      case .ringing: .ringing
      }
  }
}

extension TalkMood {
  var dial: DialMode {
    switch self {
    case .off: .still
    case .waiting: .seconds
    case .listening, .ringing: .sound(isLive: true)
    case .thinking: .busy
    case .speaking: .sound(isLive: false)
    }
  }
}

#if DEBUG
  #Preview {
    TalkView().environment(AppModel.sample())
  }
#endif
