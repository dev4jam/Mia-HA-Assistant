import Foundation

/// Everything that can go wrong with a request to a model.
nonisolated enum BrainError: Error, Equatable {
  case signedOut
  case network
  case usageLimit
  case notEligible
  case unavailable
  case noModel
  /// The key of the Claude API is missing, wrong or withdrawn.
  case badKey
  /// The prepaid credit of the Claude API is used up.
  case noCredit
  case tooManyRequests
  /// The model does not want to answer this.
  case refused
  /// The key could not be put into the Keychain.
  case notSaved
  /// The stream ended before the answer was complete.
  case interrupted
  case api(status: Int, code: String?, message: String?)

  /// Maps a failed answer, before or inside the stream, to a case the app can act on.
  init(status: Int, code: String?, message: String?) {
    self =
      switch code {
      case "subscription_sharing_usage_limit_exceeded": .usageLimit
      case "subscription_sharing_user_not_eligible": .notEligible
      case "subscription_sharing_usage_unavailable", "subscription_sharing_user_unavailable": .unavailable
      default: status == 503 ? .unavailable : .api(status: status, code: code, message: message)
      }
  }

  init(status: Int, body: Data) {
    let root = (try? JSONSerialization.jsonObject(with: body)) as? [String: Any]
    let error = root?["error"] as? [String: Any]
    self.init(
      status: status, code: error?["code"] as? String,
      message: error?["message"] as? String ?? root?["detail"] as? String)
  }
}
