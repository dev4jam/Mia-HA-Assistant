import Foundation

/// Calls to OpenAI's sign-in server.
nonisolated struct AuthServer: Sendable {
  let session: URLSession

  func exchange(_ grant: AuthorizationGrant, attempt: AuthorizationAttempt) async throws(SignInError) -> TokenResponse {
    try await token([
      ("grant_type", "authorization_code"),
      ("client_id", grant.clientID),
      ("code", grant.code),
      ("code_verifier", attempt.verifier),
      ("redirect_uri", attempt.redirectURI),
      ("resource", OAuth.resource),
    ])
  }

  func refresh(_ refreshToken: String, clientID: String) async throws(SignInError) -> TokenResponse {
    try await token([
      ("grant_type", "refresh_token"),
      ("client_id", clientID),
      ("refresh_token", refreshToken),
      ("resource", OAuth.resource),
    ])
  }

  /// Returns whether the server confirmed the sign-out.
  func revoke(_ refreshToken: String, clientID: String) async -> Bool {
    let fields = [("token", refreshToken), ("token_type_hint", "refresh_token"), ("client_id", clientID)]

    guard let request = Self.form(OAuth.revokeURL, fields), let (_, response) = try? await session.data(for: request)
    else { return false }

    return (response as? HTTPURLResponse)?.statusCode == 200
  }

  func signingKeys() async throws(SignInError) -> SigningKeys {
    guard let url = URL(string: OAuth.keysURL) else { throw .network }

    do {
      return try JSONDecoder().decode(SigningKeys.self, from: await session.data(from: url).0)
    } catch {
      throw .network
    }
  }

  // MARK: - Private

  private static let patience = Duration.seconds(22)

  private func token(_ fields: [(String, String)]) async throws(SignInError) -> TokenResponse {
    guard let request = Self.form(OAuth.tokenURL, fields) else { throw .network }

    let data: Data
    let response: URLResponse

    do {
      guard let answer = try await Deadline.run(Self.patience, { [session] in try await session.data(for: request) })
      else {
        await session.startAfresh()

        throw SignInError.network
      }

      (data, response) = answer
    } catch {
      throw .network
    }

    let status = (response as? HTTPURLResponse)?.statusCode ?? 0

    guard status == 200 else {
      throw status >= 500 ? .network : .server(code: Self.errorCode(in: data) ?? "http_\(status)")
    }

    do {
      return try JSONDecoder().decode(TokenResponse.self, from: data)
    } catch {
      throw .server(code: "unreadable_token_response")
    }
  }

  private static func form(_ address: String, _ fields: [(String, String)]) -> URLRequest? {
    guard let url = URL(string: address) else { return nil }

    var request = URLRequest(url: url, timeoutInterval: 20)
    request.httpMethod = "POST"
    request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
    request.httpBody = Data(OAuth.encode(fields).utf8)

    return request
  }

  /// The server answers either `{"error": "code"}` or `{"error": {"code": "…"}}`.
  static func errorCode(in data: Data) -> String? {
    guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }

    if let code = root["error"] as? String { return code }

    return (root["error"] as? [String: Any])?["code"] as? String
  }
}
