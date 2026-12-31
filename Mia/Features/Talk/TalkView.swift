import MiaTheme
import MiaUI
import SwiftUI

/// The main screen: date, weather, the dial that shows what Mia is doing, and a few words.
struct TalkView: View {
  enum Page: String, Identifiable {
    case chat, tasks, reminders, settings

    var id: String { rawValue }
    /// Typing and samples of a voice need quiet. The lists can be filled by voice while they are open.
    var isQuiet: Bool { self == .chat || self == .settings }
  }

  @Environment(AppModel.self) private var model
  @Environment(\.scenePhase) private var scenePhase
  @Environment(\.colorScheme) private var colorScheme
  @State private var page = TalkView.startPage
  @State private var isMuted = false
  @State private var isDimmed = false

  /// After this time without a word the screen goes dark until something happens.
  private static let timeToDim = Duration.seconds(90)

  /// Dark text on a light screen could not be read any more under the darkness of the night.
  private var darkness: Double { colorScheme == .light ? 0.45 : 0.8 }

  private var timers: [Alert] { model.alerts.alerts.filter(\.isTimer) }
  private var isCounting: Bool { !timers.isEmpty || model.pomodoro.current != nil }

  /// Goes on behind another app and with a locked screen. It has to start while the app still can be seen.
  private var isOn: Bool { !isMuted && (page?.isQuiet != true || scenePhase != .active) }

  var body: some View {
    PanelReader { panel in
      GeometryReader { area in
        // The plan gets the whole width, because the row of buttons may stand beside the safe area.
        let sides = area.safeAreaInsets
        let width = area.size.width + sides.leading + sides.trailing
        let plan = TalkPlan(
          size: CGSize(width: width, height: area.size.height), leading: sides.leading, trailing: sides.trailing,
          fold: area.fold?.offsetBy(dx: sides.leading, dy: 0), panel: panel)

        TalkLayout(plan: plan) {
          TalkHeader(isCompact: plan.hasCompactHeader)

          Button(action: tap) { TalkDial(isMuted: isMuted) }
            .buttonStyle(.plain)
            .accessibilityHint(Strings.Talk.tapHint)

          TalkCaption(isMuted: isMuted)
            .contentShape(.rect)
            .onTapGesture(perform: tap)

          TalkExtras()

          TalkBar(isMuted: $isMuted, page: $page, plan: plan)
        }
        .environment(\.sizeFactor, plan.factor)
        .animation(.smooth, value: plan)
        // A bell is ended by a tap anywhere.
        .contentShape(.rect)
        .onTapGesture {
          if model.talk.phase == .ringing { tap() }
        }
        .frame(width: width, height: area.size.height)
        .offset(x: -sides.leading)
      }
    }
    .background(Color.surface.ignoresSafeArea())
    .overlay {
      Color.black
        .opacity(isDimmed ? darkness : 0)
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }
    .animation(.smooth(duration: 1), value: isDimmed)
    .animation(.smooth(duration: 0.5), value: timers.map(\.id))
    .statusBarHidden()
    .sheet(item: $page) { page in
      switch page {
      case .chat: ChatView()
      case .tasks: TodosView()
      case .reminders: RemindersView()
      case .settings: SettingsView()
      }
    }
    .task(id: "\(model.talk.phase) \(isOn) \(isCounting)") { await dimLater() }
    .onChange(of: isOn, initial: true) { model.setTalking(isOn) }
    .onChange(of: scenePhase) {
      if scenePhase == .active { model.appear() }
    }
    .onChange(of: model.wantsReminders, initial: true) {
      if model.wantsReminders { page = .reminders }

      model.wantsReminders = false
    }
    .onDisappear { model.setTalking(false) }
  }

  // MARK: - Private

  private func tap() {
    if isMuted { isMuted = false } else { model.talk.tap() }
  }

  private func dimLater() async {
    isDimmed = false

    // What is counting is worth seeing from across the kitchen.
    guard model.talk.phase == .waiting, !isCounting, (try? await Task.sleep(for: Self.timeToDim)) != nil
    else { return }

    isDimmed = true
  }

  private static var startPage: Page? {
    #if DEBUG
      switch UserDefaults.standard.string(forKey: "sample") {
      case "chat": .chat
      case "tasks": .tasks
      case "reminders": .reminders
      case "settings", "assistant", "soul", "voices", "home", "apple", "weather", "claude": .settings
      default: nil
      }
    #else
      nil
    #endif
  }
}

