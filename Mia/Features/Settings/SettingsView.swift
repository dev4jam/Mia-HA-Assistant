import SwiftUI

struct SettingsView: View {
  enum Route: Hashable { case assistant, voices, home, weather }

  @Environment(AppModel.self) private var model
  @Environment(\.dismiss) private var dismiss
  @State private var path = SettingsView.startPath

  var body: some View {
    @Bindable var settings = model.settings

    NavigationStack(path: $path) {
      Form {
        Section {
          Picker(Strings.Language.title, selection: $settings.language) {
            ForEach(ConversationLanguage.allCases) { Text($0.title).tag($0) }
          }
        } footer: {
          Text(Strings.Language.footer)
        }

        Section {
          NavigationLink(value: Route.assistant) { Label(Strings.Persona.title, systemImage: "person.crop.circle") }

          NavigationLink(value: Route.voices) { Label(Strings.Voices.title, systemImage: "speaker.wave.2") }

          NavigationLink(value: Route.home) { Label(Strings.Home.title, systemImage: "house") }

          NavigationLink(value: Route.weather) { Label(Strings.Weather.title, systemImage: "cloud.sun") }

          Toggle(Strings.Talk.captions, isOn: $settings.showsCaptions)
        }

        Section {
          Toggle(Strings.Settings.webSearch, isOn: $settings.usesWebSearch)
        } footer: {
          Text(Strings.Settings.webSearchFooter)
        }

        ForEach(ModelRole.allCases) { ModelSection(role: $0) }

        Section {
          Button(Strings.Settings.reload) {
            Task { await model.library.load() }
          }
          .disabled(model.library.isLoading)
        } footer: {
          if let error = model.library.error { Text(error.message) }
        }

        AccountSection()

        Section(Strings.Settings.requests) {
          if model.log.entries.isEmpty {
            Text(Strings.Settings.noRequests)
              .foregroundStyle(.secondary)
          }

          ForEach(model.log.entries) { RequestRow(entry: $0) }
        }
      }
      .navigationTitle(Strings.Settings.title)
      .navigationBarTitleDisplayMode(.inline)
      .navigationDestination(for: Route.self) { route in
        switch route {
        case .assistant: AssistantView()
        case .voices: VoicesView()
        case .home: HomeView()
        case .weather: WeatherView()
        }
      }
      .navigationDestination(for: PersonaFile.self) { PersonaEditor(file: $0, text: model.persona.text($0)) }
      .toolbar {
        ToolbarItem(placement: .confirmationAction) {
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
    Section(role.title) {
      Picker(Strings.Chat.model, selection: slug) {
        ForEach(model.library.models) { Text($0.displayName).tag($0.slug) }

        if model.library.models.isEmpty { Text(verbatim: "-").tag("") }
      }

      Picker(Strings.Effort.title, selection: effort) {
        ForEach(Effort.allCases) { Text($0.title).tag($0) }
      }
    }
  }
}

struct AccountSection: View {
  @Environment(AppModel.self) private var model
  @State private var isAsking = false

  private var email: String {
    if case .signedIn(let identity) = model.account.state { identity.email ?? identity.name ?? "" } else { "" }
  }

  var body: some View {
    Section(Strings.Settings.account) {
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
            .foregroundStyle(.red)
        }

        if let firstText = entry.firstText {
          Text(verbatim: "\(Strings.Settings.firstText) \(firstText.formatted(Self.seconds))")
        }

        Text(verbatim: "\(Strings.Settings.total) \(entry.total.formatted(Self.seconds))")
      }
      .font(.footnote)
      .foregroundStyle(.secondary)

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
