/// The words of the voice screen. Mia says them, so they are in the language of the conversation. Everything else in
/// the app follows the device.
nonisolated struct TalkTexts: Equatable {
  let hint: String
  let ready: String
  let listening: String
  let thinking: String
  let speaking: String
  let ringing: String
  /// How to end it.
  let ringingHint: String
  /// Said and shown when a timer is over, with what it was for.
  let timerEnd: String
  let reminder: String
  let off: String
  let muted: String
  let mutedHint: String
  private let noMicrophone: String
  private let noSound: String
  private let noLanguage: String
  private let noSpeechFiles: String
  private let failed: String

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

  static let russian = TalkTexts(
    hint: "Скажи «Эй, Мия»", ready: "Готова", listening: "Слушаю", thinking: "Думаю", speaking: "Говорю",
    ringing: "Звоню", ringingHint: "Скажи «Стоп» или коснись экрана", timerEnd: "Время вышло", reminder: "Напоминаю",
    off: "Не слушаю", muted: "Не слышу", mutedHint: "Микрофон выключен",
    noMicrophone: "Разреши мне микрофон в Настройках.", noSound: "Микрофон молчит. Пробую ещё раз.",
    noLanguage: "Это устройство не распознаёт русскую речь.",
    noSpeechFiles: "Не удалось загрузить файлы распознавания. Проверь интернет.",
    failed: "Перестала слышать. Пробую ещё раз.")

  static let english = TalkTexts(
    hint: "Say “Hey Mia”", ready: "Ready", listening: "Listening", thinking: "Thinking", speaking: "Speaking",
    ringing: "Ringing", ringingHint: "Say “Stop” or tap the screen", timerEnd: "Time is up", reminder: "Reminder",
    off: "Not listening", muted: "Muted", mutedHint: "The microphone is off",
    noMicrophone: "Allow the microphone for me in the Settings app.",
    noSound: "The microphone gives no sound. Trying again.",
    noLanguage: "This device does not recognize English speech.",
    noSpeechFiles: "The speech files could not be downloaded. Check the internet.",
    failed: "I stopped hearing you. Trying again.")
}

nonisolated extension ConversationLanguage {
  var talkTexts: TalkTexts {
    switch self {
    case .russian: .russian
    case .english: .english
    }
  }
}
