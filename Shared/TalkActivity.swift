import ActivityKit
import Foundation

/// What the lock screen and the Dynamic Island show. All words come from the app, in the right language.
nonisolated struct TalkActivity: ActivityAttributes {
  nonisolated struct Countdown: Codable, Hashable, Sendable {
    let text: String
    let start: Date
    let end: Date
  }

  nonisolated struct ContentState: Codable, Hashable, Sendable {
    /// "Ready", "Listening", ...
    var state: String
    var symbol: String
    /// Someone speaks right now.
    var isLive: Bool
    /// The last answer, or how to call Mia.
    var text: String
    /// The timer that ends next.
    var timer: Countdown?
  }

  /// Shown when the app has not been heard of for a while.
  let asleep: String
}
