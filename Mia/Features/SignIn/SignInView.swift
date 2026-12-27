import MiaTheme
import MiaUI
import SwiftUI

struct SignInView: View {
  @Environment(AppModel.self) private var model
  @State private var failure: String?
  @State private var attempts = 0

  private var isWorking: Bool { model.account.state == .signingIn }

  var body: some View {
    VStack(spacing: 24) {
      Spacer()

      Dial(mode: isWorking ? .busy : .seconds) {
        Image(systemName: "waveform")
          .font(.largeTitle)
          .foregroundStyle(Color.textPrimary)
      }
      .frame(maxWidth: 240)
      .accessibilityHidden(true)

      VStack(spacing: 8) {
        Text(Strings.SignIn.title)
          .titleStyle()

        Text(Strings.SignIn.message)
          .foregroundStyle(Color.textSecondary)
      }

      Spacer()

      if let failure {
        Text(failure)
          .font(.callout)
          .foregroundStyle(Color.alert)
      }

      Button {
        attempts += 1
      } label: {
        Text(isWorking ? Strings.SignIn.working : Strings.SignIn.button)
      }
      .buttonStyle(SoftButtonStyle(isStrong: true))
      .disabled(isWorking)
    }
    .multilineTextAlignment(.center)
    .padding(Spacing.xxl)
    .frame(maxWidth: .infinity)
    .background(Color.surface.ignoresSafeArea())
    .task(id: attempts) {
      if attempts > 0 { await signIn() }
    }
  }

  // MARK: - Private

  private func signIn() async {
    failure = nil

    do {
      try await model.account.signIn()
    } catch {
      failure = (error as? SignInError).map(\.message) ?? Strings.Failure.network
    }
  }
}

#if DEBUG
  #Preview {
    SignInView().environment(AppModel.sample(isSignedIn: false))
  }
#endif
