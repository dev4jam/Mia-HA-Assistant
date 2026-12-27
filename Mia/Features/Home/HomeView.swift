import MiaTheme
import MiaUI
import SwiftUI

/// Picks the system that runs the home and connects it.
struct HomeView: View {
  @Environment(AppModel.self) private var model

  private var provider: Binding<String> {
    Binding {
      model.home.current.id
    } set: {
      model.home.use($0)
    }
  }

  var body: some View {
    SoftPage(Strings.Home.title) {
      SoftSection {
        SoftMenu(Strings.Home.source, selection: provider, options: model.home.providers.map { ($0.id, $0.title) })
      }

      if model.home.current === model.appleHome { AppleHomeSection() } else { HomeAssistantSection() }
    }
  }
}

struct HomeAssistantSection: View {
  @Environment(AppModel.self) private var model
  @State private var address = ""
  @State private var token = ""
  @State private var isAsking = false

  private var home: HomeAssistant { model.home.homeAssistant }
  private var isReady: Bool { if case .ready = home.state { true } else { false } }

  var body: some View {
    Group {
      SoftSection(footer: Strings.Home.footer) {
        VStack(spacing: Spacing.md) {
          TextField(Strings.Home.address, text: $address, prompt: Text(verbatim: Strings.Home.addressExample))
            .keyboardType(.URL)
            .textContentType(.URL)
            .softField()

          if !isReady {
            SecureField(Strings.Home.token, text: $token)
              .softField()
          }
        }
        .padding(.vertical, Spacing.sm)
        .textInputAutocapitalization(.never)
        .autocorrectionDisabled()
        .disabled(isReady)
      }

      SoftSection(footer: Strings.Home.needs) {
        if home.state != .notSet { HomeStatus(state: home.state) }

        if isReady {
          Button(Strings.Home.disconnect, role: .destructive) { isAsking = true }
            .confirmationDialog(Strings.Home.disconnectQuestion, isPresented: $isAsking, titleVisibility: .visible) {
              Button(Strings.Home.disconnect, role: .destructive) { home.disconnect() }

              Button(Strings.Settings.cancel, role: .cancel) {}
            }
        } else {
          Button(Strings.Home.connect, action: connect)
            .disabled(address.isEmpty || token.isEmpty || home.state == .connecting)
        }
      }
    }
    .task {
      address = home.address
      await home.refresh(force: true)
    }
  }

  // MARK: - Private

  private func connect() {
    Task {
      await home.connect(address: address, token: token)

      if isReady { token = "" }
    }
  }
}

struct HomeStatus: View {
  let state: HomeAssistant.State

  var body: some View {
    switch state {
    case .notSet:
      EmptyView()
    case .connecting:
      HStack {
        Text(Strings.Home.connecting)

        Spacer()

        ProgressView()
      }
    case .ready(let count):
      Label {
        VStack(alignment: .leading) {
          Text(Strings.Home.connected)

          Text(Strings.Home.tools(String(count)))
            .captionStyle()
        }
      } icon: {
        Image(systemName: "checkmark.circle.fill")
      }
    case .failed(let error):
      Text(error.message)
        .foregroundStyle(Color.alert)
    }
  }
}

#if DEBUG
  #Preview {
    NavigationStack { HomeView().environment(AppModel.sample()) }
  }
#endif
