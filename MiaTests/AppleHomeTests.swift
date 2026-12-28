import Foundation
import Testing

@testable import Mia

private final class StubHome: AppleHomeAccess {
  var devices: [AppleDevice]
  var values: [String: Double] = [:]
  var isBroken = false
  private(set) var log: [String] = []

  init(_ devices: [AppleDevice]) { self.devices = devices }

  func value(_ property: AppleDevice.Property, of id: String) async throws -> Double? { values["\(id) \(property)"] }

  func set(_ property: AppleDevice.Property, to value: Double, of id: String) async throws {
    if isBroken { throw CocoaError(.featureUnsupported) }

    log.append("\(id) \(property) \(value)")
  }

  func run(scene id: String) async throws { log.append("run \(id)") }
}

private nonisolated func device(
  _ id: String, _ name: String, _ room: String?, _ kind: AppleDevice.Kind, _ properties: Set<AppleDevice.Property>,
  opens: Bool = false
) -> AppleDevice {
  AppleDevice(id: id, names: [name], room: room, kind: kind, properties: properties, opensHome: opens)
}

private nonisolated let home = [
  device("1", "Ceiling", "Кухня", .light, [.power, .brightness]), device("2", "Лента", "Кухня", .light, [.power]),
  device("3", "Night Light", "Bedroom", .light, [.power, .brightness]),
  device("4", "Чайник", "Кухня", .outlet, [.power]), device("5", "Front Door", "Hall", .lock, [.lock, .battery]),
  device("6", "Garage", nil, .garage, [.opening]), device("7", "Blinds", "Bedroom", .blinds, [.position]),
  device("8", "Climate Sensor", "Bedroom", .sensor, [.temperature, .humidity]),
  device("9", "Good Night", nil, .scene, []), device("10", "Welcome", nil, .scene, [], opens: true),
  device("11", "Gate relay", nil, .toggle, [.power]),
]

struct AppleMatcherTests {
  private func ids(_ wish: AppleWish) -> [String] {
    switch AppleMatcher.find(wish, in: home) {
    case .none: []
    case .found(let devices): devices.map(\.id)
    case .unclear(let devices): ["?"] + devices.map(\.id)
    }
  }

  @Test func findsByNameInAnyLanguageAndForm() {
    #expect(ids(AppleWish(.on, names: ["ночник", "night light"])) == ["3"])
    #expect(ids(AppleWish(.off, names: ["чайника"])) == ["4"])
    #expect(ids(AppleWish(.on, kind: .light, names: ["лента"], rooms: ["кухне", "kitchen"])) == ["2"])
    #expect(ids(AppleWish(.on, names: ["fridge"])).isEmpty)
    // Without a translation there is at least the kind.
    #expect(ids(AppleWish(.unlock, kind: .lock, names: ["входная дверь"])) == ["?", "5"])
    #expect(ids(AppleWish(.on, kind: .light, names: ["торшер"], rooms: ["bedroom"])) == ["?", "3"])
    #expect(ids(AppleWish(.on, names: ["лента"], rooms: ["bedroom"])).isEmpty)
  }

  @Test func aKindAndARoomMeanAllOfThem() {
    #expect(ids(AppleWish(.off, kind: .light, rooms: ["кухня", "kitchen"])) == ["1", "2"])
    #expect(ids(AppleWish(.off, kind: .light, isAll: true)) == ["1", "2", "3"])
    #expect(ids(AppleWish(.off, kind: .light)) == ["?", "1", "2", "3"])
    #expect(ids(AppleWish(.set, kind: .light, rooms: ["кухня"], property: .brightness, value: 30)) == ["1"])
  }

  @Test func waysIntoTheHouseNeedTheirOwnWord() {
    #expect(ids(AppleWish(.open, names: ["garage"])).isEmpty)
    #expect(ids(AppleWish(.open, kind: .garage)) == ["6"])
    #expect(ids(AppleWish(.open, names: ["blinds"])) == ["7"])
    #expect(ids(AppleWish(.unlock, names: ["front door"])) == ["5"])
    #expect(!ids(AppleWish(.off, isAll: true)).contains { ["5", "6", "9", "10"].contains($0) })
  }

