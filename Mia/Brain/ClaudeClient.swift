import Foundation

/// Talks to the Messages API of Anthropic with the owner's own key.
struct ClaudeClient: ModelClient {
  nonisolated static let base = "https://api.anthropic.com/v1"
  private static let version = "2026-10-21"
  /// Longer waits are not worth it in a conversation.
  private static let longestWait = 5.0

  let session: URLSession
  let key: () -> String?

  /// The answer to a list of all models, which also shows whether a key works. It costs nothing.
  func models(_ key: String) async throws -> Data {
    guard let url = URL(string: Self.base + "/models?limit=1000") else { throw BrainError.network }

    var data = Data()

    for try await byte in try await send(URLRequest(url: url, timeoutInterval: 20), key) { data.append(byte) }

    return data
  }

  func answer(_ question: Question, onText: (String) -> Void) async throws -> Reply {
    guard let key = key() else { throw BrainError.badKey }

    guard let url = URL(string: Self.base + "/messages") else { throw BrainError.network }

    let encoder = JSONEncoder()
    encoder.outputFormatting = .sortedKeys
    var request = URLRequest(url: url, timeoutInterval: 120)
    request.httpMethod = "POST"
    request.httpBody = try encoder.encode(ClaudeRequest.json(question))
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    let bytes = try await send(request, key)
    var stream = ClaudeStream()

    do {
      for try await line in bytes.lines {
        switch try stream.read(line) {
        case .text(let text): onText(text)
        case .completed: return try stream.reply(groups: question.groups)
        case nil: continue
        }
      }
    } catch let error as URLError where error.code != .cancelled {
      throw BrainError.interrupted
    }

    throw BrainError.interrupted
  }

  // MARK: - Private

  /// A busy server gets one more try.
  private func send(_ request: URLRequest, _ key: String) async throws -> URLSession.AsyncBytes {
    var request = request
    request.setValue(key, forHTTPHeaderField: "x-api-key")
    request.setValue(Self.version, forHTTPHeaderField: "anthropic-version")
    var hasWaited = false

    while true {
      let bytes: URLSession.AsyncBytes
      let response: URLResponse

      do {
        (bytes, response) = try await session.bytes(for: request)
      } catch let error as URLError where error.code != .cancelled {
        throw BrainError.network
      }

      guard let http = response as? HTTPURLResponse else { throw BrainError.network }

      if http.statusCode == 200 { return bytes }

      let wait = http.value(forHTTPHeaderField: "retry-after").flatMap(Double.init) ?? 1

      if [429, 500, 503, 529].contains(http.statusCode), !hasWaited, wait <= Self.longestWait {
        hasWaited = true
        try await Task.sleep(for: .seconds(wait))
        continue
      }

      var body = Data()

      for try await byte in bytes.prefix(16_384) { body.append(byte) }

      throw ClaudeFailure.error(status: http.statusCode, body: JSONValue(json: String(decoding: body, as: UTF8.self)))
    }
  }
}

nonisolated enum ClaudeFailure {
  /// The same shape comes with a status and, later, inside the stream.
  static func error(status: Int, body: JSONValue?) -> BrainError {
    let type = body?["error"]?["type"]?.string
    let message = body?["error"]?["message"]?.string

    switch type {
    case "authentication_error": return .badKey
    case "billing_error": return .noCredit
    case "rate_limit_error": return .tooManyRequests
    case "overloaded_error": return .unavailable
    default:
      if message?.lowercased().contains("credit balance") == true { return .noCredit }

      return .api(status: status, code: type, message: message)
    }
  }
}

