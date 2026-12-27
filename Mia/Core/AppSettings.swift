import Foundation
import Observation

/// Choices the user makes in Settings, kept in `UserDefaults`.
@Observable
final class AppSettings {
  var language: ConversationLanguage { didSet { defaults.set(language.rawValue, forKey: "language") } }
  var hasSeenPlanNotice: Bool { didSet { defaults.set(hasSeenPlanNotice, forKey: "hasSeenPlanNotice") } }

  var hasFinishedSetup: Bool { didSet { defaults.set(hasFinishedSetup, forKey: "hasFinishedSetup") } }
  var showsCaptions: Bool { didSet { defaults.set(showsCaptions, forKey: "showsCaptions") } }

  /// Light by day and dark by night. Off: the app looks like the phone.
  var followsDaylight: Bool { didSet { defaults.set(followsDaylight, forKey: "followsDaylight") } }

  /// The voice pack in use, `nil` for Apple's voice.
  var voice: String? { didSet { defaults.set(voice, forKey: "voice") } }
  var usesMobileData: Bool { didSet { defaults.set(usesMobileData, forKey: "usesMobileData") } }
  var speaksTypedAnswers: Bool { didSet { defaults.set(speaksTypedAnswers, forKey: "speaksTypedAnswers") } }

  /// The sliders of the character.
  var manner: Manner {
    didSet { defaults.set([manner.sarcasm, manner.warmth, manner.length], forKey: "manner") }
  }
  /// Which microphones listen. There is a choice only in debug builds.
  var microphone: MicrophoneSetup { didSet { defaults.set(microphone.rawValue, forKey: "microphone") } }

  var usesWebSearch: Bool { didSet { defaults.set(usesWebSearch, forKey: "usesWebSearch") } }

  private var chosenModels: [String: String] { didSet { defaults.set(chosenModels, forKey: "models") } }
  private var efforts: [String: String] { didSet { defaults.set(efforts, forKey: "efforts") } }

  @ObservationIgnored private let defaults: UserDefaults

  init(defaults: UserDefaults) {
    self.defaults = defaults
    language = defaults.string(forKey: "language").flatMap(ConversationLanguage.init) ?? .russian
    hasSeenPlanNotice = defaults.bool(forKey: "hasSeenPlanNotice")
    hasFinishedSetup = defaults.bool(forKey: "hasFinishedSetup")
    showsCaptions = defaults.object(forKey: "showsCaptions") as? Bool ?? true
    followsDaylight = defaults.object(forKey: "followsDaylight") as? Bool ?? true
    voice = defaults.string(forKey: "voice")
    usesMobileData = defaults.bool(forKey: "usesMobileData")
    speaksTypedAnswers = defaults.object(forKey: "speaksTypedAnswers") as? Bool ?? true
    manner = Self.manner(defaults.array(forKey: "manner") as? [Int] ?? [])
    microphone = defaults.string(forKey: "microphone").flatMap(MicrophoneSetup.init) ?? .speakerphone
    usesWebSearch = defaults.bool(forKey: "usesWebSearch")
    chosenModels = defaults.dictionary(forKey: "models") as? [String: String] ?? [:]
    efforts = defaults.dictionary(forKey: "efforts") as? [String: String] ?? [:]
  }

  func model(for role: ModelRole) -> String? { chosenModels[role.rawValue] }

  func setModel(_ slug: String, for role: ModelRole) { chosenModels[role.rawValue] = slug }

  func effort(for role: ModelRole) -> Effort { efforts[role.rawValue].flatMap(Effort.init) ?? .low }

  func setEffort(_ effort: Effort, for role: ModelRole) { efforts[role.rawValue] = effort.rawValue }

  private static func manner(_ saved: [Int]) -> Manner {
    guard saved.count == 3, saved.allSatisfy(Manner.levels.contains) else { return Manner() }

    return Manner(sarcasm: saved[0], warmth: saved[1], length: saved[2])
  }
}
