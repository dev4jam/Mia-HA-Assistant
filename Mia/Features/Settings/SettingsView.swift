import MiaTheme
import MiaUI
import SwiftUI

struct SettingsView: View {
  enum Route: Hashable { case assistant, voices, home, weather, tasks, microphoneTest }

  @Environment(AppModel.self) private var model
  @Environment(\.dismiss) private var dismiss
  @State private var path = SettingsView.startPath

  var body: some View {
    @Bindable var settings = model.settings

    NavigationStack(path: $path) {
      SoftPage(Strings.Settings.title) {
        SoftSection(footer: Strings.Language.footer) { LanguageMenu() }

        SoftSection {
          NavigationLink(value: Route.assistant) {
            SoftLinkLabel(Strings.Persona.title, symbol: "person.crop.circle")
          }

          NavigationLink(value: Route.voices) { SoftLinkLabel(Strings.Voices.title, symbol: "speaker.wave.2") }

          NavigationLink(value: Route.home) { SoftLinkLabel(Strings.Home.title, symbol: "house") }

          NavigationLink(value: Route.weather) {
            SoftLinkLabel(Strings.Weather.title, symbol: "cloud.sun", value: model.weather.place?.name)
          }

          NavigationLink(value: Route.tasks) { SoftLinkLabel(Strings.Tasks.title, symbol: "checklist") }

          Toggle(Strings.Talk.captions, isOn: $settings.showsCaptions)
        }

        SoftSection(footer: Strings.Settings.daylightFooter) {
          Toggle(Strings.Settings.daylight, isOn: $settings.followsDaylight)
        }

        ForEach(ModelRole.allCases) { ModelSection(role: $0) }

        SoftSection(footer: model.library.error?.message) {
          Button(Strings.Settings.reload) {
            Task { await model.library.load() }
          }
          .disabled(model.library.isLoading)
        }

        SoftSection(footer: Strings.Settings.webSearchFooter) {
          Toggle(Strings.Settings.webSearch, isOn: $settings.usesWebSearch)
        }

        AccountSection()

        #if DEBUG
          SoftSection {
            NavigationLink(value: Route.microphoneTest) { SoftLinkLabel(MicrophoneTestView.title, symbol: "waveform") }
          }
        #endif

        SoftSection(Strings.Settings.requests) {
          if model.log.entries.isEmpty {
            Text(Strings.Settings.noRequests)
              .foregroundStyle(Color.textSecondary)
          }

          ForEach(model.log.entries) { RequestRow(entry: $0) }
        }
      }
      .navigationDestination(for: Route.self) { route in
        switch route {
        case .assistant: AssistantView()
        case .voices: VoicesView()
        case .home: HomeView()
        case .weather: WeatherView()
        case .tasks: TasksView()
        case .microphoneTest:
          #if DEBUG
            MicrophoneTestView()
          #else
            EmptyView()
          #endif
        }
      }
      .navigationDestination(for: PersonaFile.self) { PersonaEditor(file: $0, text: model.persona.text($0)) }
      .toolbar {
        ToolbarItem(placement: .topBarTrailing) {
          Button(Strings.Settings.done, systemImage: "checkmark") { dismiss() }
        }
      }
    }
  }

  /// Debug builds can open a page at once for screenshots.
  private static var startPath: NavigationPath {
    var path = NavigationPath()

    #if DEBUG
      let sample = UserDefaults.standard.string(forKey: "sample")

      if sample == "assistant" || sample == "soul" { path.append(Route.assistant) }

      if sample == "voices" { path.append(Route.voices) }

      if sample == "home" { path.append(Route.home) }

      if sample == "weather" { path.append(Route.weather) }

      if sample == "tasks" { path.append(Route.tasks) }

      if sample == "soul" { path.append(PersonaFile.soul) }
    #endif

    return path
  }
}

struct ModelSection: View {
  @Environment(AppModel.self) private var model
  let role: ModelRole

  private var slug: Binding<String> {
    Binding {
      role.model(chosen: model.settings.model(for: role), in: model.library.models)?.slug ?? ""
    } set: {
      model.settings.setModel($0, for: role)
    }
  }

  private var effort: Binding<Effort> {
    Binding {
      model.settings.effort(for: role)
    } set: {
      model.settings.setEffort($0, for: role)
    }
  }

  var body: some View {
    SoftSection(role.title) {
      SoftMenu(
        Strings.Chat.model, selection: slug, options: model.library.models.map { ($0.slug, $0.displayName) })

      SoftMenu(Strings.Effort.title, selection: effort, options: Effort.allCases.map { ($0, $0.title) })
    }
  }
}

struct LanguageMenu: View {
  @Environment(AppModel.self) private var model

  var body: some View {
    @Bindable var settings = model.settings

    SoftMenu(
      Strings.Language.title, selection: $settings.language,
      options: ConversationLanguage.allCases.map { ($0, $0.title) })
  }
}

struct AccountSection: View {
  @Environment(AppModel.self) private var model
  @State private var isAsking = false

  private var email: String {
    if case .signedIn(let identity) = model.account.state { identity.email ?? identity.name ?? "" } else { "" }
  }

  var body: some View {
    SoftSection(Strings.Settings.account) {
      Text(email)

      UsageLink()

      Button(Strings.Settings.signOut, role: .destructive) { isAsking = true }
        .confirmationDialog(Strings.Settings.signOutQuestion, isPresented: $isAsking, titleVisibility: .visible) {
          Button(Strings.Settings.signOut, role: .destructive) {
            Task { await model.signOut() }
          }

          Button(Strings.Settings.cancel, role: .cancel) {}
        }
    }
  }
}

struct RequestRow: View {
  let entry: RequestLog.Entry

  private static let seconds = Duration.UnitsFormatStyle(
    allowedUnits: [.seconds], width: .narrow, fractionalPart: .show(length: 1))

  var body: some View {
    VStack(alignment: .leading, spacing: 4) {
      LabeledContent(entry.model) { Text(entry.date, format: .dateTime.hour().minute()) }

      HStack {
        if !entry.isSuccess {
          Text(Strings.Settings.failed)
            .foregroundStyle(Color.alert)
        }

        if let firstText = entry.firstText {
          Text(verbatim: "\(Strings.Settings.firstText) \(firstText.formatted(Self.seconds))")
        }

        Text(verbatim: "\(Strings.Settings.total) \(entry.total.formatted(Self.seconds))")
      }
      .font(.footnote)
      .foregroundStyle(Color.textSecondary)

      if let actions = entry.actions {
        Text(actions.joined(separator: ", "))
          .font(.footnote)
      }
    }
    .monospacedDigit()
  }
}

#if DEBUG
  #Preview {
    SettingsView().environment(AppModel.sample())
  }
#endif
