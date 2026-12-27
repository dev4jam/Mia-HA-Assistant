import MiaTheme
import MiaUI
import SwiftUI

struct SignInView: View {
  @Environment(AppModel.self) private var model
  @State private var failure: String?
  @State private var attempts = 0

  private var isWorking: Bool { model.account.state == .signingIn }

  var body: some View {
    GeometryReader { area in
      let isLow = area.size.width > area.size.height
      let layout =
        isLow ? AnyLayout(HStackLayout(spacing: Spacing.xxxl)) : AnyLayout(VStackLayout(spacing: Spacing.xl))

      layout {
        Dial(mode: isWorking ? .busy : .seconds) { size in
          Image(systemName: "waveform")
            .font(.system(size: size * 0.14))
            .foregroundStyle(Color.textPrimary)
        }
        .frame(maxWidth: 320, maxHeight: isLow ? 320 : .infinity)
        .accessibilityHidden(true)

        VStack(spacing: Spacing.xl) {
          Text(Strings.SignIn.title)
            .titleStyle()

          Text(Strings.SignIn.message)
            .foregroundStyle(Color.textSecondary)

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
        .frame(maxWidth: 440)
      }
      .multilineTextAlignment(.center)
      .padding(Spacing.xxl)
      .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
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
