import Foundation
import Testing

@testable import Mia

/// What is said and shown when there is no answer.
struct AnswererTests {
  private func answerer(_ reply: StubProtocol.Reply, _ speaker: StubSpeaker, failureTime: Duration = .seconds(60))
    throws -> Answerer
  {
    let app = AppModel(
      store: try MemoryStore(registration: .test()), defaults: emptyDefaults(),
      session: StubProtocol.session(for: StubProtocol.Server { _, _ in reply }), persona: Persona(folder: emptyFolder()),
      voiceFolder: emptyFolder(), models: [Model(slug: "gpt-6-luna", displayName: "Luna", visibility: "list")],
      container: Database.open(isStored: false), sorter: StubSorter())
    app.settings.language = .russian

    return Answerer(
      conversation: app.conversation, speaker: speaker, library: app.library, failureTime: failureTime)
  }

  /// On 29.12.2026 she said "The details are on the screen", and the screen showed nothing.
  @Test func saysAndShowsThatThereIsNoNetwork() async throws {
    let speaker = StubSpeaker()
    let answerer = try answerer(.init(error: URLError(.notConnectedToInternet)), speaker)

    #expect(await !answerer.answer("сегодня будет дождь"))
    #expect(speaker.log.contains("Сеть недоступна."))
    #expect(answerer.failure == "Сеть недоступна.")
  }

  @Test func anErrorOfTheModelIsNotTheNetwork() async throws {
    let answerer = try answerer(.init(status: 500), StubSpeaker())

    #expect(await !answerer.answer("сегодня будет дождь"))
    #expect(answerer.failure == "Модель ответила ошибкой.")
  }

  @Test func theReasonGoesAway() async throws {
    let answerer = try answerer(.init(), StubSpeaker(), failureTime: .milliseconds(50))
    answerer.show(.usageLimit)
    #expect(answerer.failure == "Лимит подписки закончился.")

    try await Task.sleep(for: .milliseconds(400))
    #expect(answerer.failure == nil)
  }

  @Test func everyReasonHasItsWordsAndNoneSendsToTheScreen() {
    let errors: [BrainError] = [
      .signedOut, .network, .usageLimit, .notEligible, .unavailable, .noModel, .badKey, .noCredit, .tooManyRequests,
      .refused, .notSaved, .interrupted, .api(status: 500, code: nil, message: nil),
    ]

    for error in errors {
      let russian = Strings.Speech(.russian).failure(error)
      let english = Strings.Speech(.english).failure(error)
      #expect(!russian.isEmpty && !russian.contains { $0.isASCII && $0.isLetter } && !russian.contains("экран"))
      #expect(english.contains { $0.isASCII && $0.isLetter } && !english.contains("screen"))
    }
  }

  /// On 29.12.2026 the owner heard a voice from the Mac: these tests said "One moment, checking" aloud.
  @Test func testsMakeNoSound() async {
    #expect(throws: EarError.noSound) { try SoundEngine().player() }

    let speaker = AppModel.sample().speaker
    speaker.say("Hello.", language: .english)
    await speaker.finish()
    #expect(!speaker.isSpeaking)
  }
}
