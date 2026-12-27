import Foundation
import Speech

/// Teaches the recognition of the phone that phrases here often start with «Эй, Мия». Quiet speech from across the room
/// is understood without it too, but the short and unusual trigger gets lost first. Measured with `-lab far`.
actor TriggerTraining {
  static let shared = TriggerTraining()

  /// Raise it after a change of the phrases.
  private static let version = "4"
  private static let count = 1_000

  private var finished: [ConversationLanguage: SFSpeechLanguageModel.Configuration] = [:]

  /// `nil` when the phone cannot do it: the recognition works without it as well.
  func configuration(for language: ConversationLanguage) async -> SFSpeechLanguageModel.Configuration? {
    if let done = finished[language] { return done }

    let folder = URL.applicationSupportDirectory.appending(path: "Trigger/\(language.rawValue)-\(Self.version)")
    let file = folder.appending(path: "phrases.bin")
    let configuration = SFSpeechLanguageModel.Configuration(languageModel: folder.appending(path: "model"))

    do {
      try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

      if !FileManager.default.fileExists(atPath: file.path) {
        let data = SFCustomLanguageModelData(locale: language.locale, identifier: "trigger", version: Self.version)

        for phrase in Self.phrases(language) {
          SFCustomLanguageModelData.PhraseCount(phrase: phrase, count: Self.count).insert(data: data)
        }

        try await data.export(to: file)
      }

      // The system keeps the result and is quick when the file is the same.
      try await SFSpeechLanguageModel.prepareCustomLanguageModel(for: file, configuration: configuration)
    } catch {
      return nil
    }

    finished[language] = configuration

    return configuration
  }

  /// Single words that end a bell. Alone they are short and easily missed.
  nonisolated static func stops(_ language: ConversationLanguage) -> [String] {
    switch language {
    case .russian: ["стоп", "хватит", "выключи"]
    case .english: ["stop", "enough", "turn it off"]
    }
  }

  nonisolated static func phrases(_ language: ConversationLanguage) -> [String] {
    let (calls, starts) =
      switch language {
      case .russian:
        (
          // Said quickly the two words are one, and then the recognition looks for one.
          ["Эй Мия", "Эмия"],
          [
            "", "включи", "выключи", "открой", "закрой", "какая", "какой", "поставь", "сколько", "напомни", "добавь",
            "что", "скажи", "сделай", "стоп", "создай задачу", "удали", "удали задачу", "удали все задачи", "запиши",
          ]
        )
      case .english:
        (
          ["Hey Mia"],
          [
            "", "turn on", "turn off", "open", "close", "what", "what's", "set", "how", "remind me", "add", "tell me",
            "stop", "create a task", "delete the task", "delete all tasks", "write down",
          ]
        )
      }

    return calls.flatMap { call in starts.map { $0.isEmpty ? call : "\(call) \($0)" } } + stops(language)
  }
}
