import Foundation

nonisolated struct ChatTurn: Encodable, Equatable, Sendable {
  enum Role: String, Encodable {
    case user
    case assistant
  }

  let role: Role
  let content: String
}

nonisolated struct ModelRequest: Encodable, Equatable, Sendable {
  struct Reasoning: Encodable, Equatable { let effort: Effort }

  let model: String
  let instructions: String
  let input: [ChatTurn]
  let reasoning: Reasoning
  let store = false
  let stream = true

  init(model: String, instructions: String, input: [ChatTurn], effort: Effort) {
    self.model = model
    self.instructions = instructions
    self.input = input
    reasoning = Reasoning(effort: effort)
  }
}

/// Talks to `api.openai.com` with the token of the signed-in ChatGPT account.
struct ResponsesClient {
  let session: URLSession
  let account: Account

  func models() async throws -> [Model] {
    let (bytes, _) = try await send { URLRequest(url: $0.appending(path: "models")) }
    var data = Data()

    for try await byte in bytes { data.append(byte) }

    return try JSONDecoder().decode(ModelCatalog.self, from: data).visible
  }

  /// Streams the answer. Throws unless the server says the answer is complete.
  func answer(_ body: ModelRequest, onText: (String) -> Void) async throws {
    let payload = try JSONEncoder().encode(body)
    let (bytes, _) = try await send { base in
      var request = URLRequest(url: base.appending(path: "responses"), timeoutInterval: 120)
      request.httpMethod = "POST"
      request.httpBody = payload
      request.setValue("application/json", forHTTPHeaderField: "Content-Type")
      request.setValue("text/event-stream", forHTTPHeaderField: "Accept")

      return request
    }

    do {
      for try await line in bytes.lines {
        switch try ResponseStream.event(from: line) {
        case .text(let text): onText(text)
        case .completed: return
        case nil: continue
        }
      }
    } catch let error as URLError where error.code != .cancelled {
      throw BrainError.interrupted
    }

    throw BrainError.interrupted
  }

  // MARK: - Private

  /// Sends a request; a refused token is renewed and tried once more, a busy server gets one more try.
  private func send(
    _ make: (URL) -> URLRequest
  ) async throws -> (URLSession.AsyncBytes, HTTPURLResponse) {
    guard let base = URL(string: OAuth.resource) else { throw BrainError.network }

    var token = try await account.accessToken()
    var hasRenewed = false
    var hasWaited = false

    while true {
      var request = make(base)
      request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
      let bytes: URLSession.AsyncBytes
      let response: URLResponse

      do {
        (bytes, response) = try await session.bytes(for: request)
      } catch let error as URLError where error.code != .cancelled {
        throw BrainError.network
      }

      guard let http = response as? HTTPURLResponse else { throw BrainError.network }

      if http.statusCode == 200 { return (bytes, http) }

      if http.statusCode == 401, !hasRenewed {
        hasRenewed = true
        token = try await account.accessToken(replacing: token)
        continue
      }

      if http.statusCode == 503, !hasWaited {
        hasWaited = true
        try await Task.sleep(for: .seconds(1))
        continue
      }

      var body = Data()

      for try await byte in bytes.prefix(16_384) { body.append(byte) }

      throw BrainError(status: http.statusCode, body: body)
    }
  }
}
