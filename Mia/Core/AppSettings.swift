import Foundation
import Observation

/// Choices the user makes in Settings, kept in `UserDefaults`.
@Observable
final class AppSettings {
  var language: ConversationLanguage { didSet { defaults.set(language.rawValue, forKey: "language") } }
  var hasSeenPlanNotice: Bool { didSet { defaults.set(hasSeenPlanNotice, forKey: "hasSeenPlanNotice") } }

  private var chosenModels: [String: String] { didSet { defaults.set(chosenModels, forKey: "models") } }
  private var efforts: [String: String] { didSet { defaults.set(efforts, forKey: "efforts") } }

  @ObservationIgnored private let defaults: UserDefaults

  init(defaults: UserDefaults) {
    self.defaults = defaults
    language = defaults.string(forKey: "language").flatMap(ConversationLanguage.init) ?? .russian
    hasSeenPlanNotice = defaults.bool(forKey: "hasSeenPlanNotice")
    chosenModels = defaults.dictionary(forKey: "models") as? [String: String] ?? [:]
    efforts = defaults.dictionary(forKey: "efforts") as? [String: String] ?? [:]
  }

  func model(for role: ModelRole) -> String? { chosenModels[role.rawValue] }

  func setModel(_ slug: String, for role: ModelRole) { chosenModels[role.rawValue] = slug }

  func effort(for role: ModelRole) -> Effort { efforts[role.rawValue].flatMap(Effort.init) ?? .low }

  func setEffort(_ effort: Effort, for role: ModelRole) { efforts[role.rawValue] = effort.rawValue }
}
