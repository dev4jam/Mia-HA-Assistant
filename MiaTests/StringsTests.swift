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
    "language.russian", "language.title", "manner.footer", "manner.length", "manner.little", "manner.long",
    "manner.longer", "manner.most", "manner.much", "manner.none", "manner.normal", "manner.sarcasm",
    "manner.short", "manner.shortest", "manner.title", "manner.warmth", "permissions.alarms",
    "permissions.alarmsReason", "permissions.allowed", "permissions.hintAlarms", "permissions.hintLocalNetwork",
    "permissions.hintLocation", "permissions.hintMicrophone", "permissions.hintReady",
    "permissions.hintReminders", "permissions.hintTurnedOff", "permissions.localNetwork",
    "permissions.localNetworkReason", "permissions.location", "permissions.locationReason",
    "permissions.microphone", "permissions.microphoneReason", "permissions.notAllowed", "permissions.notAsked",
    "permissions.proceed", "permissions.reminders", "permissions.remindersReason", "permissions.settings",
    "permissions.subtitle", "permissions.title", "permissions.unclear", "persona.failed", "persona.footer",
    "persona.identity", "persona.identityTitle", "persona.memory", "persona.memoryTitle", "persona.original",
    "persona.reset", "persona.resetQuestion", "persona.soul", "persona.soulTitle", "persona.title",
    "plan.confirm", "plan.inUse", "plan.manage", "plan.message", "plan.title", "role.expert", "role.fast",
    "settings.account", "settings.cancel", "settings.daylight", "settings.daylightFooter", "settings.done",
    "settings.failed", "settings.firstText", "settings.models", "settings.noRequests", "settings.ok",
    "settings.reload", "settings.requests", "settings.signOut", "settings.signOutQuestion", "settings.title",
    "settings.total", "settings.unconfirmed", "settings.unconfirmedMessage", "settings.webSearch",
    "settings.webSearchFooter", "setup.back", "setup.finish", "setup.next", "setup.title", "signIn.browserDone",
    "signIn.button", "signIn.message", "signIn.title", "signIn.working", "talk.cancelTimer", "talk.captions",
    "talk.chat", "talk.mute", "talk.tapHint", "talk.unmute", "tasks.badAddress", "tasks.badToken",
    "tasks.footer", "tasks.needs", "tasks.noToday", "tasks.notFound", "tasks.open", "tasks.path",
    "tasks.repository", "tasks.server", "tasks.title", "tasks.token", "tasks.unreachable", "voices.credits",
    "voices.damaged", "voices.delete", "voices.deleteQuestion", "voices.download", "voices.full", "voices.hint",
    "voices.languages", "voices.mini", "voices.mobileData", "voices.needsWiFi", "voices.network",
    "voices.noSpace", "voices.pause", "voices.resume", "voices.retry", "voices.speakTyped", "voices.system",
    "voices.systemDetail", "voices.title", "weather.followsLocation", "weather.noPlace", "weather.notConnected",
    "weather.now", "weather.pickPlace", "weather.place", "weather.source", "weather.title", "weather.tooFar",
    "weather.unavailable",
  ]

  @Test func catalogHasExactlyTheseKeys() throws {
    let url = try #require(Bundle.main.url(forResource: "Localizable", withExtension: "strings"))
    let table = try #require(NSDictionary(contentsOf: url) as? [String: String])

    #expect(Set(table.keys) == Self.keys)
    #expect(table.values.allSatisfy { !$0.isEmpty })
  }
}
