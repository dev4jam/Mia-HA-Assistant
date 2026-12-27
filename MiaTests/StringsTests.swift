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
    "failure.planUse", "failure.server", "failure.signedOut", "failure.unavailable", "language.english",
    "language.footer", "language.russian", "language.title", "persona.failed", "persona.footer",
    "persona.identity", "persona.identityTitle", "persona.memory", "persona.memoryTitle", "persona.original",
    "persona.reset", "persona.resetQuestion", "persona.soul", "persona.soulTitle", "persona.title",
    "plan.confirm", "plan.inUse", "plan.manage", "plan.message", "plan.title", "role.expert", "role.fast",
    "settings.account", "settings.cancel", "settings.done", "settings.failed", "settings.firstText",
    "settings.models", "settings.noRequests", "settings.ok", "settings.reload", "settings.requests",
    "settings.signOut", "settings.signOutQuestion", "settings.title", "settings.total", "settings.unconfirmed",
    "settings.unconfirmedMessage", "signIn.browserDone", "signIn.button", "signIn.message", "signIn.title",
    "signIn.working",
  ]

  @Test func catalogHasExactlyTheseKeys() throws {
    let url = try #require(Bundle.main.url(forResource: "Localizable", withExtension: "strings"))
    let table = try #require(NSDictionary(contentsOf: url) as? [String: String])

    #expect(Set(table.keys) == Self.keys)
    #expect(table.values.allSatisfy { !$0.isEmpty })
  }
}
