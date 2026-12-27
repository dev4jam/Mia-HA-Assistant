import MiaTheme
import MiaUI
import SwiftUI

/// Connects the to-do list.
struct TasksView: View {
  @Environment(AppModel.self) private var model
  @State private var repository = ""
  @State private var path = ""
  @State private var token = ""

  private var isReady: Bool { if case .ready = model.tasks.state { true } else { false } }

  private var canConnect: Bool {
    ![repository, path, token].contains(where: \.isEmpty) && model.tasks.state != .connecting
  }

  var body: some View {
    SoftPage(Strings.Tasks.title) {
      SoftSection(footer: Strings.Tasks.footer) {
        VStack(spacing: Spacing.md) {
          TextField(
            Strings.Tasks.repository, text: $repository, prompt: Text(verbatim: Strings.Tasks.repositoryExample)
          )
          .softField()

          TextField(Strings.Tasks.path, text: $path, prompt: Text(verbatim: Strings.Tasks.pathExample))
            .softField()

          if !isReady {
            SecureField(Strings.Tasks.token, text: $token)
              .softField()
          }
        }
        .padding(.vertical, Spacing.sm)
        .textInputAutocapitalization(.never)
        .autocorrectionDisabled()
        .disabled(isReady)
      }

      SoftSection(footer: Strings.Tasks.needs) {
        switch model.tasks.state {
        case .notSet: EmptyView()
        case .connecting: Text(Strings.Home.connecting)
        case .ready(let count):
          Label(Strings.Tasks.open(String(count)), systemImage: "checkmark.circle.fill")
        case .failed(let error):
          Text(error.message)
            .foregroundStyle(Color.alert)
        }

        if isReady {
          Button(Strings.Home.disconnect, role: .destructive) { model.tasks.disconnect() }
        } else {
          Button(Strings.Home.connect, action: connect)
            .disabled(!canConnect)
        }
      }
    }
    .task {
      repository = model.tasks.repository
      path = model.tasks.path
      await model.tasks.refresh()
    }
  }

  // MARK: - Private

  private func connect() {
    Task {
      await model.tasks.connect(repository: repository, path: path, token: token)

      if isReady { token = "" }
    }
  }
}

extension TaskError {
  var message: String {
    switch self {
    case .notSet, .badAddress: Strings.Tasks.badAddress
    case .badToken: Strings.Tasks.badToken
    case .notFound: Strings.Tasks.notFound
    case .noToday: Strings.Tasks.noToday
    case .unreachable: Strings.Tasks.unreachable
    case .notSaved: Strings.Home.notSaved
    case .server(let status): Strings.Tasks.server(String(status))
    }
  }
}

#if DEBUG
  #Preview {
    NavigationStack { TasksView().environment(AppModel.sample()) }
  }
#endif
