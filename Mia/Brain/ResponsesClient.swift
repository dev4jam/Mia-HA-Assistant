import Foundation

/// What a model is asked, whoever has made the model.
nonisolated struct Question: Sendable {
  let model: Model
  let instructions: Instructions.Parts
  let input: [InputItem]
  let groups: [ToolGroup]
  let hasWebSearch: Bool
  let effort: Effort
  /// Seconds of silence in the middle of an answer after which it counts as cut off.
  var silence: Double = 120
}

nonisolated struct Reply: Equatable, Sendable {
  var calls: [ToolCall] = []
  /// The answer as Claude gave it. Empty for other models.
  var blocks: [JSONValue] = []
  /// The model is not ready and wants to go on.
  var isPaused = false
}

protocol ModelClient {
  /// Streams the text of the answer and returns the tools the model wants to use. Throws unless the answer is complete.
  func answer(_ question: Question, onText: (String) -> Void) async throws -> Reply
}

/// Sends every question to the company of the chosen model.
struct ModelRouter: ModelClient {
  let openAI: any ModelClient
  let claude: any ModelClient

  func answer(_ question: Question, onText: (String) -> Void) async throws -> Reply {
    let client = question.model.provider == .claude ? claude : openAI

    return try await client.answer(question, onText: onText)
  }
}

nonisolated struct ChatTurn: Encodable, Equatable, Sendable {
  enum Role: String, Encodable {
    case user
    case assistant
  }

  let role: Role
  let content: String
}

/// One entry of the conversation as the model gets it.
nonisolated enum InputItem: Encodable, Equatable, Sendable {
  case message(ChatTurn)
  case call(ToolCall)
  case output(id: String, text: String)
  /// A whole answer of a Claude model, which wants its thoughts back while it uses tools. Only for that model.
  case thought(model: String, blocks: [JSONValue])

  var isThought: Bool { if case .thought = self { true } else { false } }

  private enum CodingKeys: String, CodingKey { case type, output, callID = "call_id" }

  func encode(to encoder: Encoder) throws {
    switch self {
    case .message(let turn): try turn.encode(to: encoder)
    case .call(let call):
      try call.encode(to: encoder)
      var container = encoder.container(keyedBy: CodingKeys.self)
      try container.encode("function_call", forKey: .type)
    case .output(let id, let text):
      var container = encoder.container(keyedBy: CodingKeys.self)
      try container.encode("function_call_output", forKey: .type)
      try container.encode(id, forKey: .callID)
      try container.encode(text, forKey: .output)
    case .thought(_, let blocks): try blocks.encode(to: encoder)
    }
  }
}

/// The tools in the form this route of the API accepts: functions inside namespaces.
nonisolated enum RequestTools {
  static func json(_ groups: [ToolGroup], hasWebSearch: Bool) -> [JSONValue] {
    let namespaces: [JSONValue] = groups.map { group in
      [
        "type": "namespace", "name": .string(group.name), "description": .string(group.summary),
        "tools": .array(
          group.tools.map {
            [
              "type": "function", "name": .string($0.name), "description": .string($0.summary),
              "parameters": $0.parameters, "strict": false,
            ]
          }),
      ]
    }

    return namespaces + (hasWebSearch ? [["type": "web_search"]] : [])
  }
}

nonisolated struct ModelRequest: Encodable, Equatable, Sendable {
  struct Reasoning: Encodable, Equatable { let effort: Effort }

  let model: String
  let instructions: String
  let input: [InputItem]
  /// Left out of the request when there are none.
  let tools: [JSONValue]?
  let reasoning: Reasoning
  let store = false
  let stream = true

  init(model: String, instructions: String, input: [InputItem], tools: [JSONValue] = [], effort: Effort) {
    self.model = model
    self.instructions = instructions
    self.input = input.filter { !$0.isThought }
    self.tools = tools.isEmpty ? nil : tools
    reasoning = Reasoning(effort: effort)
  }
}

/// Talks to `api.openai.com` with the token of the signed-in ChatGPT account.
struct ResponsesClient: ModelClient {
  let session: URLSession
  let account: Account
  /// How long the server may take to begin its answer, for every try.
  var patience: [Duration] = [.seconds(4), .seconds(4), .seconds(8)]

  func models() async throws -> [Model] {
    let (bytes, _) = try await send { URLRequest(url: $0.appending(path: "models")) }
    var data = Data()

    for try await byte in bytes { data.append(byte) }

    return try JSONDecoder().decode(ModelCatalog.self, from: data).visible
  }

  func answer(_ question: Question, onText: (String) -> Void) async throws -> Reply {
    let request = ModelRequest(
      model: question.model.slug, instructions: question.instructions.text, input: question.input,
      tools: RequestTools.json(question.groups, hasWebSearch: question.hasWebSearch), effort: question.effort)

    return Reply(calls: try await answer(request, silence: question.silence, onText: onText))
  }

  /// Streams the answer and returns the tools the model wants to use.
  /// Throws unless the server says the answer is complete.
  func answer(_ body: ModelRequest, silence: Double = 120, onText: (String) -> Void) async throws -> [ToolCall] {
    let encoder = JSONEncoder()
    encoder.outputFormatting = .sortedKeys
    let payload = try encoder.encode(body)
    Trace.note("openai", "asking \(body.model), \(body.input.count) items, \(payload.count) bytes")
    var calls: [ToolCall] = []
    let (bytes, _) = try await send { base in
      var request = URLRequest(url: base.appending(path: "responses"), timeoutInterval: silence)
      request.httpMethod = "POST"
      request.httpBody = payload
      request.setValue("application/json", forHTTPHeaderField: "Content-Type")
      request.setValue("text/event-stream", forHTTPHeaderField: "Accept")

      return request
    }

    do {
      for try await line in bytes.lines {
        Trace.event(line)

        switch try ResponseStream.event(from: line) {
        case .text(let text): onText(text)
        case .call(let call): calls.append(call)
        case .completed: return calls
        case nil: continue
        }
      }
    } catch let error as URLError where error.code != .cancelled {
      Trace.note("openai", "answer broke off: \(error)")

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

    var token = try await Steps.measure("token") { try await account.accessToken() }
    var hasRenewed = false
    var hasWaited = false

    while true {
      var request = make(base)
      request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
      let ready = request
      let (bytes, http) = try await Steps.measure("connect") { try await session.open(ready, patience: patience) }

      if http.statusCode == 200 { return (bytes, http) }

      if http.statusCode == 401, !hasRenewed {
        hasRenewed = true
        token = try await Steps.measure("new token") { try await account.accessToken(replacing: token) }
        continue
      }

      if http.statusCode == 503, !hasWaited {
        hasWaited = true
        try await Task.sleep(for: .seconds(1))
        continue
      }

      var body = Data()

      for try await byte in bytes.prefix(16_384) { body.append(byte) }

      Trace.note("openai", "status \(http.statusCode): \(String(decoding: body.prefix(1_000), as: UTF8.self))")

      throw BrainError(status: http.statusCode, body: body)
    }
  }
}
