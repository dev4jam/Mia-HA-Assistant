import MiaTheme
import MiaUI
import SwiftUI

/// The first launch: one page per thing Mia needs. Every page can be skipped and is also in Settings.
struct SetupView: View {
  enum Step: Int, CaseIterable {
    case language, voice, home, weather
  }

  @Environment(AppModel.self) private var model
  @State private var step = Step.language

  var body: some View {
    NavigationStack {
      Group {
        switch step {
        case .language: SetupModels()
        case .voice: VoicesView()
        case .home: HomeView()
        case .weather: WeatherView()
        }
      }
      .safeAreaInset(edge: .bottom) {
        VStack(spacing: Spacing.lg) {
          ProgressView(value: Double(step.rawValue + 1), total: Double(Step.allCases.count))
            .progressViewStyle(SoftProgressStyle())

          Button(step == Step.allCases.last ? Strings.Setup.finish : Strings.Setup.next, action: next)
            .buttonStyle(SoftButtonStyle(isStrong: true))
        }
        .padding(.horizontal, Spacing.xl)
        .padding(.vertical, Spacing.lg)
        .readableWidth()
        .background(Color.surface)
      }
      .toolbar {
        if let previous = Step(rawValue: step.rawValue - 1) {
          ToolbarItem(placement: .topBarLeading) {
            Button(Strings.Setup.back, systemImage: "chevron.left") { step = previous }
          }
        }
      }
    }
  }

  private func next() {
    if let next = Step(rawValue: step.rawValue + 1) { step = next } else { model.settings.hasFinishedSetup = true }
  }
}

struct SetupModels: View {
  var body: some View {
    SoftPage(Strings.Setup.title) {
      SoftSection(footer: Strings.Language.footer) { LanguageMenu() }

      ForEach(ModelRole.allCases) { ModelSection(role: $0) }
    }
  }
}

#if DEBUG
  #Preview {
    SetupView().environment(AppModel.sample())
  }
#endif
