import SwiftUI

/// The main screen: one shape that shows what Mia is doing, and a few words.
struct TalkView: View {
  enum Page: String, Identifiable {
    case chat, settings

    var id: String { rawValue }
  }

  @Environment(AppModel.self) private var model
  @Environment(\.scenePhase) private var scenePhase
  @State private var page = TalkView.startPage
  @State private var isMuted = false

  private var isOn: Bool { scenePhase != .background && page == nil && !isMuted }

  var body: some View {
    ZStack {
      Color.black.ignoresSafeArea()

      Button(action: tap) { TalkStage(isMuted: isMuted) }
        .buttonStyle(.plain)
        .accessibilityLabel(Strings.Talk.tapHint)

      VStack {
        Spacer()

        TalkBar(isMuted: $isMuted, page: $page)
      }
    }
    .environment(\.colorScheme, .dark)
    .statusBarHidden()
    .sheet(item: $page) { page in
      switch page {
      case .chat: ChatView()
      case .settings: SettingsView()
      }
    }
    .onChange(of: isOn, initial: true) { model.setTalking(isOn) }
    .onDisappear { model.setTalking(false) }
  }

  // MARK: - Private

  private func tap() {
    if isMuted { isMuted = false } else { model.talk.tap() }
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

struct TalkBar: View {
  @Environment(AppModel.self) private var model
  @Binding var isMuted: Bool
  @Binding var page: TalkView.Page?

  var body: some View {
    HStack {
      Button(Strings.Talk.chat, systemImage: "keyboard") { page = .chat }

      Spacer()

      Button(isMuted ? Strings.Talk.unmute : Strings.Talk.mute, systemImage: isMuted ? "mic.slash.fill" : "mic") {
        isMuted.toggle()
      }
      .tint(isMuted ? .red : .white)

      Spacer()

      Button(Strings.Chat.settings, systemImage: "gearshape") { page = .settings }
    }
    .labelStyle(.iconOnly)
    .buttonStyle(.bordered)
    .buttonBorderShape(.circle)
    .controlSize(.extraLarge)
    .tint(.white)
    .padding(.horizontal, 32)
    .padding(.bottom, 12)
  }
}

/// The shape, the state in one word and the captions.
struct TalkStage: View {
  @Environment(AppModel.self) private var model
  let isMuted: Bool

  private var mood: TalkMood { TalkMood(phase: model.talk.phase, isSpeaking: model.speaker.isSpeaking) }

  private var title: String {
    if isMuted { return Strings.Talk.muted }

    if let problem = model.talk.problem { return problem.message }

    return switch mood {
    case .off: Strings.Talk.off
    case .waiting: model.settings.language.triggerHint
    case .listening: Strings.Talk.listening
    case .thinking: Strings.Chat.thinking
    case .speaking: Strings.Talk.speaking
    }
  }

  private var caption: String {
    switch mood {
    case .off, .waiting: ""
    case .listening, .thinking: model.talk.words
    case .speaking: model.conversation.messages.last?.text ?? ""
    }
  }

  var body: some View {
    VStack(spacing: 40) {
      Spacer()

      TalkShape(mood: mood)
        .frame(maxWidth: 320)
        .aspectRatio(1, contentMode: .fit)

      VStack(spacing: 14) {
        Text(title)
          .font(.headline)
          .foregroundStyle(.white.opacity(mood == .waiting ? 0.45 : 0.75))

        if model.settings.showsCaptions {
          Text(caption)
            .font(.title3)
            .foregroundStyle(.white)
            .lineLimit(5)
            .truncationMode(.head)
        }
      }
      .multilineTextAlignment(.center)
      .frame(minHeight: 150, alignment: .top)

      Spacer()
    }
    .padding(.horizontal, 28)
    .padding(.bottom, 60)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .contentShape(.rect)
    .animation(.smooth, value: mood)
  }
}

#if DEBUG
  #Preview {
    TalkView().environment(AppModel.sample())
  }
#endif
