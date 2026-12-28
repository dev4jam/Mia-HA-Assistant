import Foundation
import Observation

/// The connection to Home Assistant: its tools and the names of the devices.
@Observable
final class HomeAssistant: HomeProvider {
  enum State: Equatable {
    case notSet
    case connecting
    case ready(tools: Int)
    case failed(HomeError)
  }

  // MARK: - Properties

  private(set) var state = State.notSet
  /// What the model is told about the home: names, kinds and rooms, without states.
  private(set) var devices = ""
  private var loaded: [any MiaTool] = []
  private(set) var connection: HomeConnection?

  /// The list can be updated by voice also when loading it has failed before.
  var tools: [any MiaTool] { address.isEmpty ? [] : loaded + [UpdateDevicesTool(home: self)] }
  var address: String { defaults.string(forKey: "homeAddress") ?? "" }

  @ObservationIgnored private let store: SecretStore
  @ObservationIgnored private let defaults: UserDefaults
  @ObservationIgnored private let session: WebSession
  @ObservationIgnored private var lastLoad = Date.distantPast

  private static let tokenName = "homeToken"
  /// The list is loaded once a day, or when user asks for it.
  private static let freshness: TimeInterval = 86_400

  // MARK: - Initialization

  init(store: SecretStore, defaults: UserDefaults, session: WebSession) {
    self.store = store
    self.defaults = defaults
    self.session = session
  }

  // MARK: - HomeProvider

  let id = "homeAssistant"
  let title = "Home Assistant"

  var prompt: String { devices.isEmpty ? "" : "Devices as names | kind | room:\n" + devices }

  var hints: [String] {
    devices.split(separator: "\n").flatMap { line in
      line.prefix { $0 != "|" }.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
    }.filter { !$0.isEmpty }
  }

  func start() { Task { await refresh() } }

  func stop() {}

  func refresh() async { await refresh(force: false) }

  /// Runs through the same rules as a call of the model. What needs a yes is left to the model.
  func command(in text: String, _ language: ConversationLanguage) -> ToolCall? {
    HomeCommand(text, devices: devices).flatMap { call(for: $0, language) }
  }

  func command(_ action: HomeCommand.Action, _ target: [String], _ language: ConversationLanguage) -> ToolCall? {
    HomeCommand(action, target, devices: devices).flatMap { call(for: $0, language) }
  }

  private func call(for command: HomeCommand, _ language: ConversationLanguage) -> ToolCall? {
    guard
      let tool = loaded.first(where: { HomeTool.shortName($0.name) == command.action.tool })
    else { return nil }

    let input: JSONValue = [
      "name": .string(command.name), "domain": [.string(command.domain)],
      SpokenConfirmation.key: .string(Strings.Speech(language).homeCommand(command.action)),
    ]

    guard tool.risk(of: input) == .act, let arguments = try? JSONEncoder().encode(input) else { return nil }

    return ToolCall(
      id: "call_\(UUID().uuidString)", group: "home", name: tool.name,
      arguments: String(decoding: arguments, as: UTF8.self))
  }

  func warm() async {
    guard let base = connection?.base else { return }

    await session.warm(base.appending(path: "manifest.json"))
  }

  // MARK: - Interface

  /// Tries the address and the token, and keeps them only when they work.
  func connect(address: String, token: String) async {
    guard let base = Self.base(from: address) else {
      state = .failed(.badAddress)

      return
    }

    let token = token.trimmingCharacters(in: .whitespacesAndNewlines)

    guard await load(base, token) else { return }

    do {
      try store.save(Data(token.utf8), as: Self.tokenName)
      defaults.set(base.absoluteString, forKey: "homeAddress")
    } catch {
      state = .failed(.notSaved)
    }
  }

  /// Connects with the saved address when there is one and the last answer is old.
  func refresh(force: Bool) async {
    guard state != .connecting, let base = Self.base(from: address), let token = savedToken else { return }

    if !force, case .ready = state, Date.now.timeIntervalSince(lastLoad) < Self.freshness { return }

    _ = await load(base, token)
  }

