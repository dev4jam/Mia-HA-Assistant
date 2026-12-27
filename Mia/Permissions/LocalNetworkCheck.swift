import Foundation
import Network
import UIKit

/// iOS has no call for the state of the local network permission. The app announces a service of its own and looks
/// for it: finding it means allowed. The first search ever also makes the system ask.
enum LocalNetworkCheck {
  static func run() async -> AppPermission.Status {
    var search = LocalNetworkSearch()
    var verdict = LocalNetworkVerdict()
    var wasActive = true
    defer { search.stop() }

    while !Task.isCancelled {
      let isActive = UIApplication.shared.applicationState == .active

      // The question was just answered: what the search saw before does not count.
      if isActive, !wasActive {
        search.stop()
        search = LocalNetworkSearch()
      }

      wasActive = isActive

      if let status = verdict.status(
        isFound: search.isFound, isDenied: search.isDenied, isActive: isActive, now: .now)
      {
        return status
      }

      try? await Task.sleep(for: .milliseconds(100))
    }

    return .unclear
  }
}

/// Decides when the search has said enough. While the system question is open the app is not active, and the search
/// looks refused although nobody has answered yet.
nonisolated struct LocalNetworkVerdict {
  /// A refusal counts after this time without a question on the screen.
  static let refusalTime: TimeInterval = 3
  static let longest: TimeInterval = 10

  private var activeSince: Date?

  mutating func status(isFound: Bool, isDenied: Bool, isActive: Bool, now: Date) -> AppPermission.Status? {
    if isFound { return .granted }

    guard isActive else {
      activeSince = nil

      return nil
    }

    let since = activeSince ?? now
    activeSince = since
    let time = now.timeIntervalSince(since)

    if isDenied, time >= Self.refusalTime { return .turnedOff }

    return time >= Self.longest ? .unclear : nil
  }
}

private final class LocalNetworkSearch {
  private(set) var isFound = false
  private(set) var isDenied = false

  private let browser: NWBrowser
  private let listener: NWListener?

  /// Also listed in `NSBonjourServices` in `project.yml`.
  private static let service = "_mia-check._tcp"
  /// kDNSServiceErr_PolicyDenied
  private static let refused: Int32 = -65_570

  init() {
    let name = UUID().uuidString
    browser = NWBrowser(for: .bonjour(type: Self.service, domain: nil), using: .tcp)
    listener = try? NWListener(using: .tcp)
    listener?.service = .init(name: name, type: Self.service)
    listener?.newConnectionHandler = { $0.cancel() }
    browser.stateUpdateHandler = { [weak self] state in
      MainActor.assumeIsolated {
        if case .waiting(.dns(Self.refused)) = state { self?.isDenied = true } else { self?.isDenied = false }
      }
    }
    browser.browseResultsChangedHandler = { [weak self] results, _ in
      let isOurs = results.contains { if case .service(name, _, _, _) = $0.endpoint { true } else { false } }
      MainActor.assumeIsolated { if isOurs { self?.isFound = true } }
    }
    listener?.start(queue: .main)
    browser.start(queue: .main)
  }

  func stop() {
    browser.cancel()
    listener?.cancel()
  }
}
