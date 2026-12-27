import Foundation
import Testing

@testable import Mia

struct AccountTests {
  private nonisolated static let tokenReply = """
    {"access_token":"access-2","refresh_token":"refresh-2","expires_in":3600,"scope":"openid \(OAuth.planScope)"}
    """

  private func account(_ store: MemoryStore, _ server: StubProtocol.Server) -> Account {
    Account(store: store, server: AuthServer(session: StubProtocol.session(for: server)))
  }

  // MARK: - Finishing the sign-in

  private func finish(
    store: MemoryStore, clientID: String?, returned: String = "oaiapp_1", subject: String = "user-1",
    scope: String = "openid \(OAuth.planScope)"
  ) async throws -> (Account, StubProtocol.Server) {
    let signer = try TestSigner()
    let idToken = try signer.token(audience: returned, subject: subject)
    let keys = signer.keysJSON
    let server = StubProtocol.Server { request, _ in
      request.url == OAuth.keysURL
        ? .init(body: keys)
        : .init(
          body: """
            {"access_token":"access-1","refresh_token":"refresh-1","id_token":"\(idToken)","expires_in":3600,\
            "scope":"\(scope)"}
            """)
    }
    let account = account(store, server)
    let attempt = AuthorizationAttempt(port: 7, issuedClientID: clientID, state: "s", nonce: "nonce", verifier: "v")
    try await account.finish(attempt, callback: ["state": "s", "code": "c", "client_id": returned])

    return (account, server)
  }

  @Test func storesAVerifiedAccount() async throws {
    let store = MemoryStore()
    let (account, server) = try await finish(store: store, clientID: nil)

    #expect(store.registration?.clientID == "oaiapp_1")
    #expect(store.registration?.tokens?.refreshToken == "refresh-1")
    #expect(try await account.accessToken() == "access-1")

    let body = try #require(server.requests.first { $0.url == OAuth.tokenURL }?.body)
    #expect(body.contains("grant_type=authorization_code"))
    #expect(body.contains("client_id=oaiapp_1"))
    #expect(body.contains("code_verifier=v"))
    #expect(body.contains("redirect_uri=http%3A%2F%2F127.0.0.1%3A7%2Fauth%2Fcallback"))
  }

