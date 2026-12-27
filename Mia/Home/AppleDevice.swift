import Foundation

/// A device or a scene of Apple Home. Its names and values never leave the phone, see `AppleHomeTool`.
nonisolated struct AppleDevice: Equatable, Identifiable, Sendable {
  enum Kind: String, CaseIterable, Sendable {
    case light, fan, outlet, climate, blinds, garage, door, lock, sensor, scene
    /// A plain switch, whatever hangs on it.
    case toggle = "switch"
  }

  enum Property: String, CaseIterable, Sendable {
    case power, brightness, position, temperature, humidity, battery, lock, opening, motion
    /// What a thermostat is asked for.
    case target
  }

  let id: String
  /// The name of the service and, when it is another one, of the accessory.
  let names: [String]
  let room: String?
  let kind: Kind
  /// What can be read or set.
  let properties: Set<Property>
  /// A scene that opens or unlocks something.
  var opensHome = false

  var name: String { names.first ?? "" }
}

/// What the user wants, taken from their own words only.
nonisolated struct AppleWish: Equatable, Sendable {
  enum Action: String, CaseIterable, Sendable { case on, off, open, close, lock, unlock, set, read, scene }

  let action: Action
  var kind: AppleDevice.Kind?
  /// The same name in several languages.
  var names: [String] = []
  var rooms: [String] = []
  var property: AppleDevice.Property?
  var value: Double?
  /// "All", "every", "everything".
  var isAll = false

  init(
    _ action: Action, kind: AppleDevice.Kind? = nil, names: [String] = [], rooms: [String] = [],
    property: AppleDevice.Property? = nil, value: Double? = nil, isAll: Bool = false
  ) {
    self.action = action
    self.kind = kind
    self.names = names
    self.rooms = rooms
    self.property = property
    self.value = value
    self.isAll = isAll
  }

  init?(_ input: JSONValue) {
    guard let action = input["action"]?.string.flatMap(Action.init) else { return nil }

    self.init(
      action, kind: input["kind"]?.string.flatMap(AppleDevice.Kind.init), names: Self.texts(input["names"]),
      rooms: Self.texts(input["rooms"]), property: input["property"]?.string.flatMap(AppleDevice.Property.init),
      value: input["value"]?.number, isAll: input["all"]?.bool ?? false)
  }

  private static func texts(_ value: JSONValue?) -> [String] {
    (value?.strings ?? []).filter { $0.contains(where: \.isLetter) }
  }

  /// What has to be read or set for this wish.
  var needed: AppleDevice.Property? {
    switch action {
    case .on, .off: .power
    case .open, .close: nil
    case .lock, .unlock: .lock
    case .set: property == .temperature ? .target : property
    case .read: property
    case .scene: nil
    }
  }
}

/// Finds the devices that are meant, without any model.
nonisolated enum AppleMatcher {
  enum Match: Equatable {
    case none
    case found([AppleDevice])
    /// Several fit, and only one can be meant.
    case unclear([AppleDevice])
  }

  static func find(_ wish: AppleWish, in devices: [AppleDevice]) -> Match {
    let able = devices.filter { isAble($0, wish) }
    let inRoom = wish.rooms.isEmpty ? able : able.filter { isIn($0, wish.rooms) }

    guard !inRoom.isEmpty else { return .none }

    var ofKind = inRoom.filter { wish.kind == nil || $0.kind == wish.kind }

    if !wish.names.isEmpty {
      let match = named(wish, inRoom)

      // The names may be in another language or not known by heart. Better to say what there is.
      return match == .none && wish.kind != nil && !ofKind.isEmpty ? .unclear(ofKind) : match
    }

    // A thermostat or a sensor: whoever asks for the temperature does not care.
    if ofKind.isEmpty, wish.action == .read, wish.property != nil { ofKind = inRoom }

    if ofKind.isEmpty { return .none }

    // "The light in the kitchen" means every lamp there. Without a room and a name only one thing can be meant.
    let isGroup = wish.isAll || (!wish.rooms.isEmpty && wish.kind != nil) || wish.action == .read

    return ofKind.count == 1 || isGroup ? .found(ofKind) : .unclear(ofKind)
  }

  static func words(_ text: String) -> [String] {
    text.lowercased().replacing("ё", with: "е").split { !$0.isLetter && !$0.isNumber }.map(String.init)
  }

  static func contains(_ text: [String], _ part: [String]) -> Bool {
    !part.isEmpty && part.allSatisfy { word in text.contains { isSame($0, word) } }
  }

  // MARK: - Private

  private static func named(_ wish: AppleWish, _ devices: [AppleDevice]) -> Match {
    let wanted = wish.names.map(words)
    let exact = devices.filter { device in device.names.contains { wanted.contains(words($0)) } }

    if !exact.isEmpty { return single(exact, wish) }

    let similar = devices.filter { device in
      device.names.map(words).contains { own in wanted.contains { contains(own, $0) || contains($0, own) } }
    }
    let ofKind = similar.filter { $0.kind == wish.kind }

    return single(ofKind.isEmpty ? similar : ofKind, wish)
  }

  private static func single(_ devices: [AppleDevice], _ wish: AppleWish) -> Match {
    if devices.isEmpty { return .none }

    return devices.count == 1 || wish.isAll ? .found(devices) : .unclear(devices)
  }

  /// Doors, locks and garages move only when they are asked for by what they are.
  private static func isAble(_ device: AppleDevice, _ wish: AppleWish) -> Bool {
    switch wish.action {
    case .scene: return device.kind == .scene
    case .open, .close:
      return [.blinds, .garage, .door].contains(device.kind) && device.kind == (wish.kind ?? .blinds)
    default: break
    }

    guard device.kind != .scene else { return false }

    guard let needed = wish.needed else { return !device.properties.isEmpty }

    return device.properties.contains(needed)
  }

  private static func isIn(_ device: AppleDevice, _ rooms: [String]) -> Bool {
    let own = words(device.room ?? "")

    return rooms.map(words).contains { contains(own, $0) || contains($0, own) }
  }

  /// «кухня» and «кухне»: only the last two letters may differ.
  static func isSame(_ one: String, _ other: String) -> Bool {
    one == other || one.commonPrefix(with: other).count >= max(3, max(one.count, other.count) - 2)
  }
}