/// Date and weather. The place of the weather is kept free from the start, so nothing moves when the report comes.
struct TalkHeader: View {
  @Environment(AppModel.self) private var model
  @State private var report: WeatherReport?
  let isCompact: Bool

  private var temperature: Double? { report?.now?.temperature ?? report?.days.first?.highest }

  var body: some View {
    TimelineView(.everyMinute) { context in
      let weather = WeatherLine(
        report: report, temperature: temperature, isNight: model.isNight(context.date), isCompact: isCompact)

      VStack(alignment: .leading, spacing: Spacing.md) {
        if !isCompact {
          HStack {
            Text(Strings.Chat.title)
              .headlineStyle()

            Spacer()

            weekday(context.date)
          }
        }

        HStack(spacing: Spacing.md) {
          Text(context.date, format: .dateTime.day(.twoDigits).month(.twoDigits))
            .displayStyle()

          if isCompact {
            weekday(context.date)

            Spacer(minLength: 0)

            weather.modifier(WeatherFade(isShown: temperature != nil))
          }
        }

        if !isCompact { weather.modifier(WeatherFade(isShown: temperature != nil)) }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
    }
    .task(id: "\(model.weather.source.id) \(model.weather.place?.id ?? "") \(model.weatherPlace ?? "")") {
      while !Task.isCancelled {
        report = (try? await model.weather.report()) ?? report
        try? await Task.sleep(for: WeatherService.pace)
      }
    }
  }

  private func weekday(_ date: Date) -> some View { Pill(date.formatted(.dateTime.weekday(.wide))) }
}

struct WeatherFade: ViewModifier {
  let isShown: Bool

  func body(content: Content) -> some View {
    content
      // Only the opacity is animated, the texts are in their places at once.
      .animation(.easeInOut(duration: 1)) { $0.opacity(isShown ? 1 : 0) }
      .accessibilityHidden(!isShown)
  }
}

/// Has the same height with and without a report.
struct WeatherLine: View {
  @Environment(\.sizeFactor) private var factor
  let report: WeatherReport?
  let temperature: Double?
  let isNight: Bool
  var isCompact = false

  var body: some View {
    Group {
      if isCompact {
        VStack(alignment: .trailing, spacing: 2) {
          HStack(spacing: Spacing.sm) { values }

          Text(report?.place ?? " ")
            .captionStyle()
        }
        .minimumScaleFactor(0.7)
      } else {
        HStack(spacing: Spacing.md) {
          Text(report?.place ?? " ")
            .headlineStyle()

          Spacer()

          values
        }
        .frame(height: 36 * factor)
        .padding(.horizontal, Spacing.xl)
        .padding(.vertical, Spacing.md)
        .sunken(in: .capsule)
      }
    }
    .lineLimit(1)
    .accessibilityElement(children: .combine)
  }

  @ViewBuilder private var values: some View {
    if let sky = report?.sky {
      Text(sky.emoji(isNight: isNight))
        .scaledFont(Typography.title)
        .accessibilityLabel(report?.summary ?? "")
    } else if let summary = report?.summary {
      Text(summary)
        .captionStyle()
    }

    // The name of the place is shortened if need be, the figure never.
    Text(temperature.map(WeatherPreview.degrees) ?? " ")
      .titleStyle()
      .fixedSize()
  }
}

/// The dial with the time and the state in one word.
struct TalkDial: View {
  @Environment(AppModel.self) private var model
  let isMuted: Bool

  private var level: Double {
    switch model.mood {
    case .listening: Double(model.ear.level)
    case .speaking, .ringing: Double(model.speaker.player.level)
    default: 0
    }
  }

  private var state: String {
    let texts = Strings.Speech(model.settings.language)

    return isMuted && model.mood == .off ? texts.muted : model.mood.text(texts)
  }

  var body: some View {
    Dial(mode: model.mood.dial, level: level) { size in
      VStack(spacing: size * 0.03) {
        TimelineView(.everyMinute) { context in DialClock(date: context.date, size: size) }

        Pill(state, isStrong: [.listening, .speaking, .ringing].contains(model.mood))
      }
    }
    .animation(.easeOut(duration: 0.12), value: level)
    .animation(.smooth, value: model.mood)
    .overlay {
      if let pomodoro = model.pomodoro.current {
        PomodoroRim(pomodoro: pomodoro, index: model.pomodoro.index)
          .transition(.opacity)
      }
    }
    .animation(.smooth(duration: 0.5), value: model.pomodoro.current == nil)
  }
}

/// The parts of a pomodoro on the edge of the dial.
struct PomodoroRim: View {
  let pomodoro: Pomodoro
  let index: Int

