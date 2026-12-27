import Foundation
import HomeKit
import Observation
import UIKit

/// What `AppleHomeTool` needs from a home. Tests use one of their own.
protocol AppleHomeAccess: AnyObject {
  var devices: [AppleDevice] { get }
  func value(_ property: AppleDevice.Property, of id: String) async throws -> Double?
  func set(_ property: AppleDevice.Property, to value: Double, of id: String) async throws
  func run(scene id: String) async throws
}

/// Apple Home through HomeKit. It works only while the app is open on the screen.
@Observable
final class AppleHome: NSObject, AppleHomeAccess, HomeProvider {
  enum State: Equatable { case off, waiting, ready(devices: Int), refused }
  enum Failure: Error { case missing }

  // MARK: - Properties

  private(set) var state = State.off
  @ObservationIgnored private let language: @MainActor @Sendable () -> ConversationLanguage
  @ObservationIgnored private var manager: HMHomeManager?

  var devices: [AppleDevice] {
    (manager?.homes ?? []).flatMap { home in
      home.accessories.flatMap(Self.devices) + home.actionSets.filter { !$0.actions.isEmpty }.map(Self.scene)
    }
  }

  init(language: @escaping @MainActor @Sendable () -> ConversationLanguage) {
    self.language = language
    super.init()
  }

  // MARK: - HomeProvider

  let id = "apple"
  let title = "Apple Home"

  private var isUsable: Bool { state != .off && state != .refused }

  var tools: [any MiaTool] {
    guard isUsable else { return [] }

    return [
      AppleHomeTool(home: self, language: language) { UIApplication.shared.applicationState != .background }
    ]
  }

  var prompt: String { isUsable ? Self.prompt : "" }

  var hints: [String] { Set(devices.flatMap { $0.names + [$0.room].compactMap(\.self) }).sorted() }

  /// Says nothing about what is there: the model must not know.
  static let prompt = """
    The home runs with Apple Home, and you cannot see what is there. For everything at home call apple_home, also for \
    questions. Every new request needs a new call, and what has been answered is over: thanks or small talk need none.
    """

  /// The phone asks for access at the first start, so it is never called before the user has chosen Apple Home.
  func start() {
    guard manager == nil else { return }

    state = .waiting

    #if DEBUG
      // The question of the system would cover every screenshot.
      if UserDefaults.standard.string(forKey: "sample") != nil { return }
    #endif

    let manager = HMHomeManager()
    manager.delegate = self
    self.manager = manager
  }

  func stop() {
    manager?.delegate = nil
    manager = nil
    state = .off
  }

  /// HomeKit reports changes by itself.
  func refresh() async {}

  // MARK: - AppleHomeAccess

  func value(_ property: AppleDevice.Property, of id: String) async throws -> Double? {
    guard let characteristic = characteristic(HomeKitMap.reading(property), of: id) else { throw Failure.missing }

    try await characteristic.readValue()

    return (characteristic.value as? NSNumber)?.doubleValue
  }

  func set(_ property: AppleDevice.Property, to value: Double, of id: String) async throws {
    guard let characteristic = characteristic(HomeKitMap.writing(property), of: id) else { throw Failure.missing }

    let isBool = characteristic.metadata?.format == HMCharacteristicMetadataFormatBool
    var value = value

    if let least = characteristic.metadata?.minimumValue?.doubleValue { value = max(value, least) }

    if let most = characteristic.metadata?.maximumValue?.doubleValue { value = min(value, most) }

    try await characteristic.writeValue(isBool ? NSNumber(value: value != 0) : NSNumber(value: value))
  }

  func run(scene id: String) async throws {
    for home in manager?.homes ?? [] {
      if let scene = home.actionSets.first(where: { $0.uniqueIdentifier.uuidString == id }) {
        return try await home.executeActionSet(scene)
      }
    }

    throw Failure.missing
  }

  // MARK: - Private

  private func update() {
    guard let manager else { return }

    let status = manager.authorizationStatus

    if status.contains(.authorized) {
      state = .ready(devices: devices.count)
    } else if status.contains(.determined) {
      state = .refused
    }
  }

  private func characteristic(_ types: [String], of id: String) -> HMCharacteristic? {
    let accessories = (manager?.homes ?? []).flatMap(\.accessories)

    for accessory in accessories {
      guard let service = accessory.services.first(where: { $0.uniqueIdentifier.uuidString == id }) else { continue }

      let own = service.characteristics
      let all = own + accessory.services.flatMap(\.characteristics)

      return types.lazy.compactMap { type in
        // Only the battery may belong to another part of the accessory.
        (type == HMCharacteristicTypeBatteryLevel ? all : own).first { $0.characteristicType == type }
      }.first
    }

    return nil
  }

