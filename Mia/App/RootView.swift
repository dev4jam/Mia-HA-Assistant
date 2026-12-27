import SwiftUI

struct RootView: View {
  @Environment(AppModel.self) private var model

  private var isSignedIn: Bool {
    if case .signedIn = model.account.state { true } else { false }
  }

  var body: some View {
    @Bindable var model = model

    Group {
      if !model.permissions.isPassed {
        PermissionsView(model: model.permissions)
      } else if isSignedIn {
        if model.settings.hasFinishedSetup {
          TalkView()
        } else {
          SetupView()
            .sheet(isPresented: .constant(!model.settings.hasSeenPlanNotice)) {
              PlanNoticeView { model.settings.hasSeenPlanNotice = true }
            }
        }
      } else {
        SignInView()
      }
    }
    .animation(.default, value: isSignedIn)
    .animation(.default, value: model.permissions.isPassed)
    .alert(Strings.Settings.unconfirmed, isPresented: $model.isSignOutUnconfirmed) {
      Button(Strings.Settings.ok) {}
    } message: {
      Text(Strings.Settings.unconfirmedMessage)
    }
    #if DEBUG
      // Not before the permissions screen: a connection makes the phone ask for the local network.
      .task(id: model.permissions.isPassed) {
        if model.permissions.isPassed {
          await model.connectTasksFromEnvironment()
          await model.connectHomeFromEnvironment()
        }
      }
      .task { await Lab.runIfAsked(model) }
    #endif
    .task(id: isSignedIn) {
      if isSignedIn, model.library.models.isEmpty { await model.library.load() }
    }
  }
}

#if DEBUG
  #Preview("Signed out") {
    RootView().environment(AppModel.sample(isSignedIn: false))
  }

  #Preview("Signed in") {
    RootView().environment(AppModel.sample())
  }
#endif
