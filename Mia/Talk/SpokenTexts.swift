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

  /// «Время вышло: макароны. Напоминаю: позвонить маме.»
  func due(_ alerts: [Alert]) -> String {
    alerts.map { alert in
      let start = alert.isTimer ? timerEnd : reminder

      return alert.text.isEmpty ? start + "." : "\(start): \(alert.text)."
    }
    .joined(separator: " ")
  }
}