  @Test func readsOnlyWhatIsThere() {
    #expect(ids(AppleWish(.read, rooms: ["bedroom"], property: .temperature)) == ["8"])
    #expect(ids(AppleWish(.read, kind: .climate, rooms: ["bedroom"], property: .temperature)) == ["8"])
    #expect(ids(AppleWish(.read, rooms: ["кухня"], property: .temperature)).isEmpty)
    #expect(ids(AppleWish(.scene, names: ["good night"])) == ["9"])
  }
}

struct AppleHomeToolTests {
  private func tool(_ home: StubHome, isInFront: Bool = true, choice: String? = nil) -> AppleHomeTool {
    AppleHomeTool(home: home, language: { .english }, isInFront: { isInFront }) { _, devices in
      devices.first { $0.id == choice }
    }
  }

  @Test func actsAndSaysSo() async throws {
    let stub = StubHome(home)
    let tool = tool(stub)

    #expect(try await tool.run(["action": "on", "names": ["night light"]]) == "Switched on.")
    #expect(try await tool.run(["action": "open", "kind": "garage"]) == "Opening.")
    #expect(try await tool.run(["action": "close", "kind": "garage"]) == "Closing.")
    #expect(try await tool.run(["action": "close", "names": ["blinds"]]) == "Closing.")
    #expect(try await tool.run(["action": "lock", "names": ["front door"]]) == "Locked.")
    #expect(try await tool.run(["action": "scene", "names": ["good night"]]) == "Done.")
    #expect(
      try await tool.run(["action": "set", "names": ["night light"], "property": "brightness", "value": 30]) == "Done.")
    #expect(
      stub.log == [
        "3 power 1.0", "6 opening 0.0", "6 opening 1.0", "7 position 0.0", "5 lock 1.0", "run 9", "3 brightness 30.0",
      ])
  }

  @Test func readsAloudInWords() async throws {
    let stub = StubHome(home)
    stub.values = ["8 temperature": 21.6, "6 opening": 1, "5 lock": 0]
    let tool = tool(stub)

    #expect(
      try await tool.run(["action": "read", "rooms": ["bedroom"], "property": "temperature"])
        == "Bedroom, Climate Sensor: temperature twenty-two.")
    #expect(try await tool.run(["action": "read", "kind": "garage"]) == "Garage: closed.")
    #expect(try await tool.run(["action": "read", "names": ["front door"]]) == "Hall, Front Door: not locked.")
  }

  @Test func asksWhenSeveralFitUnlessTheLocalModelKnows() async throws {
    let stub = StubHome(home)
    let said = try await tool(stub).run(["action": "off", "kind": "light"])
    #expect(said.contains("Ceiling") && said.contains("Night Light") && stub.log.isEmpty)

    #expect(try await tool(stub, choice: "2").run(["action": "off", "kind": "light"]) == "Switched off.")
    #expect(stub.log == ["2 power 0.0"])
  }

  @Test func theLocalModelCountsOnlyWhenItIsSureAndNeverForLocks() async throws {
    #expect(LocalChooser.single([2], of: home)?.id == "2")
    #expect(LocalChooser.single([1, 2], of: home) == nil && LocalChooser.single([], of: home) == nil)
    #expect(LocalChooser.single([0], of: home) == nil && LocalChooser.single([99], of: home) == nil)

    let stub = StubHome(home + [device("12", "Back Door", "Hall", .lock, [.lock])])
    let said = try await tool(stub, choice: "12").run(["action": "unlock", "kind": "lock"])
    #expect(said.contains("Front Door") && said.contains("Back Door") && stub.log.isEmpty)
  }

  @Test func opensNothingByAccident() async throws {
    let stub = StubHome(home)
    let tool = tool(stub)

    #expect(tool.risk(of: ["action": "unlock", "names": ["front"]]) == .confirm)
    #expect(tool.risk(of: ["action": "open", "kind": "door"]) == .confirm)
    #expect(tool.risk(of: ["action": "on", "names": ["gate"]]) == .confirm)
    #expect(tool.risk(of: ["action": "open", "kind": "garage"]) == .act)
    #expect(tool.risk(of: ["action": "off", "kind": "light"]) == .act)
    #expect(tool.risk(of: ["action": "read"]) == .read)

    // The words did not say what it is, and a scene may hide it.
    #expect(try await tool.run(["action": "on", "names": ["relay"]]).contains("Gate relay"))
    #expect(try await tool.run(["action": "scene", "names": ["welcome"]]).contains("opens the house"))
    #expect(stub.log.isEmpty)
  }

  @Test func saysWhyNothingHappened() async throws {
    let texts = Strings.Speech(.english)
    let stub = StubHome(home)
    #expect(try await tool(stub).run(["action": "on", "names": ["fridge"]]) == texts.appleNone)
    #expect(try await tool(stub).run(["action": "dance"]) == texts.appleFailed)

    stub.isBroken = true
    #expect(try await tool(stub).run(["action": "on", "names": ["night light"]]) == texts.appleFailed)
    #expect(
      try await tool(stub, isInFront: false).run(["action": "on", "names": ["night light"]]) == texts.appleOpenMe)
  }
}

