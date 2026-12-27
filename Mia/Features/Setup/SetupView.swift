import SwiftUI

/// The first launch: one page per thing Mia needs. Every page can be skipped and is also in Settings.
struct SetupView: View {
  enum Step: Int, CaseIterable {
    case language, voice, home, weather, microphone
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
        case .microphone: SetupMicrophone()
        }
      }
      .safeAreaInset(edge: .bottom) {
        VStack(spacing: 12) {
          ProgressView(value: Double(step.rawValue + 1), total: Double(Step.allCases.count))

          Button(action: next) {
            Text(step == .microphone ? Strings.Setup.finish : Strings.Setup.next)
              .frame(maxWidth: .infinity)
          }
          .buttonStyle(.borderedProminent)
          .controlSize(.large)
        }
        .padding()
        .background(.bar)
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
  @Environment(AppModel.self) private var model

  var body: some View {
    @Bindable var settings = model.settings

    Form {
      Section {
        Picker(Strings.Language.title, selection: $settings.language) {
          ForEach(ConversationLanguage.allCases) { Text($0.title).tag($0) }
        }
      } footer: {
        Text(Strings.Language.footer)
      }

      ForEach(ModelRole.allCases) { ModelSection(role: $0) }
    }
    .navigationTitle(Strings.Setup.title)
    .navigationBarTitleDisplayMode(.inline)
  }
}

/// Asks for the microphone, loads the speech files and shows what Mia hears.
struct SetupMicrophone: View {
  @Environment(AppModel.self) private var model
  @State private var heard = ""
  @State private var error: EarError?
  @State private var isListening = false

  var body: some View {
    Form {
      Section {
        if isListening {
          Text(heard.isEmpty ? Strings.Setup.saySomething : heard)
        } else {
          Button(Strings.Setup.tryMicrophone) { isListening = true }
        }

        if let error {
          Text(error.message)
            .foregroundStyle(.red)
        }
      } footer: {
        Text(Strings.Setup.microphoneFooter)
      }

      Section {
        Button(Strings.Setup.tryVoice) { model.playSample() }
      }
    }
    .navigationTitle(Strings.Setup.microphone)
    .navigationBarTitleDisplayMode(.inline)
    .task(id: isListening) {
      guard isListening else { return }

      error = nil

      do {
        for try await piece in model.ear.listen(model.settings.language, hints: model.hints) { heard = piece.text }
      } catch {
        self.error = error as? EarError
        isListening = false
      }
    }
  }
}

#if DEBUG
  #Preview {
    SetupView().environment(AppModel.sample())
  }
#endif
