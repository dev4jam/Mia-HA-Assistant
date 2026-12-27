import Foundation
import Testing

@testable import Mia

@MainActor
struct PermissionsTests {
  private final class Gate: PermissionGate {
    var statuses: [AppPermission: AppPermission.Status] = [:]
    var answers: [AppPermission: AppPermission.Status] = [:]
    var requests: [AppPermission] = []
    var whileAsking: () async -> Void = {}

    func isAsked(_ permission: AppPermission) -> Bool { statuses[permission] ?? .notAsked != .notAsked }

    func status(of permission: AppPermission) async -> AppPermission.Status { statuses[permission] ?? .notAsked }

    func request(_ permission: AppPermission) async -> AppPermission.Status {
      requests.append(permission)
      await whileAsking()
      statuses[permission] = answers[permission] ?? .granted

      return statuses[permission] ?? .notAsked
    }
  }

  private let gate = Gate()
  private let defaults: UserDefaults

  init() throws { defaults = try #require(UserDefaults(suiteName: "permissions-\(UUID().uuidString)")) }

  private func makeModel() async -> PermissionsModel {
    let model = PermissionsModel(gate: gate, defaults: defaults)
    await model.refresh()

    return model
  }

  @Test func oneQuestionPerTapThenTheApp() async {
    let model = await makeModel()
    #expect(!model.isPassed)
    #expect(model.hint == .prompt(.microphone))

    await model.proceed()
    #expect(gate.requests == [.microphone])
    #expect(model.hint == .prompt(.localNetwork))

    await model.proceed()
    #expect(gate.requests == [.microphone, .localNetwork])
    #expect(model.hint == .prompt(.location))

    for _ in 0..<3 { await model.proceed() }

    #expect(gate.requests == [.microphone, .localNetwork, .location, .alarms, .notifications])
    #expect(model.hint == .ready)
    #expect(!model.isPassed)

    await model.proceed()
    #expect(model.isPassed)
    #expect(gate.requests.count == 5)
  }

  @Test func nothingIsAskedBeforeTheFirstTap() async {
    _ = await makeModel()
    #expect(gate.requests.isEmpty)
  }

  @Test func tapsBeforeTheFirstReadDoNothing() async {
    let model = PermissionsModel(gate: gate, defaults: defaults)
    #expect(!model.canContinue)

    await model.proceed()
    #expect(!model.isPassed)
    #expect(gate.requests.isEmpty)
  }

  @Test func refusalDoesNotHoldBack() async {
    gate.answers = [.microphone: .turnedOff, .localNetwork: .unclear]
    let model = await makeModel()

    for _ in 0..<5 { await model.proceed() }

    #expect(model.hint == .turnedOff)

    await model.proceed()
    #expect(model.isPassed)
  }

  @Test func tapsAndRefreshesWaitWhileAQuestionIsOpen() async {
    let model = await makeModel()
    var seen: [AppPermission?] = []
    gate.whileAsking = {
      seen.append(model.asking)
      #expect(!model.canContinue)
      await model.proceed()
      await model.refresh()
    }

    await model.proceed()
    #expect(seen == [.microphone])
    #expect(gate.requests == [.microphone])
    #expect(model.statuses[.microphone] == .granted)
    #expect(model.asking == nil)
  }

  @Test func changeInSettingsIsSeen() async {
    gate.statuses = [
      .microphone: .turnedOff, .localNetwork: .granted, .location: .granted, .alarms: .granted,
      .notifications: .granted,
    ]
    let model = await makeModel()
    #expect(model.hint == .turnedOff)

    gate.statuses[.microphone] = .granted
    await model.refresh()
    #expect(model.hint == .ready)
  }

  @Test func staysPassedAfterARestartEvenWhenRefused() async {
    gate.answers = [.microphone: .turnedOff]
    let model = await makeModel()

    for _ in 0..<6 { await model.proceed() }

    #expect(PermissionsModel(gate: gate, defaults: defaults).isPassed)
  }

  @Test func screenIsBackWhenLeftHalfwayOrWhenAPermissionWasReset() async {
    let model = await makeModel()
    await model.proceed()
    #expect(!PermissionsModel(gate: gate, defaults: defaults).isPassed)

    for _ in 0..<5 { await model.proceed() }

    #expect(PermissionsModel(gate: gate, defaults: defaults).isPassed)

    gate.statuses[.microphone] = .notAsked
    #expect(!PermissionsModel(gate: gate, defaults: defaults).isPassed)
  }
}

struct LocalNetworkVerdictTests {
  private let start = Date(timeIntervalSince1970: 0)

  private func status(
    _ verdict: inout LocalNetworkVerdict, found: Bool = false, denied: Bool = false, active: Bool = true,
    at time: Double
  ) -> AppPermission.Status? {
    verdict.status(isFound: found, isDenied: denied, isActive: active, now: start.addingTimeInterval(time))
  }

  @Test func foundMeansAllowed() {
    var verdict = LocalNetworkVerdict()
    #expect(status(&verdict, at: 0) == nil)
    #expect(status(&verdict, found: true, at: 0.2) == .granted)
  }

  @Test func openQuestionIsNotARefusal() {
    var verdict = LocalNetworkVerdict()
    #expect(status(&verdict, denied: true, at: 0) == nil)
    #expect(status(&verdict, denied: true, active: false, at: 1) == nil)
    #expect(status(&verdict, denied: true, active: false, at: 60) == nil)
    #expect(status(&verdict, denied: true, at: 61) == nil)
    #expect(status(&verdict, found: true, at: 62) == .granted)
  }

  @Test func refusalCountsAfterAPause() {
    var verdict = LocalNetworkVerdict()
    #expect(status(&verdict, denied: true, at: 0) == nil)
    #expect(status(&verdict, denied: true, at: 2.9) == nil)
    #expect(status(&verdict, denied: true, at: 3) == .turnedOff)
  }

  @Test func silenceIsUnclear() {
    var verdict = LocalNetworkVerdict()
    #expect(status(&verdict, at: 0) == nil)
    #expect(status(&verdict, at: 9.9) == nil)
    #expect(status(&verdict, at: 10) == .unclear)
  }
}
