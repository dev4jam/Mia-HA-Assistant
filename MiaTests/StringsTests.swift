import Foundation
import Testing

@testable import Mia

/// `tools/lint_strings.py` compares the catalog with `Strings`. Here is what only the built app can show.
struct StringsTests {
  private static func table(_ language: String, _ name: String = "Localizable") throws -> [String: String] {
    let folder = try #require(Bundle.main.url(forResource: language, withExtension: "lproj"))

    return try #require(NSDictionary(contentsOf: folder.appending(path: "\(name).strings")) as? [String: String])
  }

  @Test(arguments: ["Localizable", "InfoPlist"])
  func bothLanguagesHaveEveryText(name: String) throws {
    let english = try Self.table("en", name)
    let russian = try Self.table("ru", name)

    #expect(!english.isEmpty && Set(english.keys) == Set(russian.keys))
    #expect((Array(english.values) + Array(russian.values)).allSatisfy { !$0.isEmpty })
  }

  /// The words of the conversation follow its language, whatever the device speaks.
  @Test func speechFollowsTheConversation() {
    let russian = Strings.Speech(.russian)
    let english = Strings.Speech(.english)
    let problems: [EarError] = [.noMicrophone, .noSound, .languageNotSupported, .noSpeechFiles, .failed]
    let all = { (speech: Strings.Speech) in
      [
        speech.hint, speech.ready, speech.listening, speech.thinking, speech.speaking, speech.ringing,
        speech.ringingHint, speech.timerEnd, speech.reminder, speech.off, speech.muted, speech.mutedHint,
        speech.failure, speech.sample, speech.tomorrow, speech.taskDone, speech.taskDeleted, speech.cancelled,
        speech.noTimers, speech.atHour(9), speech.timeLeft(90), speech.tasks([]),
      ] + speech.thinkingFillers + speech.lookupFillers + problems.map(speech.problem)
    }
    let hasLatin = { (text: String) in text.contains { $0.isASCII && $0.isLetter } }

    #expect(russian.hint == "Скажи «Эй, Мия»")
    #expect(english.hint == "Say “Hey Mia”")
    #expect(all(russian).allSatisfy { !$0.isEmpty && !hasLatin($0) })
    #expect(all(english).allSatisfy(hasLatin))
  }
}
