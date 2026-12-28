import Foundation
import Security

@testable import Mia

/// Answers every request of a test session from a closure.
nonisolated final class StubProtocol: URLProtocol, @unchecked Sendable {
  struct Reply: Sendable {
    var status = 200
    var body = ""
    var data: Data?
    var error: URLError?
    /// Neither an answer nor an error, like a connection that has gone dead.
    var hangs = false
    /// Seconds before the answer.
    var delay = 0.0
  }

  struct Request: Sendable {
    let url: String
    let authorization: String?
    let body: String
    var range: String?
    var usesMobileData = true
  }

  final class Server: @unchecked Sendable {
    private let lock = NSLock()
    private var log: [Request] = []
    private let handler: @Sendable (Request, Int) -> Reply

    init(_ handler: @escaping @Sendable (Request, Int) -> Reply) { self.handler = handler }

    var requests: [Request] { lock.withLock { log } }

    func reply(to request: Request) -> Reply {
      let count = lock.withLock {
        log.append(request)

        return log.count { $0.url == request.url }
      }

      return handler(request, count)
    }
  }

  private static let lock = NSLock()
  nonisolated(unsafe) private static var servers: [String: Server] = [:]

  static func session(for server: Server) -> WebSession { WebSession { urlSession(for: server) } }

  static func urlSession(for server: Server) -> URLSession {
    let id = UUID().uuidString
    lock.withLock { servers[id] = server }
    let configuration = URLSessionConfiguration.ephemeral
    configuration.protocolClasses = [StubProtocol.self]
    configuration.httpAdditionalHeaders = ["X-Stub": id]

    return URLSession(configuration: configuration)
  }

  override static func canInit(with request: URLRequest) -> Bool { true }

  override static func canonicalRequest(for request: URLRequest) -> URLRequest { request }

  override func startLoading() {
    guard
      let id = request.value(forHTTPHeaderField: "X-Stub"), let server = Self.lock.withLock({ Self.servers[id] }),
      let url = request.url
    else { return }

    let reply = server.reply(
      to: Request(
        url: url.absoluteString, authorization: request.value(forHTTPHeaderField: "Authorization"),
        body: String(decoding: Self.body(of: request), as: UTF8.self),
        range: request.value(forHTTPHeaderField: "Range"), usesMobileData: request.allowsExpensiveNetworkAccess))

    if reply.hangs { return }

    if let error = reply.error {
      client?.urlProtocol(self, didFailWithError: error)

      return
    }

    guard let response = HTTPURLResponse(url: url, statusCode: reply.status, httpVersion: nil, headerFields: nil)
    else { return }

    if reply.delay > 0 { Thread.sleep(forTimeInterval: reply.delay) }

    client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
    client?.urlProtocol(self, didLoad: reply.data ?? Data(reply.body.utf8))
    client?.urlProtocolDidFinishLoading(self)
  }

  override func stopLoading() {}

  private static func body(of request: URLRequest) -> Data {
    guard let stream = request.httpBodyStream else { return request.httpBody ?? Data() }

    stream.open()
    defer { stream.close() }

    var data = Data()
    var buffer = [UInt8](repeating: 0, count: 4_096)

    while true {
      let count = stream.read(&buffer, maxLength: buffer.count)

      guard count > 0 else { return data }

      data.append(contentsOf: buffer[..<count])
    }
  }
}

/// Signs ID tokens with a key made for the tests.
nonisolated struct TestSigner: @unchecked Sendable {
  let privateKey: SecKey
  let keys: SigningKeys
  let keysJSON: String

  init(kid: String = "test") throws {
    let attributes = [kSecAttrKeyType: kSecAttrKeyTypeRSA, kSecAttrKeySizeInBits: 2_048] as [CFString: Any]

    guard
      let key = SecKeyCreateRandomKey(attributes as CFDictionary, nil), let open = SecKeyCopyPublicKey(key),
      let der = SecKeyCopyExternalRepresentation(open, nil) as Data?
    else { throw CocoaError(.coderInvalidValue) }

    privateKey = key
    // PKCS #1: SEQUENCE(4) INTEGER(4) 00 <256 bytes> INTEGER 03 01 00 01
    let modulus = der.subdata(in: 9..<265).base64URLEncoded
    keysJSON = #"{"keys":[{"kid":"\#(kid)","kty":"RSA","n":"\#(modulus)","e":"AQAB"}]}"#
    keys = try JSONDecoder().decode(SigningKeys.self, from: Data(keysJSON.utf8))
  }

  func token(
    issuer: String = OAuth.issuer, audience: Any = "oaiapp_1", nonce: String = "nonce", subject: String = "user-1",
    expires: Date = .now.addingTimeInterval(600), algorithm: String = "RS256", kid: String = "test"
  ) throws -> String {
    let header = try JSONSerialization.data(withJSONObject: ["alg": algorithm, "kid": kid])
    let claims = try JSONSerialization.data(withJSONObject: [
      "iss": issuer, "aud": audience, "nonce": nonce, "sub": subject, "exp": expires.timeIntervalSince1970,
      "email": "name@example.com",
    ])
    let signed = "\(header.base64URLEncoded).\(claims.base64URLEncoded)"

    guard
      let signature = SecKeyCreateSignature(
        privateKey, .rsaSignatureMessagePKCS1v15SHA256, Data(signed.utf8) as CFData, nil) as Data?
    else { throw CocoaError(.coderInvalidValue) }

    return "\(signed).\(signature.base64URLEncoded)"
  }
}

extension Registration {
  static func test(access: String = "access-1", refresh: String = "refresh-1", expiresIn: Double = 3_600)
    -> Registration
  {
    Registration(
      clientID: "oaiapp_1", identity: Identity(subject: "user-1", email: "name@example.com", name: nil),
      tokens: .init(
        accessToken: access, refreshToken: refresh, idToken: "id", scopes: [OAuth.planScope],
        expiresAt: .now.addingTimeInterval(expiresIn)))
  }
}

extension MemoryStore {
  convenience init(registration: Registration) throws {
    self.init(["registration": try JSONEncoder().encode(registration)])
  }

  var registration: Registration? {
    load("registration").flatMap { try? JSONDecoder().decode(Registration.self, from: $0) }
  }
}

func emptyDefaults(_ name: String = UUID().uuidString) -> UserDefaults {
  UserDefaults(suiteName: "tests-\(name)") ?? .standard
}

/// A folder that does not exist yet. Its name has a space, like "Application Support" on the phone.
func emptyFolder() -> URL { .temporaryDirectory.appending(path: "tests \(UUID().uuidString)") }

/// Remembers what it was asked to say.
final class StubSpeaker: Speaking {
  private(set) var log: [String] = []
  var isSpeaking = false

  func begin(_ language: ConversationLanguage) { log.append("begin \(language)") }
  func add(_ piece: String) { log.append(piece) }
  func end() { log.append("end") }
  func stop() { log.append("stop") }
  func finish() async {}
}

/// Stands for the model of the phone. Without steps there is none.
actor StubSorter: LocalSorting {
  private let steps: [LocalStep]?
  private(set) var asked: [String] = []

  init(_ steps: [LocalStep]? = nil) { self.steps = steps }

  func prepare() async {}

  func sort(_ text: String, isQuestion: Bool) async -> [LocalStep]? {
    asked.append(text)

    return steps
  }
}
