import Foundation

/// Everything the app keeps about the signed-in ChatGPT account. Stored in the Keychain as one item, so the
/// access token and the rotating refresh token are always replaced together.
nonisolated struct Registration: Codable, Equatable, Sendable {
  let clientID: String
  let identity: Identity
  /// `nil` after signing out: the registration stays, so the next sign-in reuses the client ID.
  var tokens: Tokens?

  struct Tokens: Codable, Equatable, Sendable {
    var accessToken: String
    var refreshToken: String
    var idToken: String
    var scopes: [String]
    var expiresAt: Date

    /// Renewed five minutes early, so a long answer does not outlive its token.
    func needsRefresh(at now: Date, early: TimeInterval = 300) -> Bool { expiresAt.timeIntervalSince(now) < early }
  }
}

nonisolated protocol SecretStore: Sendable {
  func load(_ name: String) throws -> Data?
  func save(_ data: Data, as name: String) throws
}

nonisolated struct KeychainStore: SecretStore {
  struct Failure: Error { let status: OSStatus }

  let service: String

  func load(_ name: String) throws -> Data? {
    var query = base(name)
    query[kSecReturnData] = true
    var item: CFTypeRef?
    let status = SecItemCopyMatching(query as CFDictionary, &item)

    if status == errSecItemNotFound { return nil }

    guard status == errSecSuccess else { throw Failure(status: status) }

    return item as? Data
  }

  func save(_ data: Data, as name: String) throws {
    let values: [CFString: Any] = [
      kSecValueData: data,
      kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
    ]
    var status = SecItemUpdate(base(name) as CFDictionary, values as CFDictionary)

    if status == errSecItemNotFound {
      status = SecItemAdd(base(name).merging(values) { $1 } as CFDictionary, nil)
    }

    guard status == errSecSuccess else { throw Failure(status: status) }
  }

  private func base(_ name: String) -> [CFString: Any] {
    [kSecClass: kSecClassGenericPassword, kSecAttrService: service, kSecAttrAccount: name]
  }
}
