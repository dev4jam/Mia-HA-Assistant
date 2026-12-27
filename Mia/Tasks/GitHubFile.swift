import Foundation

/// One text file in a GitHub repository.
/// Source: docs.github.com/en/rest/repos/contents
nonisolated struct GitHubFile: Sendable {
  let repository: String
  let path: String
  let token: String
  private let url: URL
  private let session: URLSession

  /// Takes "owner/name" or the address of the page of the repository.
  init?(repository: String, path: String, token: String, session: URLSession) {
    var name = repository.trimmingCharacters(in: .whitespacesAndNewlines)
    name = name.replacing(/^(https?:\/\/)?(www\.)?github\.com\//, with: "")

    if name.hasSuffix("/") { name.removeLast() }

    if name.hasSuffix(".git") { name.removeLast(4) }

    let path = path.trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: "/")))
    let token = token.trimmingCharacters(in: .whitespacesAndNewlines)

    guard name.wholeMatch(of: /[\w.-]+\/[\w.-]+/) != nil, !path.isEmpty, !path.contains(".."), !token.isEmpty,
      let base = URL(string: "https://api.github.com/repos/\(name)/contents")
    else { return nil }

    self.repository = name
    self.path = path
    self.token = token
    self.session = session
    url = base.appending(path: path)
  }

  // MARK: - Interface

  /// The text and its version, which is needed to write.
  func read() async throws(TaskError) -> (text: String, version: String) {
    let (json, status) = try await send("GET", nil)

    guard status == 200 else { throw Self.error(status) }

    guard let version = json["sha"]?.string, let content = json["content"]?.string,
      let data = Data(base64Encoded: content, options: .ignoreUnknownCharacters),
      let text = String(data: data, encoding: .utf8)
    else { throw .notFound }

    return (text, version)
  }

  /// `false` when the file has changed since `version`.
  func write(_ text: String, over version: String, message: String) async throws(TaskError) -> Bool {
    let body: JSONValue = [
      "message": .string(message), "content": .string(Data(text.utf8).base64EncodedString()), "sha": .string(version),
    ]
    let (_, status) = try await send("PUT", body)

    if status == 409 { return false }

    guard status == 200 || status == 201 else { throw Self.error(status) }

    return true
  }

  // MARK: - Private

  private func send(_ method: String, _ body: JSONValue?) async throws(TaskError) -> (JSONValue, Int) {
    var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
    request.httpMethod = method
    request.httpBody = body.flatMap { try? JSONEncoder().encode($0) }
    request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
    request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
    request.setValue("2022-11-28", forHTTPHeaderField: "X-GitHub-Api-Version")

    do {
      let (data, response) = try await session.data(for: request)

      return (
        JSONValue(json: String(decoding: data, as: UTF8.self)) ?? .null, (response as? HTTPURLResponse)?.statusCode ?? 0
      )
    } catch {
      throw .unreachable
    }
  }

  /// GitHub answers 404 also when the token may not see a private repository.
  private static func error(_ status: Int) -> TaskError {
    switch status {
    case 401, 403: .badToken
    case 404: .notFound
    default: .server(status)
    }
  }
}
