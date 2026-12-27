import Foundation
import Security

/// The verified identity from an ID token.
nonisolated struct Identity: Codable, Equatable, Sendable {
  let subject: String
  let email: String?
  let name: String?
}

nonisolated struct SigningKeys: Decodable, Sendable {
  let keys: [Key]

  struct Key: Decodable, Sendable {
    let kid: String
    let kty: String
    let n: String?
    let e: String?
  }
}

/// Checks an RS256 ID token against OpenAI's published keys.
nonisolated enum IDToken {
  private struct Header: Decodable {
    let alg: String
    let kid: String?
  }

  private struct Claims: Decodable {
    let iss: String
    let sub: String
    let aud: Audience
    let exp: Double
    let nonce: String?
    let email: String?
    let name: String?
  }

  private enum Audience: Decodable {
    case one(String)
    case many([String])

    init(from decoder: Decoder) throws {
      let container = try decoder.singleValueContainer()

      if let value = try? container.decode(String.self) {
        self = .one(value)
      } else {
        self = .many(try container.decode([String].self))
      }
    }

    func contains(_ clientID: String) -> Bool {
      switch self {
      case .one(let value): value == clientID
      case .many(let values): values.contains(clientID)
      }
    }
  }

  static func verify(
    _ token: String,
    keys: SigningKeys,
    clientID: String,
    nonce: String,
    now: Date = .now
  ) throws(SignInError) -> Identity {
    let parts = token.split(separator: ".", omittingEmptySubsequences: false).map(String.init)

    guard
      parts.count == 3,
      let headerData = Data(base64URLEncoded: parts[0]),
      let claimsData = Data(base64URLEncoded: parts[1]),
      let signature = Data(base64URLEncoded: parts[2]),
      let header = try? JSONDecoder().decode(Header.self, from: headerData),
      let claims = try? JSONDecoder().decode(Claims.self, from: claimsData),
      header.alg == "RS256",
      let key = keys.keys.first(where: { $0.kid == header.kid && $0.kty == "RSA" }),
      let publicKey = publicKey(key)
    else { throw .invalidIdentity }

    let signed = Data("\(parts[0]).\(parts[1])".utf8)

    guard
      SecKeyVerifySignature(
        publicKey, .rsaSignatureMessagePKCS1v15SHA256, signed as CFData, signature as CFData, nil),
      claims.iss == OAuth.issuer,
      claims.aud.contains(clientID),
      claims.exp + 60 > now.timeIntervalSince1970,
      claims.nonce == nonce
    else { throw .invalidIdentity }

    return Identity(subject: claims.sub, email: claims.email, name: claims.name)
  }

  /// Builds an RSA public key from the modulus and the exponent (PKCS #1).
  private static func publicKey(_ key: SigningKeys.Key) -> SecKey? {
    guard
      let modulus = key.n.flatMap(Data.init(base64URLEncoded:)),
      let exponent = key.e.flatMap(Data.init(base64URLEncoded:))
    else { return nil }

    let der = element(0x30, integer(modulus) + integer(exponent))
    let attributes = [kSecAttrKeyType: kSecAttrKeyTypeRSA, kSecAttrKeyClass: kSecAttrKeyClassPublic]

    return SecKeyCreateWithData(der as CFData, attributes as CFDictionary, nil)
  }

  private static func integer(_ value: Data) -> Data {
    let needsZero = (value.first ?? 0) >= 0x80

    return element(0x02, (needsZero ? Data([0]) : Data()) + value)
  }

  private static func element(_ tag: UInt8, _ content: Data) -> Data {
    var length = Data()

    if content.count < 0x80 {
      length.append(UInt8(content.count))
    } else {
      let bytes = withUnsafeBytes(of: UInt32(content.count).bigEndian) { Data($0.drop { $0 == 0 }) }
      length.append(0x80 | UInt8(bytes.count))
      length.append(bytes)
    }

    return Data([tag]) + length + content
  }
}