/// The body of a request to the Messages API.
nonisolated enum ClaudeRequest {
  /// Thinking counts too.
  private static let maxTokens = 16_000

  /// Everything Claude writes is spoken at once, also what comes before a tool.
  private static let rule =
    "Write nothing before or between tool calls. Call the tools at once, all that you can together."

  static func json(_ question: Question) -> JSONValue {
    var body: JSONValue = [
      "model": .string(question.model.slug), "max_tokens": .number(Double(maxTokens)), "stream": true,
      // The first part also stands for the tools. Kept ready by Anthropic for five minutes, which is cheaper and faster.
      "system": [
        [
          "type": "text", "text": .string(question.instructions.lasting + "\n\n" + rule),
          "cache_control": ["type": "ephemeral"],
        ],
        ["type": "text", "text": .string(question.instructions.current)],
      ],
      "messages": .array(messages(question.input, model: question.model.slug)),
    ]
    let tools = tools(question)

    if !tools.isEmpty { body = body.setting("tools", to: .array(tools)) }

    if question.model.hasEffort {
      body = body.setting("thinking", to: ["type": "adaptive"])
        .setting("output_config", to: ["effort": .string(question.effort.rawValue)])
    }

    return body
  }

  private static func tools(_ question: Question) -> [JSONValue] {
    let own: [JSONValue] = question.groups.flatMap(\.tools).map {
      ["name": .string($0.name), "description": .string($0.summary), "input_schema": $0.parameters]
    }

    return own
      + (question.hasWebSearch ? [["type": "web_search_20250305", "name": "web_search", "max_uses": 3]] : [])
  }

  /// Claude wants turns: what the assistant wrote and called, then all results in one message of the user.
  static func messages(_ input: [InputItem], model: String) -> [JSONValue] {
    var turns: [(role: String, blocks: [JSONValue])] = []
    var known: Set<String> = []

    func add(_ role: String, _ blocks: [JSONValue]) {
      if turns.last?.role == role { turns[turns.count - 1].blocks += blocks } else { turns.append((role, blocks)) }
    }

    for item in input {
      switch item {
      case .message(let turn): add(turn.role.rawValue, [["type": "text", "text": .string(turn.content)]])
      case .thought(let author, let blocks):
        guard author == model else { continue }

        known.formUnion(blocks.compactMap { $0["type"] == "tool_use" ? $0["id"]?.string : nil })
        add("assistant", blocks)
      case .call(let call):
        guard !known.contains(call.id) else { continue }

        add(
          "assistant",
          [
            [
              "type": "tool_use", "id": .string(call.id), "name": .string(call.name),
              "input": ClaudeStream.input(call.arguments),
            ]
          ])
      case .output(let id, let text):
        let result: JSONValue = ["type": "tool_result", "tool_use_id": .string(id), "content": .string(text)]
        add("user", [text.hasPrefix("Error") ? result.setting("is_error", to: true) : result])
      }
    }

    return turns.map { ["role": .string($0.role), "content": .array($0.blocks)] }
  }
}

/// Puts the answer together from the event stream of the Messages API, one line at a time.
nonisolated struct ClaudeStream {
  enum Event: Equatable { case text(String), completed }

  private var blocks: [Int: JSONValue] = [:]
  private var inputs: [Int: String] = [:]
  private var reason: String?

  /// Returns `nil` for lines and events the app has no use for.
  mutating func read(_ line: String) throws(BrainError) -> Event? {
    guard line.hasPrefix("data:"), let event = JSONValue(json: String(line.dropFirst(5))) else { return nil }

    let index = event["index"]?.number.map { Int($0) } ?? 0

    switch event["type"]?.string {
    case "content_block_start":
      blocks[index] = event["content_block"]

      // Usually empty.
      guard event["content_block"]?["type"] == "text", let text = event["content_block"]?["text"]?.string, !text.isEmpty
      else { return nil }

      return .text(text)
    case "content_block_delta":
      guard let delta = event["delta"] else { return nil }

      return add(delta, to: index)
    case "message_delta":
      reason = event["delta"]?["stop_reason"]?.string ?? reason

      return nil
    case "message_stop": return .completed
    case "error": throw ClaudeFailure.error(status: 200, body: event)
    default: return nil
    }
  }

  /// Call it after `.completed`.
  func reply(groups: [ToolGroup]) throws(BrainError) -> Reply {
    let content = blocks.keys.sorted().compactMap { index in
      inputs[index].map { blocks[index]?.setting("input", to: Self.input($0)) } ?? blocks[index]
    }

    switch reason {
    case "end_turn", "stop_sequence": return Reply(blocks: content)
    case "pause_turn": return Reply(blocks: content, isPaused: true)
    case "refusal": throw .refused
    case "tool_use":
      let calls = blocks.keys.sorted().compactMap { index -> ToolCall? in
        guard let block = blocks[index], block["type"] == "tool_use", let id = block["id"]?.string,
          let name = block["name"]?.string
        else { return nil }

        let group = groups.first { $0.tools.contains { $0.name == name } }

        return ToolCall(id: id, group: group?.name, name: name, arguments: inputs[index] ?? "{}")
      }

      return Reply(calls: calls, blocks: content)
    default: throw .interrupted
    }
  }

  /// No text at all means no arguments.
  static func input(_ json: String) -> JSONValue {
    if let value = JSONValue(json: json), case .object = value { return value }

    return [:]
  }

  // MARK: - Private

  private mutating func add(_ delta: JSONValue, to index: Int) -> Event? {
    func append(_ key: String) -> String {
      let piece = delta[key]?.string ?? ""
      blocks[index] = blocks[index]?.setting(key, to: .string((blocks[index]?[key]?.string ?? "") + piece))

      return piece
    }

    switch delta["type"]?.string {
    case "text_delta": return .text(append("text"))
    case "thinking_delta": _ = append("thinking")
    case "signature_delta": _ = append("signature")
    case "input_json_delta": inputs[index, default: ""] += delta["partial_json"]?.string ?? ""
    case "citations_delta":
      guard let citation = delta["citation"] else { return nil }

      let known = blocks[index]?["citations"]?.array ?? []
      blocks[index] = blocks[index]?.setting("citations", to: .array(known + [citation]))
    default: break
    }

    return nil
  }
}
