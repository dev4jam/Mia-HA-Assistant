import Foundation

nonisolated enum HomeError: Error, Equatable {
  case badAddress
  /// Home Assistant did not answer.
  case unreachable
  case badToken
  /// The MCP server integration is not switched on.
  case noServer
  case server(String)
  /// The token could not be put into the Keychain.
  case notSaved
}

/// A minimal MCP client over HTTP: lists tools and calls them.
nonisolated struct MCPClient: Sendable {
  struct Tool: Equatable, Sendable {
    let name: String
    let summary: String
    let parameters: JSONValue
    let isReadOnly: Bool
  }

  let endpoint: URL
  let token: String
  let session: URLSession

  func tools() async throws(HomeError) -> [Tool] {
    let start: JSONValue = [
      "protocolVersion": "2025-06-18", "capabilities": [:], "clientInfo": ["name": "Mia", "version": "1"],
    ]
    let (_, sessionID) = try await send("initialize", start)
    _ = try await post(["jsonrpc": "2.0", "method": "notifications/initialized"], sessionID: sessionID)
    let (result, _) = try await send("tools/list", [:], sessionID: sessionID)

    return (result["tools"]?.array ?? []).compactMap { tool in
      guard let name = tool["name"]?.string else { return nil }

      return Tool(
        name: name, summary: tool["description"]?.string ?? name,
        parameters: tool["inputSchema"] ?? ["type": "object", "properties": [:]],
        isReadOnly: tool["annotations"]?["readOnlyHint"]?.bool ?? false)
    }
  }

  /// Returns the text of the answer, also when the tool reports an error.
  func call(_ name: String, _ arguments: JSONValue) async throws(HomeError) -> String {
    let (result, _) = try await send("tools/call", ["name": .string(name), "arguments": arguments])
    let text = (result["content"]?.array ?? []).compactMap { $0["text"]?.string }.joined(separator: "\n")

    return result["isError"]?.bool == true ? "Error: \(text)" : text
  }

  // MARK: - Private

  private func send(
    _ method: String, _ parameters: JSONValue, sessionID: String? = nil
  ) async throws(HomeError) -> (JSONValue, String?) {
    let (data, newID) = try await post(
      ["jsonrpc": "2.0", "id": 1, "method": .string(method), "params": parameters], sessionID: sessionID)

    guard let answer = Self.message(in: data) else { throw .noServer }

    if let message = answer["error"]?["message"]?.string { throw .server(message) }

    guard let result = answer["result"] else { throw .noServer }

    return (result, newID ?? sessionID)
  }

  private func post(_ body: JSONValue, sessionID: String?) async throws(HomeError) -> (Data, String?) {
    var request = URLRequest(url: endpoint, timeoutInterval: 15)
    request.httpMethod = "POST"
    request.httpBody = try? JSONEncoder().encode(body)
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    request.setValue("application/json, text/event-stream", forHTTPHeaderField: "Accept")
    request.setValue(sessionID, forHTTPHeaderField: "Mcp-Session-Id")

    return try await HomeRequest(session: session, token: token).send(request)
  }

  /// The answer is plain JSON or one event of an event stream.
  static func message(in data: Data) -> JSONValue? {
    if let value = try? JSONDecoder().decode(JSONValue.self, from: data) { return value }

    return String(decoding: data, as: UTF8.self)
      .split(whereSeparator: \.isNewline)
      .filter { $0.hasPrefix("data:") }
      .compactMap { JSONValue(json: String($0.dropFirst(5))) }
      .last { $0["result"] != nil || $0["error"] != nil }
  }
}

/// The address and token of a Home Assistant that has answered.
nonisolated struct HomeConnection: Sendable {
  let base: URL
  let request: HomeRequest
}

/// Sends a request with the token and turns failures into `HomeError`.
nonisolated struct HomeRequest: Sendable {
  let session: URLSession
  let token: String

  private static let patience = Duration.seconds(12)

  func send(_ request: URLRequest) async throws(HomeError) -> (Data, String?) {
    var request = request
    request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
    let data: Data
    let response: URLResponse

    do {
      let ready = request

      guard let answer = try await Deadline.run(Self.patience, { [session] in try await session.data(for: ready) })
      else {
        await session.startAfresh()

        throw HomeError.unreachable
      }

      (data, response) = answer
    } catch { throw .unreachable }

    guard let http = response as? HTTPURLResponse else { throw .unreachable }

    switch http.statusCode {
    case 200..<300: return (data, http.value(forHTTPHeaderField: "Mcp-Session-Id"))
    case 401, 403: throw .badToken
    case 404, 405: throw .noServer
    default: throw .server(String(http.statusCode))
    }
  }
}
