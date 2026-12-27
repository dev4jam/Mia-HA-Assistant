import Foundation

nonisolated extension SignInError {
  /// Text for the screen, or `nil` when the user closed the page.
  var message: String? {
    switch self {
    case .cancelled: nil
    case .declined: Strings.Failure.declined
    case .planUseNotAllowed: Strings.Failure.planUse
    case .untrustedCallback, .registrationIncomplete, .invalidIdentity: Strings.Failure.identity
    case .differentAccount: Strings.Failure.otherAccount
    case .listenerFailed: Strings.Failure.listener
    case .network: Strings.Failure.network
    case .server(let code): Strings.Failure.server(code)
    }
  }
}

nonisolated extension BrainError {
  var message: String {
    switch self {
    case .signedOut: Strings.Failure.signedOut
    case .network: Strings.Failure.network
    case .usageLimit: Strings.Failure.limit
    case .notEligible: Strings.Failure.notEligible
    case .unavailable: Strings.Failure.unavailable
    case .noModel: Strings.Failure.noModel
    case .interrupted: Strings.Failure.interrupted
    case .api(let status, let code, let message):
      Strings.Failure.server([String(status), code, message].compactMap(\.self).joined(separator: ", "))
    }
  }
}

nonisolated extension VoiceError {
  var message: String {
    switch self {
    case .network: Strings.Voices.network
    case .needsWiFi: Strings.Voices.needsWiFi
    case .noSpace: Strings.Voices.noSpace
    case .damaged, .cannotLoad: Strings.Voices.damaged
    }
  }
}

nonisolated enum Links {
  static let usage = URL(string: "https://chatgpt.com/settings/usage")
}

nonisolated extension ModelRole {
  var title: String {
    switch self {
    case .fast: Strings.Role.fast
    case .expert: Strings.Role.expert
    }
  }
}

nonisolated extension Effort {
  var title: String {
    switch self {
    case .low: Strings.Effort.low
    case .medium: Strings.Effort.medium
    case .high: Strings.Effort.high
    }
  }
}

nonisolated extension ConversationLanguage {
  /// Spoken, so it is in the language of the conversation and not of the screen.
  var voiceSample: String {
    switch self {
    case .russian: "Привет, я Мия. Свет на кухне включила, а гараж уже закрыт."
    case .english: "Hi, I'm Mia. The kitchen light is on, and the garage is already closed."
    }
  }

  var title: String {
    switch self {
    case .russian: Strings.Language.russian
    case .english: Strings.Language.english
    }
  }
}

nonisolated extension PersonaFile {
  var title: String {
    switch self {
    case .soul: Strings.Persona.soulTitle
    case .identity: Strings.Persona.identityTitle
    case .memory: Strings.Persona.memoryTitle
    }
  }

  var summary: String {
    switch self {
    case .soul: Strings.Persona.soul
    case .identity: Strings.Persona.identity
    case .memory: Strings.Persona.memory
    }
  }
}
