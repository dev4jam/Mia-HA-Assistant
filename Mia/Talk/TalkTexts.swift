/// The words of the voice screen. Mia says them, so they are in the language of the conversation. Everything else in
/// the app follows the phone.
nonisolated struct TalkTexts: Equatable {
  let hint: String
  let ready: String
  let listening: String
  let thinking: String
  let speaking: String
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

  static let russian = TalkTexts(
    hint: "Скажи «Эй, Мия»", ready: "Готова", listening: "Слушаю", thinking: "Думаю", speaking: "Говорю",
    off: "Не слушаю", muted: "Не слышу", mutedHint: "Микрофон выключен",
    noMicrophone: "Разреши мне микрофон в настройках телефона.", noSound: "Микрофон молчит. Пробую ещё раз.",
    noLanguage: "Этот телефон не распознаёт русскую речь.",
    noSpeechFiles: "Не удалось загрузить файлы распознавания. Проверь интернет.",
    failed: "Перестала слышать. Пробую ещё раз.")

  static let english = TalkTexts(
    hint: "Say “Hey Mia”", ready: "Ready", listening: "Listening", thinking: "Thinking", speaking: "Speaking",
    off: "Not listening", muted: "Muted", mutedHint: "The microphone is off",
    noMicrophone: "Allow the microphone for me in the Settings app.",
    noSound: "The microphone gives no sound. Trying again.", noLanguage: "This phone does not recognize English speech.",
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
