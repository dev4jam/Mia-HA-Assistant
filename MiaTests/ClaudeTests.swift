import Foundation
import Testing

@testable import Mia

private nonisolated func sse(_ events: String...) -> String { events.map { "event: x\ndata: \($0)\n\n" }.joined() }

private nonisolated let haiku = Model(
  slug: "claude-haiku-5-5", displayName: "Claude Haiku 5.5", visibility: nil, provider: .claude)

private nonisolated let list = """
  {"data":[
  {"id":"claude-opus-5-6","display_name":"Claude Opus 5.6","line":"opus",
   "capabilities":{"effort":{"supported":true},"thinking":{"types":{"adaptive":{"supported":true}}}}},
  {"id":"claude-opus-5-5","display_name":"Claude Opus 5.5","line":"opus","capabilities":null},
  {"id":"claude-haiku-4-5","display_name":"Claude Haiku 4.5","line":"haiku","capabilities":null}],"has_more":false}
  """

struct ClaudeStreamTests {
  private static let start = #"{"type":"message_start","message":{"content":[]}}"#
  private static let stop = #"{"type":"message_stop"}"#

  private static func end(_ reason: String) -> String {
    #"{"type":"message_delta","delta":{"stop_reason":"\#(reason)"},"usage":{}}"#
  }

  private func read(_ events: String...) throws -> (text: String, reply: Reply) {
    var stream = ClaudeStream()
    var text = ""

    for event in [Self.start] + events + [Self.stop] {
      if case .text(let piece) = try stream.read("data: \(event)") { text += piece }
    }

    return (text, try stream.reply(groups: []))
  }

  @Test func readsText() throws {
    let result = try read(
      #"{"type":"content_block_start","index":0,"content_block":{"type":"text","text":""}}"#, #"{"type":"ping"}"#,
      #"{"type":"content_block_delta","index":0,"delta":{"type":"text_delta","text":"При"}}"#,
      #"{"type":"content_block_delta","index":0,"delta":{"type":"text_delta","text":"вет"}}"#,
      #"{"type":"content_block_stop","index":0}"#, Self.end("end_turn"))

    #expect(result.text == "Привет")
    #expect(result.reply == Reply(blocks: [["type": "text", "text": "Привет"]]))
  }

  /// The thoughts have to go back exactly as they came.
  @Test func keepsThoughtsAndPutsCallsTogether() throws {
    let reply = try read(
      #"{"type":"content_block_start","index":0,"content_block":{"type":"thinking","thinking":"","signature":""}}"#,
      #"{"type":"content_block_delta","index":0,"delta":{"type":"thinking_delta","thinking":""}}"#,
      #"{"type":"content_block_delta","index":0,"delta":{"type":"signature_delta","signature":"Eq/B=="}}"#,
      #"{"type":"content_block_start","index":1,"content_block":{"type":"tool_use","id":"t1","name":"lamp","input":{}}}"#,
      #"{"type":"content_block_delta","index":1,"delta":{"type":"input_json_delta","partial_json":""}}"#,
      #"{"type":"content_block_delta","index":1,"delta":{"type":"input_json_delta","partial_json":"{\"a\":"}}"#,
      #"{"type":"content_block_delta","index":1,"delta":{"type":"input_json_delta","partial_json":"1}"}}"#,
      #"{"type":"content_block_start","index":2,"content_block":{"type":"tool_use","id":"t2","name":"all","input":{}}}"#,
      Self.end("tool_use")
    ).reply

    #expect(
      reply.calls == [
        ToolCall(id: "t1", group: nil, name: "lamp", arguments: #"{"a":1}"#),
        ToolCall(id: "t2", group: nil, name: "all", arguments: "{}"),
      ])
    #expect(
      reply.blocks == [
        ["type": "thinking", "thinking": "", "signature": "Eq/B=="],
        ["type": "tool_use", "id": "t1", "name": "lamp", "input": ["a": 1]],
        ["type": "tool_use", "id": "t2", "name": "all", "input": [:]],
      ])
  }

  @Test func knowsHowAnAnswerEnds() throws {
    #expect(try read(Self.end("pause_turn")).reply.isPaused)
    #expect(throws: BrainError.refused) { try read(Self.end("refusal")) }

    for reason in ["max_tokens", "schema_enforcement_failed", "model_context_window_exceeded"] {
      #expect(throws: BrainError.interrupted) { try read(Self.end(reason)) }
    }

    #expect(throws: BrainError.unavailable) {
      try read(#"{"type":"error","error":{"type":"overloaded_error","message":"Overloaded"}}"#)
    }
  }

