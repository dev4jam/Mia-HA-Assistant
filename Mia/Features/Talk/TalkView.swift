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

  private var isOn: Bool { scenePhase != .background && page == nil && !isMuted }

  var body: some View {
    VStack(spacing: Spacing.xl) {
      TalkHeader()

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
    .statusBarHidden()
    .sheet(item: $page) { page in
      switch page {
      case .chat: ChatView()
      case .settings: SettingsView()
      }
    }
    .task(id: "\(model.talk.phase) \(isOn)") { await dimLater() }
    .onChange(of: isOn, initial: true) { model.setTalking(isOn) }
    .onDisappear { model.setTalking(false) }
  }

  // MARK: - Private

  private func tap() {
    if isMuted { isMuted = false } else { model.talk.tap() }
  }

  private func dimLater() async {
    isDimmed = false

    guard model.talk.phase == .waiting, (try? await Task.sleep(for: Self.timeToDim)) != nil else { return }

    isDimmed = true
  }

  private static var startPage: Page? {
    #if DEBUG
      switch UserDefaults.standard.string(forKey: "sample") {
      case "chat": .chat
      case "settings", "assistant", "soul", "voices", "home", "weather": .settings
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

/// Weather in one line. Not shown until there is a report.
struct TalkWeather: View {
  @Environment(AppModel.self) private var model
  @State private var report: WeatherReport?
  /// Now, to tell day from night.
  let date: Date

  private var temperature: Double? { report?.now?.temperature ?? report?.days.first?.highest }

  var body: some View {
    // A stack and not a group: a group without content never starts its task.
    VStack(spacing: 0) {
      if let report, let temperature {
        HStack(spacing: Spacing.md) {
          VStack(alignment: .leading, spacing: 2) {
            if report.sky == nil, let summary = report.summary {
              Text(report.place)
                .captionStyle()

              Text(summary)
                .headlineStyle()
            } else {
              Text(report.place)
                .headlineStyle()
            }
          }
          .lineLimit(1)

          Spacer()

          if let sky = report.sky {
            Text(sky.emoji(isNight: WeatherSky.isNight(date)))
              .font(Typography.title)
              .accessibilityLabel(report.summary ?? "")
          }

          Text(WeatherPreview.degrees(temperature))
            .font(Typography.title)
            .foregroundStyle(Color.textPrimary)
        }
        .padding(.horizontal, Spacing.xl)
        .padding(.vertical, Spacing.md)
        .sunken(in: .capsule)
        .accessibilityElement(children: .combine)
      }
    }
    .task(id: "\(model.weather.source.id) \(model.weather.place?.id ?? "")") {
      while !Task.isCancelled {
        report = (try? await model.weather.report()) ?? report
        try? await Task.sleep(for: .seconds(1_800))
      }
    }
  }
}

/// The dial with the time, the state in a few words and the captions.
struct TalkStage: View {
  @Environment(AppModel.self) private var model
  let isMuted: Bool

  private var mood: TalkMood { TalkMood(phase: model.talk.phase, isSpeaking: model.speaker.isSpeaking) }

  private var texts: TalkTexts { model.settings.language.talkTexts }

  private var level: Double {
    switch mood {
    case .listening: Double(model.ear.level)
    case .speaking: Double(model.speaker.player.level)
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
    }
  }

  private var caption: String {
    if isMuted { return texts.mutedHint }

    if let problem = model.talk.problem { return texts.problem(problem) }

    switch mood {
    case .off: return ""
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

          Pill(state, isStrong: mood == .listening || mood == .speaking)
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
        .frame(maxWidth: .infinity, minHeight: 110, alignment: .top)
    }
    .contentShape(.rect)
    .animation(.smooth, value: mood)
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

extension TalkMood {
  var dial: DialMode {
    switch self {
    case .off: .still
    case .waiting: .seconds
    case .listening: .sound(isLive: true)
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
