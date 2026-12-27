import Foundation
import Testing

@testable import Mia

struct StringsTests {
  /// Every key used by `Strings`. The catalog must contain exactly these.
  private static let keys: Set = [
    "chat.clear", "chat.empty", "chat.emptyMessage", "chat.field", "chat.model", "chat.send", "chat.settings",
    "chat.stop", "chat.stopped", "chat.thinking", "chat.title", "effort.high", "effort.low", "effort.medium",
    "effort.title", "failure.declined", "failure.identity", "failure.interrupted", "failure.limit",
    "failure.listener", "failure.network", "failure.noModel", "failure.notEligible", "failure.otherAccount",
    "failure.planUse", "failure.server", "failure.signedOut", "failure.unavailable", "home.address",
    "home.badAddress", "home.badToken", "home.connect", "home.connected", "home.connecting", "home.disconnect",
    "home.disconnectQuestion", "home.footer", "home.needs", "home.noServer", "home.notSaved", "home.server",
    "home.title", "home.token", "home.tools", "home.unreachable", "language.english", "language.footer",
    "language.russian", "language.title", "permissions.allowed", "permissions.hintLocalNetwork",
    "permissions.hintLocation", "permissions.hintMicrophone", "permissions.hintReady",
    "permissions.hintTurnedOff", "permissions.localNetwork", "permissions.localNetworkReason",
    "permissions.location", "permissions.locationReason", "permissions.microphone",
    "permissions.microphoneReason", "permissions.notAllowed", "permissions.notAsked", "permissions.proceed",
    "permissions.settings", "permissions.subtitle", "permissions.title", "permissions.unclear",
    "persona.failed", "persona.footer", "persona.identity", "persona.identityTitle", "persona.memory",
    "persona.memoryTitle", "persona.original", "persona.reset", "persona.resetQuestion", "persona.soul",
    "persona.soulTitle", "persona.title", "plan.confirm", "plan.inUse", "plan.manage", "plan.message",
    "plan.title", "role.expert", "role.fast", "settings.account", "settings.cancel", "settings.done",
    "settings.failed", "settings.firstText", "settings.models", "settings.noRequests", "settings.ok",
    "settings.reload", "settings.requests", "settings.signOut", "settings.signOutQuestion", "settings.title",
    "settings.total", "settings.unconfirmed", "settings.unconfirmedMessage", "settings.webSearch",
    "settings.webSearchFooter", "setup.back", "setup.finish", "setup.microphone", "setup.microphoneFooter",
    "setup.next", "setup.saySomething", "setup.title", "setup.tryMicrophone", "setup.tryVoice",
    "signIn.browserDone", "signIn.button", "signIn.message", "signIn.title", "signIn.working", "talk.captions",
    "talk.chat", "talk.failed", "talk.listening", "talk.mute", "talk.muted", "talk.mutedShort",
    "talk.noLanguage", "talk.noMicrophone", "talk.noSound", "talk.noSpeechFiles", "talk.off", "talk.ready",
    "talk.speaking", "talk.tapHint", "talk.unmute", "talk.waitingEnglish", "talk.waitingRussian",
    "voices.credits", "voices.damaged", "voices.delete", "voices.deleteQuestion", "voices.download",
    "voices.full", "voices.hint", "voices.languages", "voices.mini", "voices.mobileData", "voices.needsWiFi",
    "voices.network", "voices.noSpace", "voices.pause", "voices.resume", "voices.retry", "voices.speakTyped",
    "voices.system", "voices.systemDetail", "voices.title", "weather.followsLocation", "weather.noPlace",
    "weather.notConnected", "weather.now", "weather.pickPlace", "weather.place", "weather.source",
    "weather.title", "weather.tooFar", "weather.unavailable",
  ]

  @Test func catalogHasExactlyTheseKeys() throws {
    let url = try #require(Bundle.main.url(forResource: "Localizable", withExtension: "strings"))
    let table = try #require(NSDictionary(contentsOf: url) as? [String: String])

    #expect(Set(table.keys) == Self.keys)
    #expect(table.values.allSatisfy { !$0.isEmpty })
  }
}
