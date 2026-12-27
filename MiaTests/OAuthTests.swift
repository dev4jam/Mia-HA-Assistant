import Foundation
import Testing

@testable import Mia

struct OAuthTests {
  private func query(_ url: URL?) throws -> [String: String] {
    let url = try #require(url)
    let items = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems)

    return Dictionary(uniqueKeysWithValues: items.map { ($0.name, $0.value ?? "") })
  }

  /// The example from RFC 7636, appendix B.
  @Test func codeChallengeMatchesTheStandard() {
    #expect(
      OAuth.codeChallenge(for: "dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk")
        == "E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM")
  }

  @Test func randomValuesAreLongAndDifferent() {
    let values = Set((0..<50).map { _ in OAuth.randomToken() })

    #expect(values.count == 50)
    #expect(values.allSatisfy { $0.count == 43 })
  }

  @Test func encodesReservedCharacters() {
    #expect(OAuth.encode([("a", "x y+z/&=ё"), ("b", "ok-._~")]) == "a=x%20y%2Bz%2F%26%3D%D1%91&b=ok-._~")
  }

  @Test func base64URLRoundTrip() throws {
    for count in 0..<8 {
      let data = Data((0..<count).map { UInt8(250 + $0 % 6) })
      #expect(Data(base64URLEncoded: data.base64URLEncoded) == data)
    }
  }

  @Test func firstSignInRegistersTheApp() throws {
    let attempt = AuthorizationAttempt(port: 5_555, issuedClientID: nil, state: "s", nonce: "n", verifier: "v")
    let fields = try query(attempt.url(hostID: "urn:uuid:1", idTokenHint: "hint", loginHint: "mail"))

    #expect(fields["client_id"] == "dynamic_agent_client")
    #expect(fields["agent_name_hint"] == "Mia")
    #expect(fields["ext_agent_host_id"] == "urn:uuid:1")
    #expect(fields["redirect_uri"] == "http://127.0.0.1:5555/auth/callback")
    #expect(fields["resource"] == "https://api.openai.com/v1")
    #expect(fields["response_type"] == "code")
    #expect(fields["code_challenge_method"] == "S256")
    #expect(fields["code_challenge"] == OAuth.codeChallenge(for: "v"))
    #expect(fields["state"] == "s")
    #expect(fields["nonce"] == "n")
    #expect(
      Set((fields["scope"] ?? "").split(separator: " ")) == [
        "openid", "profile", "email", "offline_access", "resource.invoke", "chatgpt.tokens.use.direct",
      ])
    #expect(fields["id_token_hint"] == nil)
    #expect(fields["login_hint"] == nil)
  }

  @Test func laterSignInReusesTheClientID() throws {
    let attempt = AuthorizationAttempt(port: 1, issuedClientID: "oaiapp_1")
    let fields = try query(attempt.url(hostID: "h", idTokenHint: "hint", loginHint: "a+b@c.d"))

    #expect(fields["client_id"] == "oaiapp_1")
    #expect(fields["agent_name_hint"] == nil)
    #expect(fields["id_token_hint"] == "hint")
    #expect(fields["login_hint"] == "a+b@c.d")
  }

  @Test func acceptsARegistrationCallback() throws {
    let attempt = AuthorizationAttempt(port: 1, issuedClientID: nil, state: "s")
    let grant = try attempt.grant(from: ["state": "s", "code": "c", "client_id": "oaiapp_9", "iss": OAuth.issuer])

    #expect(grant == AuthorizationGrant(code: "c", clientID: "oaiapp_9"))
  }

  @Test func acceptsALaterCallbackWithoutClientID() throws {
    let attempt = AuthorizationAttempt(port: 1, issuedClientID: "oaiapp_1", state: "s")

    #expect(try attempt.grant(from: ["state": "s", "code": "c"]).clientID == "oaiapp_1")
  }

  @Test(arguments: [
    (nil, ["code": "c", "client_id": "x"], SignInError.untrustedCallback),
    (nil, ["state": "other", "code": "c", "client_id": "x"], .untrustedCallback),
    (nil, ["state": "other", "error": "access_denied"], .untrustedCallback),
    (nil, ["state": "s", "code": "c", "client_id": "x", "iss": "https://evil.example"], .untrustedCallback),
    (nil, ["state": "s", "error": "access_denied"], .declined),
    (nil, ["state": "s", "error": "server_error"], .server(code: "server_error")),
    (nil, ["state": "s", "client_id": "x"], .untrustedCallback),
    (nil, ["state": "s", "code": "", "client_id": "x"], .untrustedCallback),
    (nil, ["state": "s", "code": "c"], .registrationIncomplete),
    (nil, ["state": "s", "code": "c", "client_id": "dynamic_agent_client"], .registrationIncomplete),
    ("oaiapp_1", ["state": "s", "code": "c", "client_id": "oaiapp_2"], .untrustedCallback),
  ] as [(String?, [String: String], SignInError)])
  func rejectsBadCallbacks(clientID: String?, callback: [String: String], error: SignInError) {
    let attempt = AuthorizationAttempt(port: 1, issuedClientID: clientID, state: "s")

    #expect(throws: error) { try attempt.grant(from: callback) }
  }
}