  func disconnect() {
    try? store.save(Data(), as: Self.tokenName)
    defaults.removeObject(forKey: "homeAddress")
    loaded = []
    connection = nil
    devices = ""
    state = .notSet
  }

  /// "homeassistant.local" becomes "http://homeassistant.local:8123".
  nonisolated static func base(from address: String) -> URL? {
    var text = address.trimmingCharacters(in: .whitespacesAndNewlines)

    guard !text.isEmpty else { return nil }

    let hasScheme = text.contains("://")

    if !hasScheme { text = "http://" + text }

    guard var parts = URLComponents(string: text), parts.scheme == "http" || parts.scheme == "https",
      let host = parts.host, !host.isEmpty
    else { return nil }

    if !hasScheme, parts.port == nil { parts.port = 8_123 }

    parts.path = ""
    parts.query = nil
    parts.fragment = nil

    return parts.url
  }

  // MARK: - Private

  private var savedToken: String? {
    (try? store.load(Self.tokenName)).map { String(decoding: $0, as: UTF8.self) }.flatMap { $0.isEmpty ? nil : $0 }
  }

  private func load(_ base: URL, _ token: String) async -> Bool {
    let hadTools = !loaded.isEmpty

    if !hadTools { state = .connecting }

    let client = MCPClient(endpoint: base.appending(path: "api/mcp/assist"), token: token, session: session)

    do {
      let found = try await client.tools().filter { !HomeTool.unused.contains(HomeTool.shortName($0.name)) }
      let context = found.first { HomeTool.shortName($0.name) == "GetLiveContext" }
      let overview = if let context { try await client.call(context.name, [:]) } else { "" }
      devices = HomeDevices.list(from: overview)
      loaded = found.map { HomeTool(client: client, tool: $0) }
      connection = HomeConnection(base: base, request: HomeRequest(session: session, token: token))
      state = .ready(tools: loaded.count)
      lastLoad = .now

      return true
    } catch {
      state = .failed(error)

      return false
    }
  }
}

/// A tool of Home Assistant, with the app's own rule about what needs a yes.
nonisolated struct HomeTool: MiaTool {
  /// The app knows the time, and a broadcast would only talk to other speakers.
  static let unused: Set = ["GetDateTime", "broadcast"]

  let client: MCPClient
  let tool: MCPClient.Tool

  var name: String { tool.name }
  var summary: String { tool.summary }
  var parameters: JSONValue { tool.isReadOnly ? tool.parameters : HomeConfirmation.added(to: tool.parameters) }

  func risk(of input: JSONValue) -> ToolRisk {
    if tool.isReadOnly { return .read }

    return HomeRisk.needsYes(Self.shortName(tool.name), input) ? .confirm : .act
  }

  func run(_ input: JSONValue) async throws -> String {
    try await client.call(tool.name, input.setting(SpokenConfirmation.key, to: nil))
  }

  func confirmation(of input: JSONValue, result: String) -> String? { HomeConfirmation.text(input, result: result) }

  /// "intent__HassTurnOn" is "HassTurnOn". Older servers send the short name.
  static func shortName(_ name: String) -> String {
    name.range(of: "__", options: .backwards).map { String(name[$0.upperBound...]) } ?? name
  }
}

/// Loads the devices anew when user asks for it.
nonisolated struct UpdateDevicesTool: MiaTool {
  let home: HomeAssistant

  let name = "update_home_devices"
  let summary = """
    Loads the list of devices from Home Assistant anew. Only when user asks to update the devices or the home. New \
    devices can be used from the next message on.
    """
  let parameters: JSONValue = ["type": "object", "properties": [:], "additionalProperties": false]

  func risk(of input: JSONValue) -> ToolRisk { .read }

  func run(_ input: JSONValue) async throws -> String {
    let old = await Set(home.devices.split(separator: "\n"))
    await home.refresh(force: true)

    guard case .ready = await home.state else { return "Error: Home Assistant does not answer. The old list stays." }

    let new = await Set(home.devices.split(separator: "\n"))
    let added = new.subtracting(old).sorted().joined(separator: "; ")
    let gone = old.subtracting(new).sorted().joined(separator: "; ")

    return
      "Updated, \(new.count) devices. New: \(added.isEmpty ? "none" : added). Gone: \(gone.isEmpty ? "none" : gone)."
  }
}

