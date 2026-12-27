import Foundation

/// Apple Home without giving it away: the model in the cloud passes on what the user said, the phone finds the device,
/// acts and says the result itself. The licence of HomeKit does not let its data leave the device.
nonisolated struct AppleHomeTool: MiaTool {
  let home: any AppleHomeAccess & Sendable
  let language: @MainActor @Sendable () -> ConversationLanguage
  /// HomeKit answers only an app that is on the screen.
  let isInFront: @MainActor @Sendable () -> Bool
  /// Picks one of several devices that fit.
  var choose: @Sendable (String, [AppleDevice]) async -> AppleDevice? = LocalChooser.choose

  let name = "apple_home"
  let staysOnDevice = true
  let summary = """
    Controls and reads the devices at home. You cannot see them: this device finds the right one, acts and tells user \
    the result itself, so after this call you have nothing to add. Take everything from the words of user, never guess \
    a device.
    """
  let parameters: JSONValue = [
    "type": "object",
    "properties": [
      "request": ["type": "string", "description": "The request in the words of user"],
      "action": ["type": "string", "enum": .array(AppleWish.Action.allCases.map { .string($0.rawValue) })],
      "kind": [
        "type": "string", "enum": .array(AppleDevice.Kind.allCases.map { .string($0.rawValue) }),
        "description": "Only when user names a kind of device. Heating and air conditioning are climate",
      ],
      "names": [
        "type": "array", "items": ["type": "string"],
        "description": """
        The own name of the device or scene, in the basic form, in Russian and in English: «ночник», "night light". \
        Always give both languages. Empty when user only said a kind and a room
        """,
      ],
      "rooms": [
        "type": "array", "items": ["type": "string"],
        "description":
          "The room, in the basic form, always in Russian and in English: «кухня», «kitchen». Empty without a room",
      ],
      "property": [
        "type": "string", "enum": .array(AppleDevice.Property.allCases.map { .string($0.rawValue) }),
        "description": "For set and read. To heat to some degrees is set with temperature",
      ],
      "value": ["type": "number", "description": "For set: percent or degrees Celsius"],
      "all": ["type": "boolean", "description": "User said all or everything"],
    ],
    "required": ["request", "action", "names", "rooms"], "additionalProperties": false,
  ]

  /// Known before the device is, so it goes by the words. `run` never does more than these words allow.
  func risk(of input: JSONValue) -> ToolRisk {
    guard let wish = AppleWish(input), wish.action != .read else { return .read }

    return Self.needsYes(wish) ? .confirm : .act
  }

  /// The text for the user. It is never sent to a model.
  func run(_ input: JSONValue) async throws -> String { await answer(input) }

  // MARK: - Private

  private static func needsYes(_ wish: AppleWish) -> Bool {
    switch wish.action {
    case .unlock: true
    case .open: wish.kind == .door
    case .on: wish.names.contains(where: isEntrance)
    default: false
    }
  }

  private static func isEntrance(_ name: String) -> Bool { HomeRisk.needsYes("HassToggle", ["name": .string(name)]) }

  @MainActor private func answer(_ input: JSONValue) async -> String {
    let texts = Strings.Speech(language())

    guard let wish = AppleWish(input) else { return texts.appleFailed }

    let devices: [AppleDevice]

    switch AppleMatcher.find(wish, in: home.devices) {
    case .found(let found): devices = found
    case .none: return isInFront() ? texts.appleNone : texts.appleOpenMe
    case .unclear(let several):
      // A model never picks a way into the house.
      let isSafe = !several.contains { [.lock, .door, .garage].contains($0.kind) }

      guard isSafe, let one = await choose(input["request"]?.string ?? "", several) else {
        if several.count == 1 { return texts.appleFullName(several[0].name) }

        return texts.appleSeveral(Self.list(several.map(Self.fullName)))
      }

      devices = [one]
    }

    // The words did not say that it is a way into the house.
    if wish.action == .on, !Self.needsYes(wish),
      let way = devices.first(where: { $0.names.contains(where: Self.isEntrance) })
    {
      return texts.appleFullName(way.name)
    }

    if let scene = devices.first(where: \.opensHome) { return texts.appleOpens(scene.name) }

    do {
      return wish.action == .read ? try await read(wish, devices, texts) : try await act(wish, devices, texts)
    } catch {
      return isInFront() ? texts.appleFailed : texts.appleOpenMe
    }
  }

  @MainActor private func act(
    _ wish: AppleWish, _ devices: [AppleDevice], _ texts: Strings.Speech
  ) async throws -> String {
    for device in devices {
      switch wish.action {
      case .on, .off: try await home.set(.power, to: wish.action == .on ? 1 : 0, of: device.id)
      case .lock, .unlock: try await home.set(.lock, to: wish.action == .lock ? 1 : 0, of: device.id)
      case .open, .close:
        let isOpening = wish.action == .open

        if device.kind == .garage {
          try await home.set(.opening, to: isOpening ? 0 : 1, of: device.id)
        } else {
          try await home.set(.position, to: isOpening ? 100 : 0, of: device.id)
        }
      case .set:
        guard let property = wish.needed, let value = wish.value else { return texts.appleFailed }

        try await home.set(property, to: value, of: device.id)
      case .scene: try await home.run(scene: device.id)
      case .read: break
      }
    }

    return switch wish.action {
    case .on: texts.appleOn
    case .off: texts.appleOff
    case .open: texts.appleOpening
    case .close: texts.appleClosing
    case .lock: texts.appleLocked
    case .unlock: texts.appleUnlocked
    case .set, .scene, .read: texts.appleDone
    }
  }

  @MainActor private func read(
    _ wish: AppleWish, _ devices: [AppleDevice], _ texts: Strings.Speech
  ) async throws -> String {
    var lines: [String] = []

    for device in devices.prefix(Self.longestAnswer) {
      guard let property = wish.needed ?? Self.main(device), let value = try await home.value(property, of: device.id)
      else { continue }

      lines.append("\(Self.fullName(device)): \(texts.appleValue(property, value, device.kind))")
    }

    return lines.isEmpty ? texts.appleFailed : lines.joined(separator: ". ") + "."
  }

  /// More is too long to listen to.
  private static let longestAnswer = 4

  /// What "how is it?" means for a device.
  private static func main(_ device: AppleDevice) -> AppleDevice.Property? {
    [.opening, .lock, .position, .power, .temperature, .humidity, .motion, .battery]
      .first(where: device.properties.contains)
  }

  private static func fullName(_ device: AppleDevice) -> String {
    guard let room = device.room, !AppleMatcher.contains(AppleMatcher.words(device.name), AppleMatcher.words(room))
    else { return device.name }

    return "\(room), \(device.name)"
  }

  private static func list(_ names: [String]) -> String { names.prefix(longestAnswer).joined(separator: "; ") }
}
