import Foundation
import Testing

@testable import Mia

struct HomeCommandTests {
  private static let devices = """
    Tower Fan, вентилятор. | fan | Living Room
    Kitchen Light, свет на кухне., кухонный свет. | light
    Garden Light, свет в саду. | light
    Lamp 1 | light
    Lamp 2 | light
    Projector, проектор. | media_player | Living Room
    Projector | media_player
    Garage Opener, гараж. | cover
    Window Blinds, шторы. | cover
    Robot, пылесос. | vacuum
    Front Lock, замок. | lock
    'Scene: Night Mode' | switch
    """

  @Test(arguments: [
    ("выключи вентилятор.", HomeCommand.Action.off, "Tower Fan"),
    ("Мия, включи, пожалуйста, вентилятор", .on, "Tower Fan"),
    ("Выключить свет на кухне", .off, "Kitchen Light"),
    ("Включи кухонный свет.", .on, "Kitchen Light"),
    ("Погаси свет в саду!", .off, "Garden Light"),
    ("Turn off the fan.", .off, "Tower Fan"),
    ("Turn the kitchen light on, please", .on, "Kitchen Light"),
    ("switch on lamp 2", .on, "Lamp 2"),
    ("Включи проектор", .on, "Projector"),
    ("Открой гараж.", .open, "Garage Opener"),
    ("Теперь включи вентилятор обратно", .on, "Tower Fan"),
    ("Закрой шторы", .close, "Window Blinds"),
    ("turn on scene night mode", .on, "Scene: Night Mode"),
  ])
  func findsTheOneDevice(text: String, action: HomeCommand.Action, name: String) {
    let command = HomeCommand(text, devices: Self.devices)
    #expect(command?.action == action && command?.name == name)
  }

  @Test(arguments: [
    // Not one device.
    "Выключи свет", "Turn on the lamp", "Turn on the projector", "Выключи всё", "Выключи свет на кухне и вентилятор",
    // More than on and off.
    "Выключи вентилятор через десять минут", "Включи вентилятор на полную", "Не выключай вентилятор",
    "Выключи вентилятор?", "Ты выключила вентилятор", "Вентилятор", "Выключи", "Включи музыку",
    // Other rules hold for these.
    "Включи пылесос", "Открой замок", "Включи гараж", "Открой вентилятор", "", "...",
  ])
  func leavesTheRestToTheModel(text: String) { #expect(HomeCommand(text, devices: Self.devices) == nil) }

  /// The only thing that opens and closes is not always what was meant.
  @Test func aGarageIsNoBlinds() {
    let garage = "Garage Opener, гараж. | cover"
    #expect(HomeCommand("Закрой шторы", devices: garage) == nil)
    #expect(HomeCommand("Close the blinds", devices: garage + "\nWindow Blinds | cover")?.name == "Window Blinds")
    #expect(
      HomeCommand("Open the garage", devices: "Garage Opener | cover\nWindow Blinds | cover")?.name == "Garage Opener")
  }

  /// One of them is called a light, but all of them are.
  @Test func oneOfSeveralLightsIsNotGuessed() {
    #expect(HomeCommand("Выключи свет", devices: "Kitchen Light | light\nStrip | light") == nil)
  }

  // MARK: - The whole way

  @Test func aCommandNeedsNoModel() async throws {
    let (answer, server) = try await ask("Выключи лампу", works: true)

    #expect(answer == "Выключила.")
    #expect(server.requests.allSatisfy { $0.url.hasPrefix("http://ha.local") })
    let sent = try #require(server.requests.last.flatMap { JSONValue(json: $0.body) }?["params"])
    #expect(sent["name"] == "intent__HassTurnOff" && sent["arguments"] == ["name": "Lamp", "domain": ["light"]])
  }

  @Test func aFailedCommandIsExplainedByTheModel() async throws {
    let (answer, server) = try await ask("Выключи лампу", works: false)

    #expect(answer == "Не вышло.")
    let question = try #require(server.requests.last)
    #expect(question.url.hasSuffix("/responses") && question.body.contains("no such light"))
  }

