import CryptoKit
import Foundation

/// Fixed values of the "Sign in with ChatGPT" flow for locally hosted apps.
nonisolated enum OAuth {
  static let issuer = "https://auth.openai.com"
  static let authorizeURL = "https://auth.openai.com/api/accounts/authorize"
  static let tokenURL = "https://auth.openai.com/api/accounts/oauth/token"
  static let revokeURL = "https://auth.openai.com/api/accounts/oauth/revoke"
  static let keysURL = "https://auth.openai.com/.well-known/jwks.json"
  static let resource = "https://api.openai.com/v1"
  static let registrationClientID = "dynamic_agent_client"
  static let agentName = "Mia"
  static let callbackPath = "/auth/callback"
  static let planScope = "chatgpt.tokens.use.direct"
  static let scopes = "openid profile email offline_access resource.invoke \(planScope)"

  /// Encodes everything except the unreserved characters of RFC 3986, which suits both queries and form bodies.
  static func encode(_ fields: [(String, String)]) -> String {
    let allowed = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")

    return fields.map { name, value in
      "\(name)=\(value.addingPercentEncoding(withAllowedCharacters: allowed) ?? "")"
    }
    .joined(separator: "&")
  }

  /// 32 random bytes as base64url.
  static func randomToken() -> String {
    SymmetricKey(size: .bits256).withUnsafeBytes { Data($0) }.base64URLEncoded
  }

  static func codeChallenge(for verifier: String) -> String {
    Data(SHA256.hash(data: Data(verifier.utf8))).base64URLEncoded
  }
}

/// One sign-in attempt: its random values and the address the browser returns to.
nonisolated struct AuthorizationAttempt: Sendable {
  let state: String
  let nonce: String
  let verifier: String
  let redirectURI: String
  /// The client ID issued earlier, or `nil` for the first registration.
  let issuedClientID: String?

  init(
    port: UInt16,
    issuedClientID: String?,
    state: String = OAuth.randomToken(),
    nonce: String = OAuth.randomToken(),
    verifier: String = OAuth.randomToken()
  ) {
    self.state = state
    self.nonce = nonce
    self.verifier = verifier
    self.issuedClientID = issuedClientID
    redirectURI = "http://127.0.0.1:\(port)\(OAuth.callbackPath)"
  }

  func url(hostID: String, idTokenHint: String?, loginHint: String?) -> URL? {
    var fields = [("client_id", issuedClientID ?? OAuth.registrationClientID)]

    if issuedClientID == nil {
      fields.append(("agent_name_hint", OAuth.agentName))
    } else {
      if let idTokenHint { fields.append(("id_token_hint", idTokenHint)) }

      if let loginHint { fields.append(("login_hint", loginHint)) }
    }

    fields += [
      ("ext_agent_host_id", hostID),
      ("response_type", "code"),
      ("redirect_uri", redirectURI),
      ("scope", OAuth.scopes),
      ("resource", OAuth.resource),
      ("state", state),
      ("nonce", nonce),
      ("code_challenge_method", "S256"),
      ("code_challenge", OAuth.codeChallenge(for: verifier)),
    ]

    return URL(string: "\(OAuth.authorizeURL)?\(OAuth.encode(fields))")
  }

  /// Checks what the browser brought back and returns the code with the client ID to exchange it for.
  func grant(from callback: [String: String]) throws(SignInError) -> AuthorizationGrant {
    guard callback["state"] == state else { throw .untrustedCallback }

    if let issuer = callback["iss"], issuer != OAuth.issuer { throw .untrustedCallback }

    if let error = callback["error"] {
      throw error == "access_denied" ? .declined : .server(code: error)
    }

    guard let code = callback["code"], !code.isEmpty else { throw .untrustedCallback }

    let returned = callback["client_id"]

    if let issuedClientID {
      guard returned == nil || returned == issuedClientID else { throw .untrustedCallback }

      return AuthorizationGrant(code: code, clientID: issuedClientID)
    }

    guard let returned, !returned.isEmpty, returned != OAuth.registrationClientID else {
      throw .registrationIncomplete
    }

    return AuthorizationGrant(code: code, clientID: returned)
  }
}

nonisolated struct AuthorizationGrant: Equatable, Sendable {
  let code: String
  let clientID: String
}

nonisolated enum SignInError: Error, Equatable {
  case cancelled
  case declined
  case planUseNotAllowed
  case untrustedCallback
  case registrationIncomplete
  case invalidIdentity
  case differentAccount
  case listenerFailed
  case network
  case server(code: String)
}

nonisolated struct TokenResponse: Decodable, Sendable {
  let accessToken: String
  let refreshToken: String?
  let idToken: String?
  let expiresIn: Double
  let scope: String?

  enum CodingKeys: String, CodingKey {
    case accessToken = "access_token"
    case refreshToken = "refresh_token"
    case idToken = "id_token"
    case expiresIn = "expires_in"
    case scope
  }
}

nonisolated extension Data {
  var base64URLEncoded: String {
    base64EncodedString()
      .replacing("+", with: "-")
      .replacing("/", with: "_")
      .replacing("=", with: "")
  }

  init?(base64URLEncoded text: String) {
    let base64 = text.replacing("-", with: "+").replacing("_", with: "/")
    self.init(base64Encoded: base64 + String(repeating: "=", count: (4 - base64.count % 4) % 4))
  }
}