  private static func devices(_ accessory: HMAccessory) -> [AppleDevice] {
    let hasBattery = accessory.services.contains { service in
      service.characteristics.contains { $0.characteristicType == HMCharacteristicTypeBatteryLevel }
    }

    return accessory.services.compactMap { service in
      guard let kind = HomeKitMap.kind(service.serviceType) else { return nil }

      let types = Set(service.characteristics.map(\.characteristicType))
      var properties = Set(
        AppleDevice.Property.allCases.filter { property in
          property != .battery
            && (HomeKitMap.reading(property) + HomeKitMap.writing(property)).contains(where: types.contains)
        })

      if hasBattery { properties.insert(.battery) }

      let names = [service.name, accessory.name]

      return AppleDevice(
        id: service.uniqueIdentifier.uuidString, names: names[0] == names[1] ? [names[0]] : names,
        room: accessory.room?.name, kind: kind, properties: properties)
    }
  }

  private static func scene(_ scene: HMActionSet) -> AppleDevice {
    let opens = scene.actions.contains { action in
      guard let write = action as? HMCharacteristicWriteAction<NSCopying> else { return false }

      let type = write.characteristic.characteristicType
      let isWay = [HMCharacteristicTypeTargetLockMechanismState, HMCharacteristicTypeTargetDoorState].contains(type)

      // Zero is "unlocked" and "open". A door that is moved to a position is never sure.
      return (isWay && (write.targetValue as? NSNumber)?.intValue == 0)
        || (type == HMCharacteristicTypeTargetPosition
          && write.characteristic.service?.serviceType == HMServiceTypeDoor)
    }

    return AppleDevice(
      id: scene.uniqueIdentifier.uuidString, names: [scene.name], room: nil, kind: .scene, properties: [],
      opensHome: opens)
  }
}

extension AppleHome: HMHomeManagerDelegate {
  nonisolated func homeManagerDidUpdateHomes(_ manager: HMHomeManager) { Task { @MainActor in update() } }

  nonisolated func homeManager(_ manager: HMHomeManager, didUpdate status: HMHomeManagerAuthorizationStatus) {
    Task { @MainActor in update() }
  }
}

/// The names HomeKit has for what the app knows.
nonisolated enum HomeKitMap {
  static func kind(_ service: String) -> AppleDevice.Kind? {
    switch service {
    case HMServiceTypeLightbulb: .light
    case HMServiceTypeSwitch, HMServiceTypeTelevision: .toggle
    case HMServiceTypeOutlet: .outlet
    case HMServiceTypeFan, HMServiceTypeVentilationFan, HMServiceTypeAirPurifier: .fan
    case HMServiceTypeThermostat, HMServiceTypeHeaterCooler, HMServiceTypeHumidifierDehumidifier: .climate
    case HMServiceTypeWindowCovering: .blinds
    case HMServiceTypeGarageDoorOpener: .garage
    case HMServiceTypeDoor, HMServiceTypeWindow: .door
    case HMServiceTypeLockMechanism: .lock
    case HMServiceTypeTemperatureSensor, HMServiceTypeHumiditySensor, HMServiceTypeContactSensor,
      HMServiceTypeMotionSensor, HMServiceTypeOccupancySensor:
      .sensor
    default: nil
    }
  }

  static func reading(_ property: AppleDevice.Property) -> [String] {
    switch property {
    case .power: [HMCharacteristicTypePowerState, HMCharacteristicTypeActive]
    case .brightness: [HMCharacteristicTypeBrightness]
    case .position: [HMCharacteristicTypeCurrentPosition]
    case .temperature: [HMCharacteristicTypeCurrentTemperature]
    case .humidity: [HMCharacteristicTypeCurrentRelativeHumidity]
    case .battery: [HMCharacteristicTypeBatteryLevel]
    case .lock: [HMCharacteristicTypeCurrentLockMechanismState]
    case .opening: [HMCharacteristicTypeCurrentDoorState, HMCharacteristicTypeContactState]
    case .motion: [HMCharacteristicTypeMotionDetected, HMCharacteristicTypeOccupancyDetected]
    case .target: [HMCharacteristicTypeTargetTemperature]
    }
  }

  static func writing(_ property: AppleDevice.Property) -> [String] {
    switch property {
    case .power: [HMCharacteristicTypePowerState, HMCharacteristicTypeActive]
    case .brightness: [HMCharacteristicTypeBrightness]
    case .position: [HMCharacteristicTypeTargetPosition]
    case .lock: [HMCharacteristicTypeTargetLockMechanismState]
    case .opening: [HMCharacteristicTypeTargetDoorState]
    case .target: [HMCharacteristicTypeTargetTemperature]
    case .temperature, .humidity, .battery, .motion: []
    }
  }

  /// A garage says 0 for open, a contact says 0 for closed.
  static func isOpen(_ value: Double, _ kind: AppleDevice.Kind) -> Bool {
    kind == .garage ? value != 1 : value != 0
  }
}
