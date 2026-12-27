import SwiftUI

struct SignInView: View {
  @Environment(AppModel.self) private var model
  @State private var failure: String?
  @State private var attempts = 0

  private var isWorking: Bool { model.account.state == .signingIn }

  var body: some View {
    VStack(spacing: 24) {
      Spacer()

      Image(systemName: "waveform")
        .font(.largeTitle)
        .imageScale(.large)
        .symbolEffect(.variableColor.iterative, isActive: isWorking)
        .accessibilityHidden(true)

      VStack(spacing: 8) {
        Text(Strings.SignIn.title)
          .font(.largeTitle)
          .bold()

        Text(Strings.SignIn.message)
          .foregroundStyle(.secondary)
      }

      Spacer()

      if let failure {
        Text(failure)
          .font(.callout)
          .foregroundStyle(.red)
      }

      Button {
        attempts += 1
      } label: {
        Text(isWorking ? Strings.SignIn.working : Strings.SignIn.button)
          .bold()
          .frame(maxWidth: .infinity)
      }
      .buttonStyle(.borderedProminent)
      .controlSize(.extraLarge)
      .tint(.primary)
      .foregroundStyle(.background)
      .disabled(isWorking)
    }
    .multilineTextAlignment(.center)
    .padding()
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
