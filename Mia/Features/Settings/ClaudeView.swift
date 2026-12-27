import MiaTheme
import MiaUI
import SwiftUI

/// The owner's key for the Claude API.
struct ClaudeView: View {
  @Environment(AppModel.self) private var model
  @State private var key = ""
  @State private var isAsking = false

  private var account: ClaudeAccount { model.claude }

  var body: some View {
    SoftPage(Strings.Claude.title) {
      SoftSection(footer: Strings.Claude.footer) {
        if account.key == nil || account.state == .failed(.badKey) {
          SecureField(Strings.Claude.key, text: $key)
            .softField()
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .padding(.vertical, Spacing.sm)

          Button(Strings.Claude.connect, action: connect)
            .disabled(key.isEmpty || account.state == .connecting)
        }

        status

        if let console = Links.console { Link(Strings.Claude.console, destination: console) }
      }

      SoftSection(footer: Strings.Claude.next) {
        ForEach(account.models) { Text($0.displayName) }

        if account.key != nil {
          Button(Strings.Claude.disconnect, role: .destructive) { isAsking = true }
            .confirmationDialog(Strings.Claude.question, isPresented: $isAsking, titleVisibility: .visible) {
              Button(Strings.Claude.disconnect, role: .destructive) { account.disconnect() }

              Button(Strings.Settings.cancel, role: .cancel) {}
            }
        }
      }
    }
    .task { await account.refresh() }
  }

  @ViewBuilder private var status: some View {
    switch account.state {
    case .notSet: EmptyView()
    case .connecting: Text(Strings.Claude.connecting).foregroundStyle(Color.textSecondary)
    case .ready: Label(Strings.Claude.connected, systemImage: "checkmark.circle.fill")
    case .failed(let error): Text(error.message).foregroundStyle(Color.alert)
    }
  }

  private func connect() {
    Task {
      await account.connect(key)

      if account.state == .ready { key = "" }
    }
  }
}

#if DEBUG
  #Preview {
    NavigationStack { ClaudeView().environment(AppModel.sample()) }
  }
#endif
