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
      model: "m", instructions: "i", input: [.message(ChatTurn(role: .user, content: "привет"))], effort: .low)
    let json = try #require(
      try JSONSerialization.jsonObject(with: JSONEncoder().encode(request)) as? [String: Any])

    #expect(Set(json.keys) == ["model", "instructions", "input", "reasoning", "store", "stream"])
    #expect(json["store"] as? Bool == false)
    #expect(json["stream"] as? Bool == true)
    #expect(json["reasoning"] as? [String: String] == ["effort": "low"])
    #expect(json["input"] as? [[String: String]] == [["role": "user", "content": "привет"]])
  }
}

struct ToolRequestTests {
  private struct Lamp: MiaTool {
    let name = "lamp"
    let summary = "Switches a lamp"
    let parameters: JSONValue = ["type": "object"]
    func risk(of input: JSONValue) -> ToolRisk { .act }
    func run(_ input: JSONValue) async throws -> String { "" }
  }

  @Test func toolsAreSentInNamespaces() throws {
    let tools = RequestTools.json([ToolGroup(name: "home", summary: "H", tools: [Lamp()])], hasWebSearch: true)

    #expect(tools.count == 2)
    #expect(tools[0]["type"] == "namespace")
    #expect(tools[0]["name"] == "home")
    #expect(tools[0]["tools"]?.array?.first?["type"] == "function")
    #expect(tools[0]["tools"]?.array?.first?["name"] == "lamp")
    #expect(tools[1] == ["type": "web_search"])
  }

