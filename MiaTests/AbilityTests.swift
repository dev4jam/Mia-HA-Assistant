import Foundation
import Testing

@testable import Mia

/// What the examples in Settings promise is checked with the code that does the work.
struct AbilityTests {
  private static let now = Date(timeIntervalSince1970: 1_798_322_400)

  /// What the model of the phone would find in the example.
  private func steps(_ ability: Ability, _ language: ConversationLanguage) -> [LocalStep] {
    let isRussian = language == .russian

    return switch ability {
    case .timer: [.init(kind: .setTimer, what: isRussian ? "десять минут" : "ten minutes")]
    case .reminder: [.init(kind: .setReminder, what: isRussian ? "позвонить в банк" : "call the bank")]
    case .tasks:
      isRussian
        ? [.init(kind: .addTask, what: "купить молоко", when: "на завтра")]
        : [.init(kind: .addTask, what: "buy milk", when: "for tomorrow")]
    default: [.init(kind: .lookup)]
    }
  }

  private func isDoneHere(_ ability: Ability, _ language: ConversationLanguage) -> Bool {
    let text = Strings.Speech(language).example(ability)

    if PomodoroCommand(text, isRunning: false, hasTimers: false) != nil { return true }

    if HomeCommand(text, devices: "Tower Fan, вентилятор. | fan") != nil { return true }

    let request = LocalRequest(
      text, steps: steps(ability, language), lists: .init(), language: language, now: Self.now, calendar: .current)

    return request.result { _, _ in nil } != nil
  }

  @Test(arguments: Ability.allCases, [ConversationLanguage.russian, .english])
  func theMarkIsTrue(ability: Ability, language: ConversationLanguage) {
    #expect(isDoneHere(ability, language) == ability.staysOnDevice)
  }

  @Test func theExamplesAreInTheLanguageOfTheConversation() {
    for ability in Ability.allCases {
      #expect(ConversationLanguage.of(Strings.Speech(.russian).example(ability)) == .russian)
      #expect(ConversationLanguage.of(Strings.Speech(.english).example(ability)) == .english)
    }
  }
}