struct CallbackRequestTests {
  @Test func readsTheQuery() {
    let request = "GET /auth/callback?code=a%2Fb&scope=openid+email&state=s%3D&empty= HTTP/1.1\r\nHost: x\r\n\r\n"

    #expect(
      CallbackRequest.parameters(from: request) == [
        "code": "a/b", "scope": "openid email", "state": "s=", "empty": "",
      ])
  }

  @Test(arguments: [
    "", "GET", "POST /auth/callback?code=a HTTP/1.1\r\n\r\n", "GET /favicon.ico HTTP/1.1\r\n\r\n",
    "GET /callback?code=a HTTP/1.1\r\n\r\n", "GET /auth/callback?code=a&code=b HTTP/1.1\r\n\r\n",
  ])
  func ignoresOtherRequests(request: String) {
    #expect(CallbackRequest.parameters(from: request) == nil)
  }

  @Test func countsTheBodyInBytes() throws {
    let text = String(decoding: CallbackRequest.response(status: "200 OK", body: "Готово"), as: UTF8.self)
    let parts = text.components(separatedBy: "\r\n\r\n")

    #expect(parts.count == 2)
    #expect(parts[0].contains("Content-Length: \(parts[1].utf8.count)\r\n"))
  }
}

struct CallbackListenerTests {
  private func get(_ port: UInt16, _ path: String) async throws -> Int {
    let url = try #require(URL(string: "http://127.0.0.1:\(port)\(path)"))
    let (_, response) = try await URLSession(configuration: .ephemeral).data(from: url)

    return (response as? HTTPURLResponse)?.statusCode ?? 0
  }

  @Test(.timeLimit(.minutes(1))) func deliversTheCallbackAfterAStrayRequest() async throws {
    let listener = try CallbackListener()
    let port = try await listener.start()

    #expect(try await get(port, "/favicon.ico") == 404)
    #expect(try await get(port, "/auth/callback?state=s&code=c") == 200)
    #expect(try await listener.callback() == ["state": "s", "code": "c"])
    await listener.stop()
  }

  @Test(.timeLimit(.minutes(1))) func stoppingEndsTheWait() async throws {
    let listener = try CallbackListener()
    _ = try await listener.start()
    let waiting = Task { try await listener.callback() }
    try await Task.sleep(for: .milliseconds(50))
    await listener.stop()

    await #expect(throws: SignInError.cancelled) { try await waiting.value }
    await #expect(throws: SignInError.cancelled) { try await listener.callback() }
  }
}

struct IDTokenTests {
  private let signer: TestSigner

  init() throws { signer = try TestSigner() }

  private func verify(_ token: String) throws(SignInError) -> Identity {
    try IDToken.verify(token, keys: signer.keys, clientID: "oaiapp_1", nonce: "nonce")
  }

  @Test func acceptsAValidToken() throws {
    let expected = Identity(subject: "user-1", email: "name@example.com", name: nil)

    #expect(try verify(try signer.token()) == expected)
    #expect(try verify(try signer.token(audience: ["other", "oaiapp_1"])) == expected)
  }

  @Test func rejectsWrongClaims() throws {
    let tokens = [
      try signer.token(issuer: "https://evil.example"),
      try signer.token(audience: "other"),
      try signer.token(audience: ["other"]),
      try signer.token(nonce: "old"),
      try signer.token(expires: .now.addingTimeInterval(-120)),
      try signer.token(algorithm: "none"),
      try signer.token(kid: "unknown"),
      "", "a.b", "a.b.c",
    ]

    for token in tokens {
      #expect(throws: SignInError.invalidIdentity) { try verify(token) }
    }
  }

  @Test func rejectsAChangedOrForeignSignature() throws {
    let parts = try signer.token().split(separator: ".").map(String.init)
    let other = try signer.token(subject: "someone-else").split(separator: ".").map(String.init)
    let foreign = try TestSigner().token()

    #expect(throws: SignInError.invalidIdentity) { try verify("\(parts[0]).\(other[1]).\(parts[2])") }
    #expect(throws: SignInError.invalidIdentity) { try verify("\(parts[0]).\(parts[1]).") }
    #expect(throws: SignInError.invalidIdentity) { try verify(foreign) }
  }
}