  @Test func anEntranceIsLeftToTheModel() async throws {
    let (answer, server) = try await ask("Открой ворота", works: true)

    #expect(answer == "Не вышло." && server.requests.last?.url.hasSuffix("/responses") == true)
  }

  private func ask(_ text: String, works: Bool) async throws -> (String?, StubProtocol.Server) {
    let server = StubProtocol.Server { request, _ in Self.serve(request, works: works) }
    let app = AppModel(
      store: try MemoryStore(registration: .test()), defaults: emptyDefaults(),
      session: StubProtocol.session(for: server), persona: Persona(folder: emptyFolder()), voiceFolder: emptyFolder(),
      container: Database.open(isStored: false), sorter: StubSorter())
    app.settings.speaksTypedAnswers = false
    await app.home.homeAssistant.connect(address: "ha.local", token: "good")
    app.conversation.send(
      text, to: .fast, models: [Model(slug: "gpt-6-luna", displayName: "Luna", visibility: "list")])
    await app.conversation.finish()

    return (app.conversation.messages.last?.text, server)
  }

  private nonisolated static func serve(_ request: StubProtocol.Request, works: Bool) -> StubProtocol.Reply {
    guard request.url.hasPrefix("http://ha.local") else {
      return .init(
        body: #"data: {"type":"response.output_text.delta","delta":"Не вышло."}"# + "\n\n"
          + #"data: {"type":"response.completed"}"# + "\n\n")
    }

    let body = JSONValue(json: request.body)

    switch body?["method"]?.string {
    case "initialize": return .init(body: #"{"jsonrpc":"2.0","id":1,"result":{}}"#)
    case "tools/list":
      return .init(
        body: #"""
          {"jsonrpc":"2.0","id":1,"result":{"tools":[\#
          {"name":"homeassistant__GetLiveContext","annotations":{"readOnlyHint":true}},\#
          {"name":"intent__HassTurnOn"},{"name":"intent__HassTurnOff"}]}}
          """#)
    case "tools/call":
      let isOverview = body?["params"]?["name"]?.string == "homeassistant__GetLiveContext"
      let list = "Overview\n- names: Lamp, лампа.\n  domain: light\n- names: Gate, ворота.\n  domain: cover\n"
      let text =
        if isOverview { list } else if works { #"{"response_type":"action_done","data":{"failed":[]}}"# } else {
          "no such light"
        }
      let answer: JSONValue = [
        "result": ["isError": .bool(!isOverview && !works), "content": [["text": .string(text)]]]
      ]

      return .init(data: try? JSONEncoder().encode(answer))
    default: return .init(status: 202)
    }
  }

  @Test func withoutDevicesThereIsNoCommand() { #expect(HomeCommand("выключи вентилятор", devices: "") == nil) }
}

#if DEBUG
  struct TraceTests {
    private let file = emptyFolder().appendingPathExtension("log")

    @Test func writesLinesAndHidesKeys() throws {
      let trace = TraceFile(file: file)
      trace.add("a", "one\ntwo")
      trace.add("b", "Authorization: Bearer abcdefghijkl123, sk-abcdefghijkl123 and eyJhbGciOiJSUzI1NiJ9.eyJz.x")
      trace.flush()
      let lines = try String(contentsOf: file, encoding: .utf8).split(separator: "\n")

      #expect(lines.count == 2 && lines[0].hasSuffix("[a] one ⏎ two"))
      #expect(lines[1].hasSuffix("Authorization: Bearer ***, sk-*** and eyJ***"))
    }

    @Test func startsANewFileWhenTheOldOneIsFull() throws {
      let trace = TraceFile(file: file, limit: 150)

      for number in 0..<4 { trace.add("a", "\(number) " + String(repeating: "x", count: 80)) }

      trace.flush()

      #expect(try String(contentsOf: trace.older, encoding: .utf8).contains("[a] 0"))
      #expect(try String(contentsOf: file, encoding: .utf8).contains("[a] 3"))
    }
  }
#endif
