/// «Выключи вентилятор» needs no model: the words name one device and what to do with it. Everything that is not exactly
/// that goes to the model.
nonisolated struct HomeCommand: Equatable, Sendable {
  enum Action: Equatable, Sendable {
    case on, off, open, close

    /// Home Assistant opens and closes with the same two tools.
    var tool: String { self == .on || self == .open ? "HassTurnOn" : "HassTurnOff" }
  }

  let action: Action
  /// The first name, the one Home Assistant knows for sure.
  let name: String
  let domain: String

  // MARK: - Interface

  /// `devices` is the list for the model: "Names, separated by commas | kind | room".
  init?(_ text: String, devices: String) {
    guard !text.hasSuffix("?"), let (action, target) = Self.wish(in: text) else { return nil }

    self.init(action, target, devices: devices)
  }

  /// `target` is the name of the device, word by word.
  init?(_ action: Action, _ target: [String], devices: String) {
    let target = target.filter { !Self.fillers.contains($0) }

    guard !target.isEmpty else { return nil }

    let able = devices.split(separator: "\n").compactMap(Device.init).filter { Self.isAble($0, action) }
    let exact = able.filter { $0.names.contains(target) }
    let similar = exact.isEmpty ? able.filter { $0.names.contains { Self.isSame($0, target) } } : exact
    let found = similar.isEmpty ? Self.only(target, able) : similar

    guard found.count == 1, let device = found.first else { return nil }

    self.action = action
    name = device.name
    domain = device.domain
  }

  /// What a single word of a request asks for.
  static func action(_ word: String) -> Action? { verbs[word] ?? switches[word] }

  static let commandWords = Set(verbs.keys).union(switches.keys).union(["turn", "switch"])

  // MARK: - Private

  private static let switches: [String: Action] = ["on": .on, "off": .off]

  private struct Device {
    let name: String
    let names: [[String]]
    let domain: String

    init?(_ line: Substring) {
      let parts = line.split(separator: "|").map { $0.trimmingCharacters(in: .whitespaces) }

      guard parts.count >= 2, let first = parts[0].split(separator: ",").first else { return nil }

      name = first.trimmingCharacters(in: .whitespaces.union(["'", "\""]))
      names = parts[0].split(separator: ",").map { AppleMatcher.words(String($0)) }.filter { !$0.isEmpty }
      domain = parts[1]
    }
  }

  private static let verbs: [String: Action] = [
    "включи": .on, "включить": .on, "зажги": .on, "выключи": .off, "выключить": .off, "погаси": .off, "потуши": .off,
    "открой": .open, "открыть": .open, "закрой": .close, "закрыть": .close, "open": .open, "close": .close,
  ]
  private static let fillers: Set = [
    "мия", "пожалуйста", "ну", "а", "мне", "сейчас", "теперь", "обратно", "снова", "опять", "mia", "hey", "please",
    "the", "my", "now", "again", "back",
  ]
  /// What a device is called when there is only one of its kind.
  private static let kinds: [(domain: String, words: [String])] = [
    ("fan", ["вентилятор", "fan"]), ("light", ["свет", "лампа", "light", "lamp"]),
    ("humidifier", ["увлажнитель", "humidifier"]), ("cover", ["шторы", "жалюзи", "blinds", "curtains"]),
    ("cover", ["гараж", "garage"]),
  ]

  private static func wish(in text: String) -> (Action, [String])? {
    var words = AppleMatcher.words(text).filter { !fillers.contains($0) }

    guard let first = words.first else { return nil }

    words.removeFirst()

    if let action = verbs[first] { return (action, words) }

    // "Turn off the fan" and "turn the fan off".
    guard ["turn", "switch"].contains(first), let index = words.firstIndex(where: { $0 == "on" || $0 == "off" }),
      index == 0 || index == words.count - 1
    else { return nil }

    return (words.remove(at: index) == "on" ? .on : .off, words)
  }

  private static func isAble(_ device: Device, _ action: Action) -> Bool {
    switch action {
    case .on, .off: ["light", "fan", "switch", "media_player", "humidifier"].contains(device.domain)
    case .open, .close: device.domain == "cover"
    }
  }

  /// The same words in any order and in any grammatical form, none missing and none left over.
  private static func isSame(_ name: [String], _ target: [String]) -> Bool {
    name.count == target.count && name.allSatisfy { own in target.contains { isSame(own, $0) } }
      && target.allSatisfy { word in name.contains { isSame($0, word) } }
  }

  /// "Lamp 1" is not "Lamp 2".
  private static func isSame(_ one: String, _ other: String) -> Bool {
    let hasNumber = (one + other).contains(where: \.isNumber)

    return hasNumber ? one == other : AppleMatcher.isSame(one, other)
  }

  private static func only(_ target: [String], _ devices: [Device]) -> [Device] {
    guard target.count == 1, let word = target.first,
      let kind = kinds.first(where: { $0.words.contains { isSame($0, word) } })
    else { return [] }

    let found = devices.filter { $0.domain == kind.domain }

    // A garage door opens and closes like blinds, so here the name has to tell.
    return kind.domain == "cover"
      ? found.filter { device in device.names.joined().contains { own in kind.words.contains { isSame($0, own) } } }
      : found
  }
}
