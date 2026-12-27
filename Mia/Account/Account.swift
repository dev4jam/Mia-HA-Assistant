import Foundation
import Observation

/// The ChatGPT account: signing in and out, and a valid access token for every request.
@Observable
final class Account {
  enum State: Equatable {
    case signedOut
    case signingIn
    case signedIn(Identity)
  }

  // MARK: - Properties

  private(set) var state: State = .signedOut

  @ObservationIgnored private let store: SecretStore
  @ObservationIgnored private let server: AuthServer
  @ObservationIgnored private let browser = BrowserSignIn()
  @ObservationIgnored private var registration: Registration?
  @ObservationIgnored private var refreshing: Task<String, Error>?
  @ObservationIgnored private var listener: CallbackListener?

  // MARK: - Initialization

  init(store: SecretStore, server: AuthServer) {
    self.store = store
    self.server = server
    registration = (try? store.load(Self.registrationKey)).flatMap {
      try? JSONDecoder().decode(Registration.self, from: $0)
    }
    updateState()
  }

  // MARK: - Sign in and out

  func signIn() async throws {
    guard state != .signingIn else { return }

    state = .signingIn
    defer { updateState() }

    guard let listener = try? CallbackListener() else { throw SignInError.listenerFailed }

    self.listener = listener

    do {
      let port = try await listener.start()
      let attempt = AuthorizationAttempt(port: port, issuedClientID: registration?.clientID)

      guard
        let url = attempt.url(
          hostID: try hostID(), idTokenHint: registration?.tokens?.idToken, loginHint: registration?.identity.email),
        browser.open(url, onClose: { Task { await listener.stop() } })
      else { throw SignInError.listenerFailed }

      let callback = try await listener.callback()
      browser.close()
      await listener.stop()
      try await finish(attempt, callback: callback)
    } catch {
      browser.close()
      await listener.stop()
      throw error
    }
  }

  /// Exchanges the code and stores the account only after its identity is verified.
  func finish(_ attempt: AuthorizationAttempt, callback: [String: String]) async throws {
    let grant = try attempt.grant(from: callback)
    let response = try await server.exchange(grant, attempt: attempt)

    guard let idToken = response.idToken else { throw SignInError.invalidIdentity }

    let identity = try IDToken.verify(
      idToken, keys: await server.signingKeys(), clientID: grant.clientID, nonce: attempt.nonce)

    if let registration, registration.clientID == grant.clientID, registration.identity.subject != identity.subject {
      throw SignInError.differentAccount
    }

    let scopes = (response.scope ?? "").split(separator: " ").map(String.init)
    let allowsPlan = scopes.contains(OAuth.planScope)
    var tokens: Registration.Tokens?

    if allowsPlan, let refreshToken = response.refreshToken {
      tokens = Registration.Tokens(
        accessToken: response.accessToken, refreshToken: refreshToken, idToken: idToken, scopes: scopes,
        expiresAt: .now.addingTimeInterval(response.expiresIn))
    }

    try save(Registration(clientID: grant.clientID, identity: identity, tokens: tokens))

    if tokens == nil { throw SignInError.planUseNotAllowed }
  }

  /// Returns `false` when OpenAI did not confirm the sign-out. The tokens are removed from the phone either way.
  func signOut() async -> Bool {
    refreshing?.cancel()
    refreshing = nil

    guard var registration, let tokens = registration.tokens else { return true }

    let isConfirmed = await server.revoke(tokens.refreshToken, clientID: registration.clientID)
    registration.tokens = nil
    try? save(registration)
    updateState()

    return isConfirmed
  }

  // MARK: - Tokens

  /// A valid access token. `rejected` is a token the API has just refused; it is renewed even if it looks fresh.
  func accessToken(replacing rejected: String? = nil) async throws -> String {
    guard let tokens = registration?.tokens else { throw BrainError.signedOut }

    if tokens.accessToken != rejected, !tokens.needsRefresh(at: .now) { return tokens.accessToken }

    // One renewal at a time: the refresh token works only once.
    // It runs to its end even when nobody waits any more, or the new refresh token would be lost.
    let task =
      refreshing
      ?? Task {
        defer { refreshing = nil }

        return try await renew()
      }
    refreshing = task

    guard let token = try await Deadline.run(Self.patience, { try await task.value }) else { throw BrainError.network }

    return token
  }

  /// Renews a token that ends soon while nobody waits for an answer.
  func keepFresh() async {
    guard let tokens = registration?.tokens, tokens.needsRefresh(at: .now, early: Self.early) else { return }

    _ = try? await accessToken(replacing: tokens.accessToken)
  }

  // MARK: - Private

  /// A little more than the server gets.
  private static let patience = Duration.seconds(25)
  /// `keepFresh` comes every ten minutes.
  private static let early: TimeInterval = 1_200
  private static let registrationKey = "registration"
  private static let hostKey = "host-id"

  private static let deadRefreshCodes: Set = [
    "invalid_grant", "invalid_refresh_token", "token_expired", "refresh_token_expired", "refresh_token_invalidated",
    "refresh_token_reused",
  ]

  private func renew() async throws -> String {
    guard var registration, var tokens = registration.tokens else { throw BrainError.signedOut }

    do {
      let response = try await server.refresh(tokens.refreshToken, clientID: registration.clientID)

      // Signed out while the request was running: do not bring the account back.
      guard self.registration?.tokens?.refreshToken == tokens.refreshToken else { throw BrainError.signedOut }

      tokens.accessToken = response.accessToken
      tokens.refreshToken = response.refreshToken ?? tokens.refreshToken
      tokens.scopes = response.scope.map { $0.split(separator: " ").map(String.init) } ?? tokens.scopes
      tokens.expiresAt = .now.addingTimeInterval(response.expiresIn)
      registration.tokens = tokens
      try save(registration)

      return tokens.accessToken
    } catch SignInError.server(let code) where Self.deadRefreshCodes.contains(code) {
      registration.tokens = nil
      try? save(registration)
      updateState()
      throw BrainError.signedOut
    } catch SignInError.network {
      throw BrainError.network
    }
  }

  private func hostID() throws -> String {
    if let data = try store.load(Self.hostKey), let saved = String(data: data, encoding: .utf8) { return saved }

    let created = "urn:uuid:\(UUID().uuidString.lowercased())"
    try store.save(Data(created.utf8), as: Self.hostKey)

    return created
  }

  private func save(_ value: Registration) throws {
    // Memory first: if the Keychain write fails, this run still holds the only valid refresh token.
    registration = value
    try store.save(try JSONEncoder().encode(value), as: Self.registrationKey)
  }

  private func updateState() {
    if let registration, registration.tokens != nil {
      state = .signedIn(registration.identity)
    } else {
      state = .signedOut
    }
  }
}
