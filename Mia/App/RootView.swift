import SwiftUI

struct RootView: View {
  @Environment(AppModel.self) private var model

  private var isSignedIn: Bool {
    if case .signedIn = model.account.state { true } else { false }
  }

  var body: some View {
    @Bindable var model = model

    Group {
      if isSignedIn {
        if model.settings.hasFinishedSetup { TalkView() } else {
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
    .alert(Strings.Settings.unconfirmed, isPresented: $model.isSignOutUnconfirmed) {
      Button(Strings.Settings.ok) {}
    } message: {
      Text(Strings.Settings.unconfirmedMessage)
    }
    #if DEBUG
      .task { await model.connectHomeFromEnvironment() }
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
