import MiaTheme
import MiaUI
import SwiftUI

/// Connects Home Assistant.
struct HomeView: View {
  @Environment(AppModel.self) private var model
  @State private var address = ""
  @State private var token = ""
  @State private var isAsking = false

  private var isReady: Bool { if case .ready = model.home.state { true } else { false } }

  var body: some View {
    SoftPage(Strings.Home.title) {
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
        if model.home.state != .notSet { HomeStatus(state: model.home.state) }

        if isReady {
          Button(Strings.Home.disconnect, role: .destructive) { isAsking = true }
            .confirmationDialog(Strings.Home.disconnectQuestion, isPresented: $isAsking, titleVisibility: .visible) {
              Button(Strings.Home.disconnect, role: .destructive) { model.home.disconnect() }

              Button(Strings.Settings.cancel, role: .cancel) {}
            }
        } else {
          Button(Strings.Home.connect, action: connect)
            .disabled(address.isEmpty || token.isEmpty || model.home.state == .connecting)
        }
      }
    }
    .task {
      address = model.home.address
      await model.home.refresh(force: true)
    }
  }

  // MARK: - Private

  private func connect() {
    Task {
      await model.home.connect(address: address, token: token)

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
