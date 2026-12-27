import AuthenticationServices

/// Shows OpenAI's sign-in page in the system browser sheet.
///
/// The page returns to `http://127.0.0.1`, which the sheet does not report, so the sheet is closed by the
/// caller once `CallbackListener` has the answer.
final class BrowserSignIn: NSObject, ASWebAuthenticationPresentationContextProviding {
  private var session: ASWebAuthenticationSession?

  /// `onClose` runs when the user closes the sheet.
  func open(_ url: URL, onClose: @escaping @Sendable () -> Void) -> Bool {
    let session = ASWebAuthenticationSession(url: url, callback: .customScheme("mia-unused")) { @Sendable _, _ in
      onClose()
    }
    session.presentationContextProvider = self
    self.session = session

    return session.start()
  }

  func close() {
    session?.cancel()
    session = nil
  }

  func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
    let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }

    if let window = scenes.flatMap(\.windows).first(where: \.isKeyWindow) { return window }

    // The sheet is opened by a button on screen, so a scene always exists.
    guard let scene = scenes.first else { preconditionFailure("Sign-in needs a window scene") }

    return ASPresentationAnchor(windowScene: scene)
  }
}
