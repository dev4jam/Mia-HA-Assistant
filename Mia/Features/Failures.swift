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

nonisolated extension HomeError {
  var message: String {
    switch self {
    case .badAddress: Strings.Home.badAddress
    case .unreachable: Strings.Home.unreachable
    case .badToken: Strings.Home.badToken
    case .noServer: Strings.Home.noServer
    case .server(let detail): Strings.Home.server(detail)
    case .notSaved: Strings.Home.notSaved
    }
  }
}

nonisolated extension EarError {
  var message: String {
    switch self {
    case .noMicrophone: Strings.Talk.noMicrophone
    case .noSound: Strings.Talk.noSound
    case .languageNotSupported: Strings.Talk.noLanguage
    case .noSpeechFiles: Strings.Talk.noSpeechFiles
    case .failed: Strings.Talk.failed
    }
  }
}

nonisolated extension WeatherError {
  var message: String {
    switch self {
    case .noPlace: Strings.Weather.pickPlace
    case .tooFar: Strings.Weather.tooFar
    case .notConnected: Strings.Weather.notConnected
    case .unreachable, .unreadable: Strings.Weather.unavailable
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
  /// Said while the expert model is thinking.
  var fillerPhrase: String {
    switch self {
    case .russian: "Секунду, дай подумать."
    case .english: "One second, let me think."
    }
  }

  /// Said when there is no answer.
  var failurePhrase: String {
    switch self {
    case .russian: "Не получилось. Подробности на экране."
    case .english: "That did not work. The details are on the screen."
    }
  }

  var triggerHint: String {
    switch self {
    case .russian: Strings.Talk.waitingRussian
    case .english: Strings.Talk.waitingEnglish
    }
  }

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