/// The word said after a home command. Home Assistant never sees this argument.
nonisolated enum HomeConfirmation {
  private static let schema = SpokenConfirmation.schema(
    """
    The one word said aloud when this has worked, see the rule about home commands. With several commands every call \
    gets the word of its own command, and all calls go out together. Leave it empty only when user also asked a \
    question that you still have to answer in words.
    """)

  static func added(to parameters: JSONValue) -> JSONValue {
    let properties = (parameters["properties"] ?? [:]).setting(SpokenConfirmation.key, to: schema)
    let required = (parameters["required"]?.array ?? []) + [.string(SpokenConfirmation.key)]

    return parameters.setting("properties", to: properties).setting("required", to: .array(required))
  }

  /// `nil` unless Home Assistant reports a full success and the word is short.
  static func text(_ input: JSONValue, result: String) -> String? {
    guard let answer = JSONValue(json: result), answer["response_type"]?.string == "action_done",
      answer["data"]?["failed"]?.array?.isEmpty ?? true
    else { return nil }

    return SpokenConfirmation.text(input, maxWords: 3, maxLength: 30)
  }
}

/// Opening the way into the house needs a yes. Closing and locking do not, and neither does the garage.
nonisolated enum HomeRisk {
  private static let entrances = ["gate", "door", "ворот", "калитк", "двер"]
  private static let free = ["garage", "гараж"]
  private static let locks = ["lock", "замок", "замк"]
  private static let harmless: Set = [
    "light", "fan", "media_player", "climate", "vacuum", "humidifier", "scene", "todo", "sensor", "binary_sensor",
  ]

  static func needsYes(_ tool: String, _ input: JSONValue) -> Bool {
    let domains = input["domain"]?.strings.map { $0.lowercased() } ?? []

    if !domains.isEmpty, domains.allSatisfy(harmless.contains) { return false }

    let target = ["name", "area", "floor", "device_class", "domain"]
      .flatMap { input[$0]?.strings ?? [] }.joined(separator: " ").lowercased()
    let isEntrance = entrances.contains(where: target.contains)
    let isLock = locks.contains(where: target.contains)

    if !isLock, free.contains(where: target.contains) { return false }

    let hasName = !(input["name"]?.string ?? "").isEmpty
    // "Everything in the room" may include a door.
    let isBroad = !hasName && (domains.isEmpty || domains.contains("cover") || domains.contains("lock"))

    switch tool {
    case "HassTurnOn": return (isEntrance && !isLock) || isBroad
    case "HassTurnOff": return isLock || (isBroad && domains.contains("lock"))
    case "HassToggle", "HassOpenCover": return isEntrance || isLock || isBroad
    case "HassSetPosition":
      let isClosing = input["position"]?.number == 0

      return !isClosing && (isEntrance || isBroad)
    default: return false
    }
  }
}

/// Makes a short list of names from the overview that Home Assistant gives.
nonisolated enum HomeDevices {
  static func list(from overview: String) -> String {
    let text = JSONValue(json: overview)?["result"]?.string ?? overview
    var lines: [String] = []

    for block in text.components(separatedBy: "\n- names: ").dropFirst() {
      let rows = block.split(separator: "\n").map(String.init)

      guard let names = rows.first else { continue }

      let domain = value("domain", in: rows)
      let area = value("areas", in: rows)
      lines.append([names, domain, area].compactMap(\.self).joined(separator: " | "))
    }

    return lines.joined(separator: "\n")
  }

  private static func value(_ key: String, in rows: [String]) -> String? {
    rows.first { $0.hasPrefix("  \(key): ") }.map { String($0.dropFirst(key.count + 4)) }
  }
}