  @Test func keepsTheRegistrationWhenPlanUseIsNotAllowed() async throws {
    let store = MemoryStore()

    await #expect(throws: SignInError.planUseNotAllowed) {
      _ = try await finish(store: store, clientID: nil, scope: "openid email")
    }
    #expect(store.registration?.clientID == "oaiapp_1")
    #expect(store.registration?.tokens == nil)
  }

  @Test func refusesAnotherPersonOnTheSameRegistration() async throws {
    let store = try MemoryStore(registration: .test())

    await #expect(throws: SignInError.differentAccount) {
      _ = try await finish(store: store, clientID: "oaiapp_1", subject: "user-2")
    }
    #expect(store.registration?.identity.subject == "user-1")
    #expect(store.registration?.tokens?.accessToken == "access-1")
  }

  // MARK: - Tokens

  @Test func startsSignedInFromTheStore() throws {
    let server = StubProtocol.Server { _, _ in .init(status: 500) }

    #expect(account(try MemoryStore(registration: .test()), server).state == .signedIn(Registration.test().identity))
    #expect(account(MemoryStore(), server).state == .signedOut)
    #expect(account(MemoryStore(["registration": Data("broken".utf8)]), server).state == .signedOut)
  }

  @Test func usesAFreshTokenWithoutTheNetwork() async throws {
    let server = StubProtocol.Server { _, _ in .init(status: 500) }

    #expect(try await account(try MemoryStore(registration: .test()), server).accessToken() == "access-1")
    #expect(server.requests.isEmpty)
  }

  @Test func renewsOnceForParallelRequestsAndSavesTheNewPair() async throws {
    let store = try MemoryStore(registration: .test(expiresIn: 100))
    let server = StubProtocol.Server { _, _ in .init(body: Self.tokenReply) }
    let account = account(store, server)

    async let first = account.accessToken()
    async let second = account.accessToken()
    async let third = account.accessToken()

    #expect(try await [first, second, third] == ["access-2", "access-2", "access-2"])
    #expect(server.requests.count == 1)
    #expect(server.requests.first?.body.contains("refresh_token=refresh-1") == true)
    #expect(store.registration?.tokens?.refreshToken == "refresh-2")
    #expect(store.registration?.tokens?.idToken == "id")
  }

  /// The bug of 28.12.2026: "stop" had no effect for as long as the server of the tokens said nothing.
  @Test func whoeverStopsWaitingIsFreeAtOnce() async throws {
    let server = StubProtocol.Server { _, _ in .init(hangs: true) }
    let account = account(try MemoryStore(registration: .test(expiresIn: 0)), server)
    let start = ContinuousClock.now
    let asking = Task { try await account.accessToken() }
    try await Task.sleep(for: .milliseconds(50))
    asking.cancel()

    await #expect(throws: CancellationError.self) { try await asking.value }
    #expect(start.duration(to: .now) < .seconds(5))

    // The renewal still runs. A second one would spend the same refresh token again.
    let next = Task { try await account.accessToken() }
    try await Task.sleep(for: .milliseconds(50))
    next.cancel()
    _ = try? await next.value
    #expect(server.requests.count == 1)
  }

  @Test(arguments: [(600.0, 1), (3_600.0, 0)])
  func renewsAheadOfTime(expiresIn: Double, requests: Int) async throws {
    let server = StubProtocol.Server { _, _ in .init(body: Self.tokenReply) }
    let account = account(try MemoryStore(registration: .test(expiresIn: expiresIn)), server)
    await account.keepFresh()

    #expect(server.requests.count == requests)
  }

  @Test func renewsARefusedTokenOnlyOnce() async throws {
    let server = StubProtocol.Server { _, _ in .init(body: Self.tokenReply) }
    let account = account(try MemoryStore(registration: .test()), server)

    #expect(try await account.accessToken(replacing: "access-1") == "access-2")
    // A second request that was refused with the old token must not spend the new refresh token.
    #expect(try await account.accessToken(replacing: "access-1") == "access-2")
    #expect(server.requests.count == 1)
  }

  @Test(arguments: [#"{"error":"invalid_grant"}"#, #"{"error":{"code":"refresh_token_reused"}}"#])
  func aDeadRefreshTokenSignsOutButKeepsTheRegistration(body: String) async throws {
    let store = try MemoryStore(registration: .test(expiresIn: 0))
    let account = account(store, StubProtocol.Server { _, _ in .init(status: 400, body: body) })

    await #expect(throws: BrainError.signedOut) { try await account.accessToken() }
    #expect(account.state == .signedOut)
    #expect(store.registration?.clientID == "oaiapp_1")
    #expect(store.registration?.tokens == nil)
  }

  @Test(arguments: [StubProtocol.Reply(status: 503), StubProtocol.Reply(error: URLError(.notConnectedToInternet))])
  func aNetworkProblemKeepsTheTokens(reply: StubProtocol.Reply) async throws {
    let store = try MemoryStore(registration: .test(expiresIn: 0))
    let account = account(store, StubProtocol.Server { _, _ in reply })

    await #expect(throws: BrainError.network) { try await account.accessToken() }
    #expect(account.state == .signedIn(Registration.test().identity))
    #expect(store.registration?.tokens?.refreshToken == "refresh-1")
  }

  // MARK: - Signing out

  @Test(arguments: [(200, true), (500, false)])
  func signingOutRemovesTheTokens(status: Int, isConfirmed: Bool) async throws {
    let store = try MemoryStore(registration: .test())
    let server = StubProtocol.Server { _, _ in .init(status: status) }
    let account = account(store, server)

    #expect(await account.signOut() == isConfirmed)
    #expect(account.state == .signedOut)
    #expect(store.registration?.tokens == nil)
    #expect(store.registration?.clientID == "oaiapp_1")
    #expect(server.requests.first?.url == OAuth.revokeURL)
    await #expect(throws: BrainError.signedOut) { try await account.accessToken() }
  }

  // MARK: - Keychain

  @Test func keychainSavesReplacesAndLoads() throws {
    let store = KeychainStore(service: "mia.tests.\(UUID().uuidString)")

    #expect(try store.load("a") == nil)
    try store.save(Data("one".utf8), as: "a")
    try store.save(Data("two".utf8), as: "a")
    #expect(try store.load("a") == Data("two".utf8))
    #expect(try store.load("b") == nil)
  }
}