  @Test func callsAndOutputsAreSentBack() throws {
    let call = ToolCall(id: "c1", group: "home", name: "lamp", arguments: "{}")
    let data = try JSONEncoder().encode([InputItem.call(call), .output(id: "c1", text: "ok")])

    #expect(
      try JSONDecoder().decode(JSONValue.self, from: data) == [
        ["type": "function_call", "call_id": "c1", "namespace": "home", "name": "lamp", "arguments": "{}"],
        ["type": "function_call_output", "call_id": "c1", "output": "ok"],
      ])
  }

  @Test func readsACallFromTheStream() throws {
    let line = #"""
      data: {"type":"response.output_item.done","item":{"id":"fc","type":"function_call","status":"completed",\#
      "name":"lamp","namespace":"home","arguments":"{\"a\":1}","call_id":"c1"}}
      """#

    #expect(
      try ResponseStream.event(from: line)
        == .call(ToolCall(id: "c1", group: "home", name: "lamp", arguments: #"{"a":1}"#)))
    #expect(
      try ResponseStream.event(
        from: #"data: {"type":"response.output_item.done","item":{"type":"message","id":"m"}}"#) == nil)
  }
}

struct InstructionsTests {
  @Test func tellsAboutTheHome() {
    let with = Instructions.text(persona: "", home: "Lamp | light", language: .russian, now: .now)
    let without = Instructions.text(persona: "", language: .russian, now: .now)

    #expect(with.contains("Lamp | light") && !with.contains(Instructions.noHome))
    #expect(without.contains(Instructions.noHome))
  }

  @Test func tellsAboutRunningTimers() {
    let here = Instructions.parts(persona: "", whereabouts: "Sandy Bay TAS, Australia", language: .russian, now: .now)
    #expect(here.current.contains("User is in Sandy Bay TAS, Australia.") && !here.lasting.contains("Sandy Bay"))
    #expect(!Instructions.text(persona: "", language: .russian, now: .now).contains("User is in"))
    #expect(Instructions.text(persona: "", alerts: "1 | timer", language: .russian, now: .now).contains("\n1 | timer"))
    #expect(Instructions.text(persona: "", language: .russian, now: .now).contains("TIMERS AND REMINDERS\nNone."))
  }

  @Test func theMiddleOfTheSlidersAddsNothing() {
    #expect(Manner().prompt.isEmpty)
    #expect(!Instructions.text(persona: "", language: .russian, now: .now).contains("MANNER"))
  }

  @Test func everyOtherStepSaysSomethingElse() {
    var texts: Set<String> = []

    for level in Manner.levels where level != Manner.middle {
      let sarcasm = Manner(sarcasm: level).prompt
      let warmth = Manner(warmth: level).prompt
      let length = Manner(length: level).prompt
      #expect(sarcasm.contains("\n- Sarcasm: ") && !sarcasm.contains("- Warmth"))
      #expect(warmth.contains("\n- Warmth: "))
      #expect(length.contains("\n- Length: ") && !length.contains("- Sarcasm") && !length.contains("- Warmth"))
      texts.formUnion([sarcasm, warmth, length])
    }

    #expect(texts.count == 12)
  }

  /// The manner comes last, and the rules for speaking must not ask for another length.
  @Test func theMannerComesLastAndAgreesWithTheRules() throws {
    let manner = Manner(sarcasm: 4, warmth: 0, length: 4)
    let text = Instructions.text(persona: "Soul", manner: manner, language: .russian, now: .now)
    let now = try #require(text.range(of: "\n\nNOW\n"))
    let last = try #require(text.range(of: "\n\nMANNER\n"))

    #expect(now.upperBound < last.lowerBound)
    #expect(text.components(separatedBy: manner.lengthRule).count == 3)
    #expect(!text.contains(Manner().lengthRule))
  }

  @Test func nameTheLanguageAndTheLocalTime() throws {
    let zone = try #require(TimeZone(identifier: "Asia/Tokyo"))
    let date = Date(timeIntervalSince1970: 1_798_322_400)  // 26.12.2026 22:00 UTC
    let text = Instructions.text(persona: " Soul \n", language: .russian, now: date, timeZone: zone)

    #expect(text.hasPrefix("Soul\n"))
    #expect(text.contains(Instructions.voiceRules()))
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
    #expect(settings.followsDaylight)
    #expect(settings.manner == Manner())

    settings.language = .english
    settings.setModel("m", for: .fast)
    settings.setEffort(.high, for: .expert)
    settings.hasSeenPlanNotice = true
    settings.followsDaylight = false
    settings.manner = Manner(sarcasm: 4, warmth: 1, length: 0)
    let reopened = AppSettings(defaults: emptyDefaults(name))

    #expect(reopened.language == .english)
    #expect(reopened.model(for: .fast) == "m")
    #expect(reopened.model(for: .expert) == nil)
    #expect(reopened.effort(for: .expert) == .high)
    #expect(reopened.effort(for: .fast) == .low)
    #expect(reopened.hasSeenPlanNotice)
    #expect(!reopened.followsDaylight)
    #expect(reopened.manner == Manner(sarcasm: 4, warmth: 1, length: 0))
  }

  @Test(arguments: [[], [1, 2], [0, 5, 1], [-1, 0, 0]])
  func aDamagedMannerIsTheMiddle(saved: [Int]) {
    let defaults = emptyDefaults()
    defaults.set(saved, forKey: "manner")

    #expect(AppSettings(defaults: defaults).manner == Manner())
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
      session: StubProtocol.session(for: server), persona: Persona(folder: emptyFolder()), voiceFolder: emptyFolder(),
      container: Database.open(isStored: false), sorter: StubSorter())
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

  private nonisolated static func call(_ name: String, _ arguments: String = "{}") -> String {
    let item: JSONValue = [
      "type": "response.output_item.done",
      "item": [
        "type": "function_call", "name": .string(name), "namespace": "assistant", "call_id": "c1",
        "arguments": .string(arguments),
      ],
    ]
    let json = (try? JSONEncoder().encode(item)).map { String(decoding: $0, as: UTF8.self) } ?? ""

    return "data: \(json)\n\ndata: {\"type\":\"response.completed\",\"response\":{\"error\":null}}\n\n"
  }

  @Test func runsAToolAndAnswersWithItsResult() async throws {
    let server = StubProtocol.Server { _, count in
      .init(body: count == 1 ? Self.call("remember", #"{"fact":"Tom is a cat"}"#) : Self.stream(["Запомнила."]))
    }
    let app = try app(server)
    app.conversation.send("a", to: .fast, models: Self.models)
    await app.conversation.finish()

    #expect(app.persona.text(.memory) == "- Tom is a cat\n")
    #expect(app.conversation.messages.last?.text == "Запомнила.")
    #expect(server.requests.count == 2)
    #expect(server.requests[1].body.contains("function_call_output"))
    #expect(app.log.entries.first?.actions == ["remember"])
  }

  /// As Siri and Alexa do: what is missing is asked at once, without a model.
  @Test func asksForTheMissingTaskItself() async throws {
    let server = StubProtocol.Server { _, _ in .init(body: Self.stream(["Записала."])) }
    let app = try app(server)
    app.settings.language = .russian
    app.conversation.send("Создай задачу на сегодня.", to: .fast, models: Self.models)
    await app.conversation.finish()
    #expect(app.conversation.messages.last?.text == "Какую задачу записать?")
    #expect(app.conversation.messages.last?.status == .done && server.requests.isEmpty)

    app.conversation.send("Создай задачу", to: .fast, models: Self.models)
    await app.conversation.finish()
    #expect(app.conversation.messages.last?.text == "Записала." && server.requests.count == 1)
  }

  @Test func answersInTheLanguageOfTheQuestion() async throws {
    let server = StubProtocol.Server { _, _ in .init(body: Self.stream(["Ok."])) }
    let app = try app(server)
    app.settings.language = .russian

    for text in ["Turn off the light", "ok", "Выключи свет", "ok"] {
      app.conversation.send(text, to: .fast, models: Self.models)
      await app.conversation.finish()
    }

    let isEnglish = server.requests.map { $0.body.contains("Always answer in English") }
    #expect(isEnglish == [true, true, false, false])
  }

  @Test func theJournalKeepsWhatWasAskedAndDone() async throws {
    let server = StubProtocol.Server { _, count in
      .init(body: count == 1 ? Self.call("remember", #"{"fact":"Tom is a cat"}"#) : Self.stream(["Запомнила."]))
    }
    let app = try app(server)
    let journal = DialogJournal(file: .temporaryDirectory.appending(path: "\(UUID().uuidString).json"))
    app.conversation.journal = journal
    app.conversation.send("a", to: .fast, models: Self.models)
    await app.conversation.finish()

    #expect(journal.entries.count == 1 && journal.entries.first?.asked == "a")
    #expect(journal.entries.first?.answer == "Запомнила." && journal.entries.first?.status == "done")
    #expect(journal.entries.first?.tools.first?.hasPrefix("remember") == true)
  }

  @Test func handsOverToTheExpert() async throws {
    let server = StubProtocol.Server { _, count in
      .init(body: count == 1 ? Self.call("ask_expert") : Self.stream(["Глубокий ответ."]))
    }
    let app = try app(server)
    app.conversation.send("a", to: .fast, models: Self.models)
    await app.conversation.finish()

    #expect(server.requests.count == 2)
    #expect(server.requests[0].body.contains(#""name":"ask_expert""#))
    #expect(!server.requests[1].body.contains("ask_expert"))
    #expect(app.log.entries.first?.role == .expert)
    #expect(app.conversation.messages.last?.text == "Глубокий ответ.")
  }

  @Test func stopsAModelThatOnlyCallsTools() async throws {
    let server = StubProtocol.Server { _, _ in .init(body: Self.call("nothing")) }
    let app = try app(server)
    app.conversation.send("a", to: .fast, models: Self.models)
    await app.conversation.finish()

    #expect(server.requests.count == 8)
    #expect(app.conversation.messages.last?.status == .failed(.interrupted))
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

  /// The bug of 28.12.2026: "Will it rain today?" waited 200 seconds for a home that did not answer.
  @Test func aSilentHomeDoesNotHoldUpAnAnswer() async throws {
    let server = StubProtocol.Server { request, _ in
      request.url.contains("api/mcp") ? .init(hangs: true) : .init(body: Self.stream(["ok"]))
    }
    let defaults = emptyDefaults()
    defaults.set("http://ha.local:8123", forKey: "homeAddress")
    let store = try MemoryStore(registration: .test())
    store.save(Data("good".utf8), as: "homeToken")
    let app = AppModel(
      store: store, defaults: defaults, session: StubProtocol.session(for: server),
      persona: Persona(folder: emptyFolder()), voiceFolder: emptyFolder(), container: Database.open(isStored: false),
      sorter: StubSorter())
    app.settings.speaksTypedAnswers = false
    let start = ContinuousClock.now
    app.conversation.send("a", to: .fast, models: Self.models)
    await app.conversation.finish()

    #expect(app.conversation.messages.last?.text == "ok")
    #expect(start.duration(to: .now) < .seconds(8))
    #expect(
      app.log.entries.first?.steps?.map { $0.prefix { $0 != " " } } == ["home", "local", "token", "connect", "answer"])
  }

  @Test func asksAgainOnANewConnectionWhenTheServerSaysNothing() async throws {
    let server = StubProtocol.Server { _, count in
      count == 1 ? .init(hangs: true) : .init(body: Self.stream(["ok"]))
    }
    var text = ""
    _ = try await client(server).answer(Self.request) { text += $0 }

    #expect(text == "ok" && Self.questions(server) == 2)
  }

  @Test func givesUpWhenTheServerNeverAnswers() async throws {
    let server = StubProtocol.Server { _, _ in .init(hangs: true) }

    await #expect(throws: BrainError.network) { _ = try await client(server).answer(Self.request) { _ in } }
    #expect(Self.questions(server) == 2)
    // Whether the server could be reached at all is looked up on the side.
    #expect(server.requests.contains { $0.url == "https://api.openai.com/" })
  }

  @Test func aLateAnswerStillCountsWhileTheSecondRequestIsSilent() async throws {
    let server = StubProtocol.Server { _, count in
      count == 1 ? .init(body: Self.stream(["late"]), delay: 0.45) : .init(hangs: true)
    }
    var text = ""
    _ = try await client(server).answer(Self.request) { text += $0 }

    #expect(text == "late")
  }

  private static let request = ModelRequest(
    model: "m", instructions: "", input: [.message(ChatTurn(role: .user, content: "a"))], effort: .low)

  private static func questions(_ server: StubProtocol.Server) -> Int {
    server.requests.count { $0.url.hasSuffix("/responses") }
  }

  private func client(_ server: StubProtocol.Server) throws -> ResponsesClient {
    let session = StubProtocol.session(for: server)
    let account = Account(store: try MemoryStore(registration: .test()), server: AuthServer(session: session))

    return ResponsesClient(
      session: session, account: account, patience: [.milliseconds(300), .milliseconds(300)])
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