  var body: some View {
    TimelineView(.periodic(from: .wholeSecond, by: 1)) { context in
      DialRim(
        parts: Pomodoro.parts.indices.map {
          // The store knows first that a part is over.
          .init(
            length: Pomodoro.parts[$0].length, share: $0 < index ? 1 : pomodoro.share(of: $0, at: context.date))
        }, isStill: pomodoro.pause != nil)
    }
    .accessibilityHidden(true)
  }
}

/// The time in the middle of the dial. Always shown in full, however long it is.
struct DialClock: View {
  let date: Date
  let size: CGFloat

  var body: some View {
    Text(date, format: .dateTime.hour().minute())
      .font(Typography.clock(size * 0.13))
      .monospacedDigit()
      .foregroundStyle(Color.textPrimary)
      .lineLimit(1)
      .minimumScaleFactor(0.3)
  }
}

/// What was heard or said, a hint, or what is wrong.
struct TalkCaption: View {
  @Environment(AppModel.self) private var model
  let isMuted: Bool

  /// What the user says stands here from the first word until the answer.
  private var isHearing: Bool {
    !isMuted && model.talk.problem == nil && [.listening, .thinking].contains(model.mood)
  }

  private var words: String {
    guard model.settings.showsCaptions else { return "" }

    // Every writing ends with a full stop, also in the middle of a phrase. It would come and go all the time.
    let isGoingOn = model.mood == .listening && model.talk.words.hasSuffix(".")

    return isGoingOn ? String(model.talk.words.dropLast()) : model.talk.words
  }

  /// What Mia says comes word by word as well.
  private var isSaying: Bool {
    !isMuted && model.talk.problem == nil && model.mood == .speaking
  }

  private var text: String {
    let texts = Strings.Speech(model.settings.language)

    if isMuted { return texts.mutedHint }

    if let problem = model.talk.problem { return texts.problem(problem) }

    if let failure = model.answerer.failure, model.mood != .ringing { return failure }

    switch model.mood {
    case .off, .listening, .thinking, .speaking: return ""
    case .ringing: return texts.due(model.alerts.due)
    case .waiting: return texts.hint
    }
  }

  var body: some View {
    ZStack(alignment: .top) {
      if isHearing {
        LiveText(words)
          .transition(.opacity)
      } else if isSaying {
        LiveText(model.settings.showsCaptions ? model.speaker.said : "")
          .transition(.opacity)
      } else {
        Text(text)
          .foregroundStyle(model.mood == .waiting || model.mood == .off ? Color.textSecondary : .textPrimary)
          .lineLimit(3)
          // Long answers show their last lines.
          .truncationMode(.head)
          .multilineTextAlignment(.center)
          .transition(.opacity)
      }
    }
    .scaledFont(.title3)
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    .animation(.smooth, value: model.mood)
  }
}

/// The line under the words for whatever comes and goes. Its place is always kept free, so the dial never moves.
struct TalkExtras: View {
  @Environment(AppModel.self) private var model

  private var isRinging: Bool { model.talk.phase == .ringing }

