import Foundation
import Testing

@testable import Mia

struct JSONValueTests {
  @Test func survivesARoundTrip() throws {
    let text = #"{"a":[1,2.5,true,null,"x"],"b":{"c":"д"}}"#
    let value = try #require(JSONValue(json: text))
    let encoder = JSONEncoder()
    encoder.outputFormatting = .sortedKeys

    #expect(String(decoding: try encoder.encode(value), as: UTF8.self) == text)
    #expect(value["a"]?.array?.count == 5)
    #expect(value["b"]?["c"]?.string == "д")
    #expect(value["b"]?["x"] == nil)
    #expect(JSONValue(json: "{") == nil)
    #expect(JSONValue.array(["a", 1, ["b"]]).strings == ["a", "b"])
  }
}

struct ConsentTests {
  @Test(arguments: ["Да", "да, открывай", "Ага.", "yes please", "OK", "Да, конечно!"])
  func yes(text: String) { #expect(Consent.isGiven(in: text)) }

  @Test(arguments: [
    "", "нет", "да нет, не надо", "не открывай", "Стоп", "а какая погода", "don't open it",
    "да я просто хотел узнать закрыт ли он",
  ])
  func notYes(text: String) { #expect(!Consent.isGiven(in: text)) }
}

struct HomeRiskTests {
  @Test(arguments: [
    ("HassTurnOn", #"{"name":"Front door"}"#),
    ("HassTurnOn", #"{"name":"ворота"}"#),
    ("HassTurnOn", #"{"area":"Kitchen"}"#),
    ("HassTurnOn", #"{"domain":["cover"],"floor":"Ground"}"#),
    ("HassTurnOn", #"{"device_class":["gate"]}"#),
    ("HassTurnOff", #"{"name":"Garage lock"}"#),
    ("HassTurnOn", "{}"),
    ("HassSetPosition", #"{"name":"Gate","position":40}"#),
    ("HassTurnOff", #"{"name":"Front door lock"}"#),
    ("HassTurnOff", #"{"domain":["lock"],"area":"Hall"}"#),
  ])
  func openingNeedsAYes(tool: String, input: String) throws {
    #expect(HomeRisk.needsYes(tool, try #require(JSONValue(json: input))))
  }

  @Test(arguments: [
    ("HassTurnOn", #"{"name":"Garage Door"}"#),
    ("HassTurnOn", #"{"name":"гараж."}"#),
    ("HassTurnOn", #"{"device_class":["garage"]}"#),
    ("HassOpenCover", #"{"name":"Garage Door"}"#),
    ("HassSetPosition", #"{"name":"Garage Door","position":40}"#),
    ("HassTurnOff", #"{"name":"Garage Door"}"#),
    ("HassTurnOn", #"{"name":"Kitchen Light"}"#),
    ("HassTurnOn", #"{"area":"Garage","domain":["light"]}"#),
    ("HassTurnOn", #"{"name":"Window Blinds","domain":["cover"]}"#),
    ("HassTurnOn", #"{"name":"Front door lock"}"#),
    ("HassTurnOff", #"{"area":"Kitchen"}"#),
    ("HassSetPosition", #"{"name":"Garage Door","position":0}"#),
    ("HassLightSet", #"{"area":"Garage","brightness":10}"#),
  ])
  func theRestDoesNot(tool: String, input: String) throws {
    #expect(!HomeRisk.needsYes(tool, try #require(JSONValue(json: input))))
  }
}

struct ToolRunnerTests {
  private final class Door: MiaTool, @unchecked Sendable {
    let name = "door"
    let summary = ""
    let parameters: JSONValue = [:]
    var runs = 0

    func risk(of input: JSONValue) -> ToolRisk { input["open"]?.bool == true ? .confirm : .act }

    func run(_ input: JSONValue) async throws -> String {
      runs += 1

      if input["fail"] != nil { throw HomeError.unreachable }

      return "ok"
    }
  }

  private let door = Door()

  private func runner(_ now: @escaping () -> Date = { .now }) -> ToolRunner {
    let runner = ToolRunner(now: now)
    let group = ToolGroup(name: "home", summary: "", tools: [door])
    runner.use { [group] }

    return runner
  }

  private func call(_ arguments: String) -> ToolCall {
    ToolCall(id: "1", group: "home", name: "door", arguments: arguments)
  }

  @Test func aRiskyCallWaitsForAYes() async {
    let runner = runner()
    let result = await runner.run(call(#"{"open":true,"name":"Gate"}"#))
    #expect(result.output.hasPrefix("NOT DONE"))
    #expect(result.action == nil)
    #expect(door.runs == 0)

    let answer = await runner.answer("Да, открывай")
    #expect(door.runs == 1)
    #expect(answer?.action == "door: Gate")
    #expect(answer?.output.contains("Result: ok") == true)

    // One yes opens once.
    #expect(await runner.answer("да") == nil)
    #expect(door.runs == 1)
  }

  @Test func anythingElseCancels() async {
    let runner = runner()
    _ = await runner.run(call(#"{"open":true}"#))

    #expect(await runner.answer("а какая погода?") == nil)
    #expect(await runner.answer("да") == nil)
    #expect(door.runs == 0)
  }

  @Test func aLateYesDoesNotCount() async {
    var time = Date.now
    let runner = runner { time }
    _ = await runner.run(call(#"{"open":true}"#))
    time += 61

    #expect(await runner.answer("да") == nil)
    #expect(door.runs == 0)
  }

  @Test func forgetsWhenAskedTo() async {
    let runner = runner()
    _ = await runner.run(call(#"{"open":true}"#))
    runner.forget()

    #expect(await runner.answer("да") == nil)
  }

  @Test func explainsMistakesToTheModel() async {
    let runner = runner()

    #expect(await runner.run(call("{")).output.hasPrefix("Error"))
    #expect(await runner.run(call(#"{"fail":1}"#)).output.hasPrefix("Error"))
    #expect(
      await runner.run(ToolCall(id: "1", group: "home", name: "no", arguments: "{}")).output.hasPrefix("Error"))
    #expect(await runner.run(call("")).output == "ok")
  }
}

struct MemoryToolTests {
  @Test func remembersAndForgets() async throws {
    let persona = Persona(folder: emptyFolder())
    let remember = RememberTool(persona: persona)
    let forget = ForgetTool(persona: persona)

    #expect(try await remember.run(["fact": "Tom is a cat"]) == "Saved.")
    #expect(try await remember.run(["fact": "- Tom is a cat "]) == "Saved.")
    #expect(try await remember.run(["fact": "Likes\ntea"]) == "Saved.")
    #expect(persona.text(.memory) == "- Tom is a cat\n- Likes tea\n")
    #expect(try await remember.run(["fact": " "]).hasPrefix("Error"))

    #expect(try await forget.run(["fact": "nobody"]).hasPrefix("Error"))
    #expect(try await forget.run(["fact": "tom is a cat"]) == "Removed.")
    #expect(persona.text(.memory) == "- Likes tea\n")
  }
}

struct HomeAssistantTests {
  private nonisolated static let overview =
    "Live Context: overview\n- names: Lamp, лампа\n  domain: light\n  state: 'on'\n  areas: Kitchen\n"
    + "- names: Garage\n  domain: cover\n  state: closed\n"

  private nonisolated static func serve(_ request: StubProtocol.Request) -> StubProtocol.Reply {
    guard request.authorization == "Bearer good" else { return .init(status: 401) }

    let body = JSONValue(json: request.body)

    switch body?["method"]?.string {
    case "initialize": return .init(body: #"{"jsonrpc":"2.0","id":1,"result":{}}"#)
    case "tools/list":
      return .init(
        body: #"""
          event: message
          data: {"jsonrpc":"2.0","id":1,"result":{"tools":[\#
          {"name":"homeassistant__GetLiveContext","annotations":{"readOnlyHint":true},"inputSchema":{"type":"object"}},\#
          {"name":"intent__HassTurnOn","description":"On"},{"name":"llm__GetDateTime"}]}}

          """#)
    case "tools/call":
      let isOverview = body?["params"]?["name"]?.string == "homeassistant__GetLiveContext"
      let text: JSONValue = isOverview ? .object(["result": .string(overview)]) : ["result": "done"]
      let encoded = (try? JSONEncoder().encode(text)).map { String(decoding: $0, as: UTF8.self) } ?? ""
      let answer: JSONValue = ["result": ["isError": .bool(!isOverview), "content": [["text": .string(encoded)]]]]

      return .init(data: try? JSONEncoder().encode(answer))
    default: return .init(status: 202)
    }
  }

  private func home(
    _ server: StubProtocol.Server, store: MemoryStore = MemoryStore(), defaults: UserDefaults = emptyDefaults()
  ) -> HomeAssistant {
    HomeAssistant(store: store, defaults: defaults, session: StubProtocol.session(for: server))
  }

  @Test(arguments: [
    ("homeassistant.local", "http://homeassistant.local:8123"),
    (" ha.lan:80 ", "http://ha.lan:80"),
    ("https://home.example.com/lovelace?x=1", "https://home.example.com"),
    ("http://ha.local", "http://ha.local"),
  ])
  func completesTheAddress(text: String, url: String) {
    #expect(HomeAssistant.base(from: text)?.absoluteString == url)
  }

  @Test(arguments: ["", "  ", "ftp://x", "http://"])
  func refusesBadAddresses(text: String) { #expect(HomeAssistant.base(from: text) == nil) }

  @Test func connectsAndConnectsAgainAfterARestart() async throws {
    let server = StubProtocol.Server { request, _ in Self.serve(request) }
    let store = MemoryStore()
    let defaults = emptyDefaults()
    let home = home(server, store: store, defaults: defaults)
    await home.connect(address: "ha.local", token: " good\n")

    #expect(home.state == .ready(tools: 2))
    #expect(home.devices == "Lamp, лампа | light | Kitchen\nGarage | cover")
    #expect(home.hints == ["Lamp", "лампа", "Garage"] && home.prompt.hasSuffix(home.devices))
    #expect(home.tools.map(\.name) == ["homeassistant__GetLiveContext", "intent__HassTurnOn", "update_home_devices"])
    #expect(home.tools[0].risk(of: [:]) == .read)
    #expect(home.tools[1].risk(of: ["name": "Garage"]) == .act)
    #expect(home.tools[1].risk(of: ["name": "Gate"]) == .confirm)
    #expect(home.connection?.base.absoluteString == "http://ha.local:8123")
    #expect(server.requests.allSatisfy { $0.url == "http://ha.local:8123/api/mcp/assist" })
    #expect(try await home.tools[1].run([:]).hasPrefix("Error:"))

    let again = self.home(server, store: store, defaults: defaults)
    #expect(again.state == .notSet)
    await again.refresh()
    #expect(again.state == .ready(tools: 2))

    let count = server.requests.count
    await again.refresh()
    #expect(server.requests.count == count)

    again.disconnect()
    #expect(again.state == .notSet && again.tools.isEmpty && again.connection == nil)
    await again.refresh()
    #expect(server.requests.count == count)
  }

  @Test func theDevicesAreLoadedAgainOnlyWhenAsked() async throws {
    let server = StubProtocol.Server { request, count in
      var reply = Self.serve(request)

      // From the second round of four requests on there is one more lamp.
      if count > 4, let data = reply.data, let text = String(data: data, encoding: .utf8) {
        reply.data = Data(text.replacing("Garage", with: "Gate").utf8)
      }

      return reply
    }
    let home = home(server)
    #expect(home.tools.isEmpty)
    await home.connect(address: "ha.local", token: "good")
    let count = server.requests.count
    await home.refresh()
    #expect(server.requests.count == count)

    let tool = try #require(home.tools.last)
    #expect(tool.name == "update_home_devices" && tool.risk(of: [:]) == .read)
    let answer = try await tool.run([:])
    #expect(answer == "Updated, 2 devices. New: Gate | cover. Gone: Garage | cover.")
    #expect(server.requests.count == count * 2)
  }

  @Test func anUpdateThatFailsKeepsTheOldList() async throws {
    let server = StubProtocol.Server { request, count in
      count > 4 ? .init(error: URLError(.cannotConnectToHost)) : Self.serve(request)
    }
    let home = home(server)
    await home.connect(address: "ha.local", token: "good")
    let devices = home.devices

    #expect(try await home.tools[2].run([:]).hasPrefix("Error:"))
    #expect(home.devices == devices && home.tools.count == 3)
  }

  @Test func keepsNothingWhenTheTokenIsWrong() async {
    let server = StubProtocol.Server { request, _ in Self.serve(request) }
    let home = home(server)
    await home.connect(address: "ha.local", token: "bad")

    #expect(home.state == .failed(.badToken))
    #expect(home.address.isEmpty)
  }

  @Test(arguments: [
    (StubProtocol.Reply(status: 404), HomeError.noServer),
    (StubProtocol.Reply(status: 500), .server("500")),
    (StubProtocol.Reply(error: URLError(.cannotConnectToHost)), .unreachable),
    (StubProtocol.Reply(body: "<html>"), .noServer),
    (StubProtocol.Reply(body: #"{"error":{"message":"No"}}"#), .server("No")),
  ])
  func explainsFailures(reply: StubProtocol.Reply, error: HomeError) async {
    let home = home(StubProtocol.Server { _, _ in reply })
    await home.connect(address: "ha.local", token: "good")

    #expect(home.state == .failed(error))
  }
}

struct HomeConfirmationTests {
  private static let done = #"{"speech":{},"response_type":"action_done","data":{"success":[],"failed":[]}}"#

  @Test func saysTheWordOfTheModel() {
    #expect(HomeConfirmation.text(["confirmation": "Открываю"], result: Self.done) == "Открываю.")
    #expect(HomeConfirmation.text(["confirmation": " Включила. "], result: Self.done) == "Включила.")
  }

  @Test(arguments: [
    "Error: no such device", "", "{}",
    #"{"response_type":"error","data":{"code":"no_valid_targets"}}"#,
    #"{"response_type":"query_answer","data":{"success":[],"failed":[]}}"#,
    #"{"response_type":"action_done","data":{"success":[],"failed":[{"name":"Lamp"}]}}"#,
  ])
  func isSilentWithoutAFullSuccess(result: String) {
    #expect(HomeConfirmation.text(["confirmation": "Открываю"], result: result) == nil)
  }

  @Test(arguments: ["", " . ", "Я включила свет на кухне", "Оченьдлинноесловокотороеникомуненужно"])
  func leavesOddWordsToTheModel(word: String) {
    #expect(HomeConfirmation.text(["confirmation": .string(word)], result: Self.done) == nil)
  }

  @Test func isAddedToTheArguments() {
    let schema: JSONValue = ["type": "object", "properties": ["name": ["type": "string"]], "required": ["name"]]
    let added = HomeConfirmation.added(to: schema)
    #expect(added["properties"]?["name"]?["type"]?.string == "string")
    #expect(added["properties"]?["confirmation"]?["type"]?.string == "string")
    #expect(added["required"] == ["name", "confirmation"])
    #expect(HomeConfirmation.added(to: ["type": "object"])["required"] == ["confirmation"])
  }

  @Test(arguments: [("да", true), ("Да, открывай!", true), ("да, и свет включи", false), ("", false)])
  func onlyAYesLeavesNothingForTheModel(text: String, isAll: Bool) { #expect(Consent.isAll(of: text) == isAll) }
}

/// The whole way of a command through a conversation.
struct QuickCommandTests {
  private struct Lamp: MiaTool {
    let name = "lamp"
    let summary = ""
    let parameters: JSONValue = [:]

    func risk(of input: JSONValue) -> ToolRisk { input["risky"] == nil ? .act : .confirm }

    func run(_ input: JSONValue) async throws -> String {
      input["broken"] == nil ? #"{"response_type":"action_done","data":{"failed":[]}}"# : "Error: no answer"
    }

    func confirmation(of input: JSONValue, result: String) -> String? { HomeConfirmation.text(input, result: result) }
  }

  private nonisolated static func calls(_ arguments: [String]) -> String {
    arguments.enumerated().map { index, text in
      let item: JSONValue = [
        "type": "response.output_item.done",
        "item": [
          "type": "function_call", "name": "lamp", "namespace": "home", "call_id": .string("c\(index)"),
          "arguments": .string(text),
        ],
      ]

      return "data: \((try? JSONEncoder().encode(item)).map { String(decoding: $0, as: UTF8.self) } ?? "")\n\n"
    }.joined() + #"data: {"type":"response.completed"}"# + "\n\n"
  }

  private nonisolated static let words =
    #"data: {"type":"response.output_text.delta","delta":"Слова модели."}"# + "\n\n"
    + #"data: {"type":"response.completed"}"# + "\n\n"

  /// Sends the messages one after another. The first request gets the calls, all later ones get words.
  private func talk(_ messages: [String], calls: [String]) async throws -> (answers: [String], requests: Int) {
    let server = StubProtocol.Server { _, count in .init(body: count == 1 ? Self.calls(calls) : Self.words) }
    let app = AppModel(
      store: try MemoryStore(registration: .test()), defaults: emptyDefaults(),
      session: StubProtocol.session(for: server), persona: Persona(folder: emptyFolder()), voiceFolder: emptyFolder(),
      container: Database.open(isStored: false), sorter: StubSorter())
    let runner = ToolRunner()
    runner.use { [ToolGroup(name: "home", summary: "", tools: [Lamp()])] }
    let conversation = Conversation(
      client: ResponsesClient(session: StubProtocol.session(for: server), account: app.account),
      settings: app.settings, log: app.log, persona: app.persona, speaker: app.speaker, tools: runner, home: app.home)
    let models = [Model(slug: "gpt-6-luna", displayName: "Luna", visibility: "list")]

    for message in messages {
      conversation.send(message, to: .fast, models: models, isSpoken: false)
      await conversation.finish()
    }

    #expect(conversation.messages.last?.status == .done)

    return (conversation.messages.filter { $0.role == .assistant }.map(\.text), server.requests.count)
  }

  @Test func aCommandTakesOneRequest() async throws {
    let result = try await talk(["Открой"], calls: [#"{"confirmation":"Открываю"}"#])
    #expect(result.answers == ["Открываю."] && result.requests == 1)
  }

  @Test func twoCommandsAreSaidOnceEach() async throws {
    let on = #"{"confirmation":"Включила"}"#
    let result = try await talk(["Включи и закрой"], calls: [on, on, #"{"confirmation":"Закрываю"}"#])
    #expect(result.answers == ["Включила. Закрываю."] && result.requests == 1)
  }

  @Test(arguments: [
    [#"{"confirmation":""}"#], [#"{"confirmation":"Включила","broken":1}"#],
    [#"{"confirmation":"Включила"}"#, #"{"confirmation":"Закрываю","broken":1}"#],
  ])
  func theModelAnswersWhenSomethingIsLeft(calls: [String]) async throws {
    let result = try await talk(["Включи"], calls: calls)
    #expect(result.answers == ["Слова модели."] && result.requests == 2)
  }

  @Test func aYesNeedsNoRequest() async throws {
    let result = try await talk(["Открой", "Да"], calls: [#"{"confirmation":"Открываю","risky":1}"#])
    #expect(result.answers == ["Слова модели.", "Открываю."] && result.requests == 2)
  }
}
