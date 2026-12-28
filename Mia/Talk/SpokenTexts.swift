import Foundation

nonisolated extension Strings.Speech {
  func problem(_ error: EarError) -> String {
    switch error {
    case .noMicrophone: noMicrophone
    case .noSound: noSound
    case .languageNotSupported: noLanguage
    case .noSpeechFiles: noSpeechFiles
    case .failed: failed
    }
  }

  /// Said and shown when there is no answer.
  func failure(_ error: BrainError) -> String {
    switch error {
    case .network: noNetwork
    case .usageLimit, .noCredit: noLimit
    case .signedOut, .badKey, .notEligible, .noModel: noAccess
    case .tooManyRequests, .unavailable: busy
    case .refused: refused
    case .interrupted: cutOff
    case .notSaved, .api: serverError
    }
  }

  /// «Время вышло: макароны. Напоминаю: позвонить маме.»
  func due(_ alerts: [Alert]) -> String {
    alerts.map { alert in
      let start = alert.isTimer ? timerEnd : reminder

      return alert.text.isEmpty ? start + "." : "\(start): \(alert.text)."
    }
    .joined(separator: " ")
  }
}