  @Test(arguments: [
    (401, #"{"error":{"type":"authentication_error","message":"invalid x-api-key"}}"#, BrainError.badKey),
    (402, #"{"error":{"type":"billing_error"}}"#, .noCredit),
    (400, #"{"error":{"type":"invalid_request_error","message":"Your credit balance is too low"}}"#, .noCredit),
    (429, #"{"error":{"type":"rate_limit_error"}}"#, .tooManyRequests),
    (529, #"{"error":{"type":"overloaded_error"}}"#, .unavailable),
    (
      400, #"{"error":{"type":"invalid_request_error","message":"x"}}"#,
      .api(status: 400, code: "invalid_request_error", message: "x")
    ),
    (502, "<html>", .api(status: 502, code: nil, message: nil)),
  ])
  func mapsFailures(status: Int, body: String, expected: BrainError) {
    #expect(ClaudeFailure.error(status: status, body: JSONValue(json: body)) == expected)
  }
}

struct ClaudeRequestTests {
  private struct Lamp: MiaTool {
    let name = "lamp"
    let summary = "Switches a lamp"
    let parameters: JSONValue = ["type": "object"]
    func risk(of input: JSONValue) -> ToolRisk { .act }
    func run(_ input: JSONValue) async throws -> String { "" }
  }

  private func question(_ model: Model, search: Bool = false) -> Question {
    Question(
      model: model, instructions: .init(lasting: "Soul", current: "NOW"),
      input: [.message(ChatTurn(role: .user, content: "привет"))],
      groups: [ToolGroup(name: "home", summary: "H", tools: [Lamp()])], hasWebSearch: search, effort: .low)
  }

  @Test func hasTheFieldsOfTheMessagesAPI() throws {
    let body = ClaudeRequest.json(question(haiku, search: true))

    #expect(body["model"] == "claude-haiku-5-5" && body["stream"] == true && body["temperature"] == nil)
    #expect(body["thinking"] == ["type": "adaptive"] && body["output_config"] == ["effort": "low"])
    #expect(body["system"]?.array?.first?["cache_control"] == ["type": "ephemeral"])
    #expect(body["system"]?.array?.last == ["type": "text", "text": "NOW"])
    #expect(
      body["tools"]?.array?.first
        == ["name": "lamp", "description": "Switches a lamp", "input_schema": ["type": "object"]])
    #expect(body["tools"]?.array?.last?["name"] == "web_search")
    #expect(body["messages"] == [["role": "user", "content": [["type": "text", "text": "привет"]]]])
  }

  @Test func olderModelsAreNotToldHowMuchToThink() {
    let old = Model(slug: "old", displayName: "Old", visibility: nil, provider: .claude, hasEffort: false)
    let body = ClaudeRequest.json(question(old))

    #expect(body["thinking"] == nil && body["output_config"] == nil)
  }

  private static let call = ToolCall(id: "t1", group: "home", name: "lamp", arguments: "{}")
  private static let use: JSONValue = ["type": "tool_use", "id": "t1", "name": "lamp", "input": [:]]
  private static let thought: JSONValue = ["type": "thinking", "thinking": "", "signature": "S"]

  @Test func resultsOfOneAnswerAreOneMessage() {
    let messages = ClaudeRequest.messages(
      [
        .message(ChatTurn(role: .user, content: "a")),
        .thought(model: "m", blocks: [Self.thought, Self.use, ["x": 1]]),
        .call(Self.call), .output(id: "t1", text: "ok"), .output(id: "t2", text: "Error: no"),
      ], model: "m")

    #expect(messages.count == 3)
    #expect(messages[1] == ["role": "assistant", "content": [Self.thought, Self.use, ["x": 1]]])
    #expect(messages[2]["content"]?.array?.count == 2)
    #expect(messages[2]["content"]?.array?.last?["is_error"] == true)
  }

  @Test func thoughtsOfAnotherModelAreLeftOut() throws {
    let input: [InputItem] = [
      .thought(model: "other", blocks: [Self.thought, Self.use]), .call(Self.call), .output(id: "t1", text: "ok"),
    ]
    #expect(ClaudeRequest.messages(input, model: "m").first == ["role": "assistant", "content": [Self.use]])

    let request = ModelRequest(model: "gpt", instructions: "", input: input, effort: .low)
    #expect(request.input.count == 2)
  }
}

struct ClaudeAccountTests {
  @Test func takesTheNewestModelOfEveryLine() {
    let models = ClaudeCatalog.models(Data(list.utf8))

    #expect(models.map(\.slug) == ["claude-opus-5-6", "claude-haiku-4-5"])
    #expect(models.map(\.hasEffort) == [true, false])
    #expect(models.allSatisfy { $0.provider == .claude })
  }

  @Test func keepsOnlyAKeyThatWorks() async throws {
    let store = MemoryStore()
    let name = UUID().uuidString
    let server = StubProtocol.Server { _, count in
      count == 1 ? .init(status: 401, body: #"{"error":{"type":"authentication_error"}}"#) : .init(body: list)
    }
    let account = ClaudeAccount(
      store: store, defaults: emptyDefaults(name), session: StubProtocol.session(for: server))

    await account.connect("wrong")
    #expect(account.state == .failed(.badKey) && account.key == nil && account.models.isEmpty)

    await account.connect(" right\n")
    #expect(account.state == .ready && account.key == "right" && account.models.count == 2)

    // After a restart without a network the models are still there.
    let offline = StubProtocol.session(for: .init { _, _ in .init(error: URLError(.notConnectedToInternet)) })
    let reopened = ClaudeAccount(store: store, defaults: emptyDefaults(name), session: offline)
    await reopened.refresh()
    #expect(reopened.models.count == 2 && reopened.state == .failed(.network))

    reopened.disconnect()
    #expect(reopened.key == nil && reopened.models.isEmpty && reopened.state == .notSet)
    #expect(ClaudeAccount(store: store, defaults: emptyDefaults(name), session: offline).models.isEmpty)
  }
}

struct ClaudeConversationTests {
  private nonisolated static func use(_ name: String, _ input: String) -> String {
    let quoted = input.replacing("\"", with: "\\\"")

    return sse(
      #"{"type":"content_block_start","index":0,"content_block":{"type":"thinking","thinking":"","signature":"S1"}}"#,
      #"{"type":"content_block_start","index":1,"content_block":{"type":"tool_use","id":"t1","name":"\#(name)","input":{}}}"#,
      #"{"type":"content_block_delta","index":1,"delta":{"type":"input_json_delta","partial_json":"\#(quoted)"}}"#,
      #"{"type":"message_delta","delta":{"stop_reason":"tool_use"}}"#, #"{"type":"message_stop"}"#)
  }

  private nonisolated static func say(_ text: String) -> String {
    sse(
      #"{"type":"content_block_start","index":0,"content_block":{"type":"text","text":""}}"#,
      #"{"type":"content_block_delta","index":0,"delta":{"type":"text_delta","text":"\#(text)"}}"#,
      #"{"type":"message_delta","delta":{"stop_reason":"end_turn"}}"#, #"{"type":"message_stop"}"#)
  }

  private func app(_ server: StubProtocol.Server) throws -> AppModel {
    let store = try MemoryStore(registration: .test())
    store.save(Data("key".utf8), as: "claudeKey")
    let model = AppModel(
      store: store, defaults: emptyDefaults(), session: StubProtocol.session(for: server),
      persona: Persona(folder: emptyFolder()), voiceFolder: emptyFolder(), container: Database.open(isStored: false),
      sorter: StubSorter())
    model.settings.speaksTypedAnswers = false
    model.settings.setModel(haiku.slug, for: .fast)

    return model
  }

  @Test func runsAToolWithTheSameFrameAndTheThoughts() async throws {
    let server = StubProtocol.Server { _, count in
      .init(body: count == 1 ? Self.use("remember", #"{"fact":"Tom is a cat"}"#) : Self.say("Запомнила."))
    }
    let app = try app(server)
    app.conversation.send("a", to: .fast, models: [haiku])
    await app.conversation.finish()

    #expect(app.conversation.messages.last?.text == "Запомнила.")
    #expect(app.persona.text(.memory) == "- Tom is a cat\n")
    #expect(server.requests.count == 2 && server.requests.allSatisfy { $0.url == ClaudeClient.base + "/messages" })
    #expect(server.requests.allSatisfy { $0.authorization == nil })

    let bodies = server.requests.map { JSONValue(json: $0.body) }
    // Claude refuses its thoughts when anything before them has changed, the memory and the time too.
    #expect(bodies[0]?["system"] == bodies[1]?["system"] && bodies[0]?["tools"] == bodies[1]?["tools"])
    #expect(bodies[1]?["messages"]?.array?[1]["content"]?.array?.first?["signature"] == "S1")
  }

  @Test func handsOverToAnExpertOfAnotherCompany() async throws {
    let astra = Model(slug: "gpt-6.3-astra", displayName: "Astra", visibility: "list")
    let server = StubProtocol.Server { request, _ in
      request.url.hasPrefix(ClaudeClient.base)
        ? .init(body: Self.use("ask_expert", "{}"))
        : .init(
          body: sse(
            #"{"type":"response.output_text.delta","delta":"Да."}"#, #"{"type":"response.completed"}"#))
    }
    let app = try app(server)
    app.conversation.send("a", to: .fast, models: [haiku, astra])
    await app.conversation.finish()

    #expect(app.conversation.messages.last?.text == "Да.")
    #expect(server.requests.last?.url == OAuth.resource + "/responses")
    #expect(server.requests.last?.body.contains("S1") == false)
    // Neither company gets the key of the other.
    #expect(server.requests.last?.authorization == "Bearer access-1")
  }

  @Test func triesABusyServerTwiceAndSaysWhenTheCreditIsGone() async throws {
    let server = StubProtocol.Server { _, count in
      count == 1
        ? .init(status: 529, body: #"{"error":{"type":"overloaded_error"}}"#)
        : .init(status: 402, body: #"{"error":{"type":"billing_error"}}"#)
    }
    let app = try app(server)
    app.conversation.send("a", to: .fast, models: [haiku])
    await app.conversation.finish()

    #expect(server.requests.count == 2)
    #expect(app.conversation.messages.last?.status == .failed(.noCredit))
  }
}
