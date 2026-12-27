import Foundation
import Testing

@testable import Mia

struct ResponseStreamTests {
  @Test func readsTextAndTheEnd() throws {
    #expect(
      try ResponseStream.event(from: #"data: {"type":"response.output_text.delta","delta":"При"}"#) == .text("При"))
    #expect(
      try ResponseStream.event(from: #"data: {"type":"response.completed","response":{"error":null}}"#) == .completed)
  }

  @Test(arguments: [
    "", "event: response.created", ": ping", "data: [DONE]", #"data: {"type":"response.created","response":{}}"#,
    #"data: {"type":"response.function_call_arguments.done","delta":{"x":1}}"#,
  ])
  func skipsTheRest(line: String) throws {
    #expect(try ResponseStream.event(from: line) == nil)
  }

  @Test func reportsFailures() {
    #expect(throws: BrainError.usageLimit) {
      try ResponseStream.event(
        from: #"""
          data: {"type":"response.failed","response":{"error":{"code":"subscription_sharing_usage_limit_exceeded"}}}
          """#)
    }
    #expect(throws: BrainError.api(status: 200, code: "bad", message: "Oops")) {
      try ResponseStream.event(from: #"data: {"type":"error","code":"bad","message":"Oops"}"#)
    }
    #expect(throws: BrainError.interrupted) {
      try ResponseStream.event(from: #"data: {"type":"response.incomplete"}"#)
    }
  }
}

struct BrainErrorTests {
  @Test(arguments: [
    (429, #"{"error":{"code":"subscription_sharing_usage_limit_exceeded"}}"#, BrainError.usageLimit),
    (403, #"{"error":{"code":"subscription_sharing_user_not_eligible"}}"#, .notEligible),
    (503, #"{"error":{"code":"subscription_sharing_user_unavailable"}}"#, .unavailable),
    (503, "", .unavailable),
    (403, #"{"detail":"Region"}"#, .api(status: 403, code: nil, message: "Region")),
    (400, #"{"error":{"code":"x","message":"y"}}"#, .api(status: 400, code: "x", message: "y")),
    (500, "<html>", .api(status: 500, code: nil, message: nil)),
  ])
  func mapsAnswers(status: Int, body: String, expected: BrainError) {
    #expect(BrainError(status: status, body: Data(body.utf8)) == expected)
  }
}

struct ModelTests {
  private static func model(_ slug: String, _ visibility: String? = "list") -> Model {
    Model(slug: slug, displayName: slug.uppercased(), visibility: visibility)
  }

  @Test func catalogKeepsVisibleModelsInOrder() throws {
    let json = """
      {"models":[{"slug":"b","display_name":"B","visibility":"list","extra":{"x":[1]}},
      {"slug":"hidden","display_name":"H","visibility":"hide"},{"slug":"n","display_name":"N"},
      {"slug":"a","display_name":"A","visibility":"list"}]}
      """
    let catalog = try JSONDecoder().decode(ModelCatalog.self, from: Data(json.utf8))

    #expect(catalog.visible.map(\.slug) == ["b", "a"])
  }

  @Test func picksChosenThenPreferredThenFirst() {
    let all = ["other", "gpt-6-sol", "gpt-6.3-astra", "gpt-6-luna"].map { Self.model($0) }

    #expect(ModelRole.fast.model(chosen: nil, in: all)?.slug == "gpt-6-luna")
    #expect(ModelRole.expert.model(chosen: nil, in: all)?.slug == "gpt-6.3-astra")
    #expect(ModelRole.fast.model(chosen: "other", in: all)?.slug == "other")
    #expect(ModelRole.fast.model(chosen: "removed", in: all)?.slug == "gpt-6-luna")
    #expect(ModelRole.expert.model(chosen: nil, in: [Self.model("new")])?.slug == "new")
    #expect(ModelRole.expert.model(chosen: "a", in: []) == nil)
  }

  @Test func requestHasExactlyTheAllowedFields() throws {
    let request = ModelRequest(
      model: "m", instructions: "i", input: [ChatTurn(role: .user, content: "привет")], effort: .low)
    let json = try #require(
      try JSONSerialization.jsonObject(with: JSONEncoder().encode(request)) as? [String: Any])

    #expect(Set(json.keys) == ["model", "instructions", "input", "reasoning", "store", "stream"])
    #expect(json["store"] as? Bool == false)
    #expect(json["stream"] as? Bool == true)
    #expect(json["reasoning"] as? [String: String] == ["effort": "low"])
    #expect(json["input"] as? [[String: String]] == [["role": "user", "content": "привет"]])
  }
}

struct InstructionsTests {
  @Test func nameTheLanguageAndTheLocalTime() throws {
    let zone = try #require(TimeZone(identifier: "Asia/Tokyo"))
    let date = Date(timeIntervalSince1970: 1_798_322_400)  // 26.12.2026 22:00 UTC
    let text = Instructions.text(persona: " Soul \n", language: .russian, now: date, timeZone: zone)

    #expect(text.hasPrefix("Soul\n"))
    #expect(text.contains(Instructions.voiceRules))
    #expect(text.contains("Always answer in Russian"))
    #expect(text.contains("Sunday, 2026-12-27"))
    #expect(text.contains("07:00:00"))
    #expect(Instructions.text(persona: "", language: .english, now: date).contains("Always answer in English"))
  }
}

struct SettingsTests {
  @Test func rememberChoices() {
    let name = UUID().uuidString
    let settings = AppSettings(defaults: emptyDefaults(name))

    #expect(settings.language == .russian)
    #expect(settings.model(for: .fast) == nil)
    #expect(settings.effort(for: .expert) == .low)
    #expect(!settings.hasSeenPlanNotice)

    settings.language = .english
    settings.setModel("m", for: .fast)
    settings.setEffort(.high, for: .expert)
    settings.hasSeenPlanNotice = true
    let reopened = AppSettings(defaults: emptyDefaults(name))

    #expect(reopened.language == .english)
    #expect(reopened.model(for: .fast) == "m")
    #expect(reopened.model(for: .expert) == nil)
    #expect(reopened.effort(for: .expert) == .high)
    #expect(reopened.effort(for: .fast) == .low)
    #expect(reopened.hasSeenPlanNotice)
  }

  @Test func logKeepsTheLatestFifty() {
    let name = UUID().uuidString
    let log = RequestLog(defaults: emptyDefaults(name))

    for index in 0..<60 {
      log.add(
        .init(
          date: .now, model: "\(index)", role: .fast, firstText: .seconds(1), total: .seconds(2), isSuccess: true))
    }

    #expect(log.entries.count == RequestLog.limit)
    #expect(log.entries.first?.model == "59")
    #expect(RequestLog(defaults: emptyDefaults(name)).entries == log.entries)
  }
}

struct ConversationTests {
  private static let models = [
    Model(slug: "gpt-6-luna", displayName: "Luna", visibility: "list"),
    Model(slug: "gpt-6.3-astra", displayName: "Astra", visibility: "list"),
  ]

  private nonisolated static func stream(_ pieces: [String], isComplete: Bool = true) -> String {
    let deltas = pieces.map { "event: x\ndata: {\"type\":\"response.output_text.delta\",\"delta\":\"\($0)\"}\n\n" }

    return deltas.joined() + (isComplete ? "data: {\"type\":\"response.completed\"}\n\n" : "")
  }

  private func app(_ server: StubProtocol.Server) throws -> AppModel {
    let model = AppModel(
      store: try MemoryStore(registration: .test()), defaults: emptyDefaults(),
      session: StubProtocol.session(for: server), persona: Persona(folder: emptyFolder()), voiceFolder: emptyFolder())
    model.settings.speaksTypedAnswers = false

    return model
  }

  @Test func streamsAnAnswerAndLogsItsTime() async throws {
    let server = StubProtocol.Server { _, _ in .init(body: Self.stream(["Да", ", верно."])) }
    let app = try app(server)
    app.conversation.send("  Привет \n", to: .expert, models: Self.models)

    #expect(app.conversation.isAnswering)
    await app.conversation.finish()

    #expect(!app.conversation.isAnswering)
    #expect(app.conversation.messages.map(\.text) == ["Привет", "Да, верно."])
    #expect(app.conversation.messages.last?.status == .done)
    #expect(server.requests.first?.authorization == "Bearer access-1")
    #expect(server.requests.first?.body.contains("gpt-6.3-astra") == true)
    #expect(app.log.entries.first?.model == "Astra")
    #expect(app.log.entries.first?.firstText != nil)
    #expect(app.log.entries.first?.isSuccess == true)
  }

  @Test func sendsTheEditedPersona() async throws {
    let server = StubProtocol.Server { _, _ in .init(body: Self.stream(["ok"])) }
    let app = try app(server)
    try app.persona.save("My cat is Tom", as: .memory)
    app.conversation.send("a", to: .fast, models: Self.models)
    await app.conversation.finish()

    #expect(server.requests.first?.body.contains("My cat is Tom") == true)
  }

  @Test func aCutStreamKeepsTheTextAndSaysSo() async throws {
    let app = try app(StubProtocol.Server { _, _ in .init(body: Self.stream(["Да"], isComplete: false)) })
    app.conversation.send("a", to: .fast, models: Self.models)
    await app.conversation.finish()

    #expect(app.conversation.messages.last?.text == "Да")
    #expect(app.conversation.messages.last?.status == .failed(.interrupted))
    #expect(app.log.entries.first?.isSuccess == false)
  }

  @Test func renewsTheTokenOnceAfterARefusal() async throws {
    let server = StubProtocol.Server { request, count in
      if request.url == OAuth.tokenURL {
        return .init(body: #"{"access_token":"access-2","refresh_token":"refresh-2","expires_in":3600}"#)
      }

      return count == 1 ? .init(status: 401) : .init(body: Self.stream(["ok"]))
    }
    let app = try app(server)
    app.conversation.send("a", to: .fast, models: Self.models)
    await app.conversation.finish()

    #expect(app.conversation.messages.last?.text == "ok")
    #expect(server.requests.last?.authorization == "Bearer access-2")
  }

  @Test func givesUpAfterTheSecondRefusal() async throws {
    let server = StubProtocol.Server { request, _ in
      request.url == OAuth.tokenURL
        ? .init(body: #"{"access_token":"access-2","refresh_token":"refresh-2","expires_in":3600}"#)
        : .init(status: 401, body: #"{"error":{"code":"nope"}}"#)
    }
    let app = try app(server)
    app.conversation.send("a", to: .fast, models: Self.models)
    await app.conversation.finish()

    #expect(app.conversation.messages.last?.status == .failed(.api(status: 401, code: "nope", message: nil)))
    #expect(server.requests.count == 3)
  }

  @Test func triesABusyServerTwice() async throws {
    let server = StubProtocol.Server { _, count in
      count == 1 ? .init(status: 503) : .init(body: Self.stream(["ok"]))
    }
    let app = try app(server)
    app.conversation.send("a", to: .fast, models: Self.models)
    await app.conversation.finish()

    #expect(app.conversation.messages.last?.text == "ok")
  }

  @Test func ignoresEmptyTextAndASecondSend() async throws {
    let app = try app(StubProtocol.Server { _, _ in .init(body: Self.stream(["ok"])) })
    app.conversation.send("  \n", to: .fast, models: Self.models)
    #expect(app.conversation.messages.isEmpty)

    app.conversation.send("a", to: .fast, models: Self.models)
    app.conversation.send("b", to: .fast, models: Self.models)
    await app.conversation.finish()
    #expect(app.conversation.messages.count == 2)

    app.conversation.clear()
    #expect(app.conversation.messages.isEmpty)
  }

  @Test func saysWhenThereIsNoModel() async throws {
    let app = try app(StubProtocol.Server { _, _ in .init(body: "") })
    app.conversation.send("a", to: .fast, models: [])
    await app.conversation.finish()

    #expect(app.conversation.messages.last?.status == .failed(.noModel))
  }

  @Test func stoppingIsNotAFailure() async throws {
    let app = try app(StubProtocol.Server { _, _ in .init(status: 503) })
    app.conversation.send("a", to: .fast, models: Self.models)
    try await Task.sleep(for: .milliseconds(100))
    app.conversation.stop()
    await app.conversation.finish()

    #expect(app.conversation.messages.last?.status == .stopped)
  }

  @Test func historyStartsWithTheUserAndIsLimited() {
    let messages = (0..<31).map {
      ChatMessage(role: $0.isMultiple(of: 2) ? .user : .assistant, text: "\($0)")
    }
    let history = Conversation.history(messages + [ChatMessage(role: .assistant, status: .waiting)])

    #expect(history.first?.role == .user)
    #expect(history.count == 19)
    #expect(history.last?.content == "30")
  }

  @Test func loadsModelsAndReportsProblems() async throws {
    let good = try app(
      StubProtocol.Server { _, _ in
        .init(body: #"{"models":[{"slug":"a","display_name":"A","visibility":"list"}]}"#)
      })
    await good.library.load()
    #expect(good.library.models.map(\.slug) == ["a"])
    #expect(good.library.error == nil)

    let empty = try app(StubProtocol.Server { _, _ in .init(body: #"{"models":[]}"#) })
    await empty.library.load()
    #expect(empty.library.error == .noModel)

    let offline = try app(StubProtocol.Server { _, _ in .init(error: URLError(.notConnectedToInternet)) })
    await offline.library.load()
    #expect(offline.library.error == .network)
  }

  @Test func signingOutClearsEverythingOnScreen() async throws {
    let app = try app(
      StubProtocol.Server { request, _ in
        request.url == OAuth.revokeURL ? .init(status: 500) : .init(body: Self.stream(["ok"]))
      })
    app.conversation.send("a", to: .fast, models: Self.models)
    await app.signOut()

    #expect(app.conversation.messages.isEmpty)
    #expect(app.library.models.isEmpty)
    #expect(app.account.state == .signedOut)
    #expect(app.isSignOutUnconfirmed)
  }
}