/// The licence of HomeKit and the wish of the owner: nothing from Apple Home may leave the phone.
struct AppleHomePrivacyTests {
  private nonisolated static func call(_ arguments: String) -> String {
    let item: JSONValue = [
      "type": "response.output_item.done",
      "item": ["type": "function_call", "name": "apple_home", "call_id": "c1", "arguments": .string(arguments)],
    ]
    let json = (try? JSONEncoder().encode(item)).map { String(decoding: $0, as: UTF8.self) } ?? ""

    return "data: \(json)\n\ndata: {\"type\":\"response.completed\"}\n\n"
  }

  private nonisolated static let text =
    "data: {\"type\":\"response.output_text.delta\",\"delta\":\"Hi.\"}\n\ndata: {\"type\":\"response.completed\"}\n\n"

  private func conversation(_ server: StubProtocol.Server, _ stub: StubHome) throws -> (AppModel, Conversation) {
    let app = AppModel(
      store: try MemoryStore(registration: .test()), defaults: emptyDefaults(),
      session: StubProtocol.session(for: server), persona: Persona(folder: emptyFolder()), voiceFolder: emptyFolder(),
      container: Database.open(isStored: false), sorter: StubSorter())
    let tool = AppleHomeTool(home: stub, language: { .english }, isInFront: { true }) { _, _ in nil }
    let runner = ToolRunner()
    runner.use { [ToolGroup(name: "home", summary: "", tools: [tool])] }

    return (
      app,
      Conversation(
        client: app.brain, settings: app.settings, log: app.log, persona: app.persona, speaker: StubSpeaker(),
        tools: runner, home: app.home)
    )
  }

  private static let models = [Model(slug: "gpt-6-luna", displayName: "Luna", visibility: "list")]

  private func isClean(_ server: StubProtocol.Server) -> Bool {
    let secrets = home.flatMap { $0.names + [$0.room].compactMap(\.self) } + ["twenty-two", "21.6"]

    return server.requests.allSatisfy { request in !secrets.contains { request.body.contains($0) } }
  }