  var body: some View {
    ZStack {
      if isRinging {
        Text(Strings.Speech(model.settings.language).ringingHint)
          .headlineStyle()
          .transition(.opacity)
      } else {
        TimerRow()
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .animation(.smooth(duration: 0.5), value: isRinging)
  }
}

/// The running pomodoro and the timers with the time left. A tap on one offers to end it.
struct TimerRow: View {
  @Environment(AppModel.self) private var model

  private var timers: [Alert] { model.alerts.alerts.filter(\.isTimer) }

  var body: some View {
    if !timers.isEmpty || model.pomodoro.current != nil {
      ScrollView(.horizontal) {
        HStack(spacing: Spacing.md) {
          if let pomodoro = model.pomodoro.current { PomodoroPill(pomodoro: pomodoro) }

          ForEach(timers) { TimerPill(timer: $0) }
        }
        .padding(.vertical, Spacing.xs)
      }
      .defaultScrollAnchor(.center, for: .alignment)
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
      CountPill(text: timer.text) { timer.date.timeIntervalSince($0) }
    }
    .buttonStyle(.plain)
    .accessibilityHint(Strings.Talk.cancelTimer)
    .confirmationDialog(timer.text, isPresented: $isAsking, titleVisibility: .visible) {
      Button(Strings.Talk.cancelTimer, role: .destructive) { _ = model.alerts.cancel([timer.number]) }
    }
  }
}

struct PomodoroPill: View {
  @Environment(AppModel.self) private var model
  @State private var isAsking = false
  let pomodoro: Pomodoro

  private var label: String {
    Strings.Speech(model.settings.language).pomodoroLabel(pomodoro, model.pomodoro.index)
  }

  var body: some View {
    Button {
      isAsking = true
    } label: {
      CountPill(text: label) { pomodoro.left(at: $0) }
    }
    .buttonStyle(.plain)
    .accessibilityHint(Strings.Talk.pomodoroHint)
    .confirmationDialog(
      pomodoro.text.isEmpty ? Strings.Talk.pomodoro : pomodoro.text, isPresented: $isAsking, titleVisibility: .visible
    ) {
      if pomodoro.pause == nil {
        Button(Strings.Talk.pomodoroPause) { model.pomodoro.hold() }
      } else {
        Button(Strings.Talk.pomodoroResume) { model.pomodoro.goOn() }
      }

      Button(Strings.Talk.pomodoroSkip) { model.pomodoro.skip() }

      Button(Strings.Talk.pomodoroStop, role: .destructive) { model.pomodoro.stop() }
    }
  }
}

/// The time left and what it is for.
struct CountPill: View {
  let text: String
  let left: (Date) -> TimeInterval

  var body: some View {
    VStack(alignment: .leading, spacing: 2) {
      TimelineView(.periodic(from: .wholeSecond, by: 1)) { context in
        Text(Alert.clock(left(context.date)))
          .titleStyle()
          .monospacedDigit()
      }

      Text(text)
        .captionStyle()
        .lineLimit(1)
    }
    .padding(.horizontal, Spacing.lg)
    .padding(.vertical, Spacing.sm)
    .raised(in: .capsule)
  }
}

struct TalkBar: View {
  @Binding var isMuted: Bool
  @Binding var page: TalkView.Page?
  let plan: TalkPlan

  private var factor: CGFloat { plan.isBarVertical ? 1 : plan.factor }

  var body: some View {
    let layout = plan.isBarVertical ? AnyLayout(VStackLayout(spacing: 0)) : AnyLayout(HStackLayout(spacing: 0))

    layout {
      ForEach(plan.barItems, id: \.self) { item in
        button(item)

        if item != plan.barItems.last { Spacer(minLength: Spacing.xs) }
      }
    }
    .padding(plan.isBarSmall ? Spacing.sm : Spacing.md * factor)
    .raised(in: .capsule)
    .frame(width: plan.bar.width, height: plan.bar.height)
  }

  @ViewBuilder
  private func button(_ item: TalkPlan.BarItem) -> some View {
    switch item {
    case .chat: button(Strings.Talk.chat, "bubble.left.and.bubble.right", .chat)
    case .tasks: button(Strings.Tasks.title, "checklist", .tasks)
    case .microphone:
      Button(isMuted ? Strings.Talk.unmute : Strings.Talk.mute, systemImage: isMuted ? "mic.slash.fill" : "mic.fill") {
        isMuted.toggle()
      }
      .buttonStyle(SoftIconButtonStyle(isStrong: !isMuted, size: (plan.isBarSmall ? 54 : 64) * factor))
    case .reminders: button(Strings.Reminders.title, "bell", .reminders)
    case .settings: button(Strings.Chat.settings, "gearshape", .settings)
    }
  }

  private func button(_ title: String, _ symbol: String, _ target: TalkView.Page) -> some View {
    Button(title, systemImage: symbol) { page = target }
      .buttonStyle(SoftIconButtonStyle(size: (plan.isBarSmall ? 44 : 50) * factor))
  }
}

nonisolated enum TalkMood: Equatable {
  case off, waiting, listening, thinking, speaking, ringing

  init(phase: Talk.Phase, isSpeaking: Bool) {
    self =
      switch phase {
      case .off: .off
      // A signal of the pomodoro comes without a question.
      case .waiting: isSpeaking ? .speaking : .waiting
      case .listening: .listening
      case .answering: isSpeaking ? .speaking : .thinking
      case .ringing: .ringing
      }
  }
}

extension AppModel {
  var mood: TalkMood { TalkMood(phase: talk.phase, isSpeaking: speaker.isSpeaking) }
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