  @Test func neitherNamesNorValuesAreSentNowOrLater() async throws {
    let stub = StubHome(home)
    stub.values = ["8 temperature": 21.6]
    let server = StubProtocol.Server { _, count in
      .init(
        body: count == 1
          ? Self.call(#"{"action":"read","property":"temperature"}"#)
          : count == 2 ? Self.call(#"{"action":"off","kind":"light"}"#) : Self.text)
    }
    let (app, conversation) = try conversation(server, stub)

    conversation.send("how warm is it?", to: .fast, models: Self.models)
    await conversation.finish()
    #expect(conversation.messages.last?.text.contains("temperature twenty-two") == true)
    #expect(conversation.messages.last?.status == .done && server.requests.count == 1)

    // Several fit, and the list of names is said, not sent.
    conversation.send("light off", to: .fast, models: Self.models)
    await conversation.finish()
    #expect(conversation.messages.last?.text.contains("Night Light") == true)

    conversation.send("hi", to: .fast, models: Self.models)
    await conversation.finish()
    #expect(server.requests.count == 3 && conversation.messages.last?.text == "Hi.")
    #expect(server.requests.last?.body.contains(Strings.Speech(.english).appleShared) == true)
    #expect(isClean(server))
    #expect(app.log.entries.allSatisfy { $0.isSuccess })
  }

  @Test func aYesUnlocksAndTheModelLearnsNothing() async throws {
    let stub = StubHome(home)
    let server = StubProtocol.Server { _, count in
      .init(body: count == 1 ? Self.call(#"{"action":"unlock","names":["front"]}"#) : Self.text)
    }
    let (_, conversation) = try conversation(server, stub)
    conversation.send("unlock the front", to: .fast, models: Self.models)
    await conversation.finish()
    #expect(stub.log.isEmpty)

    conversation.send("yes", to: .fast, models: Self.models)
    await conversation.finish()
    #expect(stub.log == ["5 lock 0.0"])
    #expect(conversation.messages.last?.text == "Unlocked.")
    #expect(server.requests.count == 2 && isClean(server))
  }

  @Test func aMixedAnswerKeepsOnlyTheSecretPart() {
    var message = ChatMessage(role: .assistant, text: "One. ")
    message.add(secret: "Kitchen is on. ", instead: "Done. ")
    message.add("Two.")

    #expect(message.text == "One. Kitchen is on. Two.")
    #expect(message.forModel == "One. Done. Two.")
  }
}

/// One system at a time runs the home. Apple Home itself is never started here, it would ask for access.
struct HomeServiceTests {
  private final class StubProvider: HomeProvider {
    let id = "apple"
    let title = ""
    let tools: [any MiaTool] = []
    let prompt = "P"
    let hints = ["H"]
    private(set) var log: [String] = []
    func start() { log.append("start") }
    func stop() { log.append("stop") }
    func refresh() async { log.append("refresh") }
  }

  private func service(_ defaults: UserDefaults, _ apple: StubProvider) -> HomeService {
    HomeService(
      homeAssistant: HomeAssistant(store: MemoryStore(), defaults: defaults, session: WebSession { .shared }), others: [apple],
      defaults: defaults)
  }

  @Test func onlyTheChosenOneIsInUse() async {
    let name = UUID().uuidString
    let apple = StubProvider()
    let home = service(emptyDefaults(name), apple)
    #expect(home.current === home.homeAssistant && home.prompt.isEmpty)

    home.use("apple")
    home.use("apple")
    await home.refresh()
    #expect(home.prompt == "P" && home.hints == ["H"] && apple.log == ["start", "refresh"])

    // The choice is kept, and starting is left to the launch of the app.
    let other = StubProvider()
    let again = service(emptyDefaults(name), other)
    #expect(again.current === other && other.log.isEmpty)

    home.use("homeAssistant")
    home.use("nonsense")
    #expect(home.current === home.homeAssistant && apple.log.last == "stop")
  }

  @Test func anAppleHomeThatIsOffOffersNothing() {
    let apple = AppleHome { .english }

    #expect(apple.tools.isEmpty && apple.prompt.isEmpty && apple.hints.isEmpty)
    #expect(
      Instructions.text(persona: "", home: apple.prompt, language: .russian, now: .now).contains(Instructions.noHome))
  }
}
