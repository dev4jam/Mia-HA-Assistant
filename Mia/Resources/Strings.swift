import Foundation

/// Type-safe access to `Localizable.xcstrings`. UI code reads strings only through this enum.
/// Keep it in sync with the catalog; `StringsTests` checks every key.
nonisolated enum Strings {
  enum SignIn {
    static var title: String { String(localized: "signIn.title", defaultValue: "Meet Mia") }

    static var message: String {
      String(
        localized: "signIn.message",
        defaultValue: "Mia answers with the models included in your ChatGPT plan. Sign in to connect it.")
    }

    static var button: String { String(localized: "signIn.button", defaultValue: "Continue with ChatGPT") }

    static var working: String { String(localized: "signIn.working", defaultValue: "Waiting for ChatGPT…") }

    static var browserDone: String {
      String(
        localized: "signIn.browserDone",
        defaultValue: "You are signed in. Returning to Mia…")
    }
  }

  enum Plan {
    static var title: String { String(localized: "plan.title", defaultValue: "You're using your ChatGPT plan") }

    static var message: String {
      String(
        localized: "plan.message",
        defaultValue: """
          Requests from Mia count towards your ChatGPT plan. You can review usage and set a \
          limit for this app in ChatGPT settings.
          """)
    }

    static var confirm: String { String(localized: "plan.confirm", defaultValue: "Got it") }

    static var inUse: String { String(localized: "plan.inUse", defaultValue: "Using ChatGPT plan") }

    static var manage: String { String(localized: "plan.manage", defaultValue: "Manage usage") }
  }

  enum Chat {
    static var title: String { String(localized: "chat.title", defaultValue: "Mia") }

    static var empty: String { String(localized: "chat.empty", defaultValue: "Ask Mia something") }

    static var emptyMessage: String {
      String(
        localized: "chat.emptyMessage",
        defaultValue: "Choose Fast for quick requests or Expert for a real conversation.")
    }

    static var field: String { String(localized: "chat.field", defaultValue: "Message") }

    static var send: String { String(localized: "chat.send", defaultValue: "Send") }

    static var stop: String { String(localized: "chat.stop", defaultValue: "Stop") }

    static var stopped: String { String(localized: "chat.stopped", defaultValue: "Stopped") }

    static var thinking: String { String(localized: "chat.thinking", defaultValue: "Thinking") }

    static var clear: String { String(localized: "chat.clear", defaultValue: "New conversation") }

    static var settings: String { String(localized: "chat.settings", defaultValue: "Settings") }

    static var model: String { String(localized: "chat.model", defaultValue: "Model") }
  }

  enum Role {
    static var fast: String { String(localized: "role.fast", defaultValue: "Fast") }

    static var expert: String { String(localized: "role.expert", defaultValue: "Expert") }
  }

  enum Effort {
    static var title: String { String(localized: "effort.title", defaultValue: "Thinking") }

    static var low: String { String(localized: "effort.low", defaultValue: "Light") }

    static var medium: String { String(localized: "effort.medium", defaultValue: "Medium") }

    static var high: String { String(localized: "effort.high", defaultValue: "High") }
  }

  enum Language {
    static var title: String { String(localized: "language.title", defaultValue: "Conversation language") }

    static var russian: String { String(localized: "language.russian", defaultValue: "Russian") }

    static var english: String { String(localized: "language.english", defaultValue: "English") }

    static var footer: String {
      String(
        localized: "language.footer",
        defaultValue: "Mia listens and answers in this language.")
    }
  }

  enum Persona {
    static var title: String { String(localized: "persona.title", defaultValue: "Assistant") }

    static var footer: String {
      String(
        localized: "persona.footer",
        defaultValue: "These files are sent to OpenAI with every request. Do not keep passwords in them.")
    }

    static var soul: String { String(localized: "persona.soul", defaultValue: "How the assistant behaves and speaks") }

    static var identity: String {
      String(
        localized: "persona.identity",
        defaultValue: "Who the assistant is and who you are")
    }

    static var memory: String { String(localized: "persona.memory", defaultValue: "Facts to always remember") }

    static var soulTitle: String { String(localized: "persona.soulTitle", defaultValue: "SOUL") }

    static var identityTitle: String { String(localized: "persona.identityTitle", defaultValue: "IDENTITY") }

    static var memoryTitle: String { String(localized: "persona.memoryTitle", defaultValue: "MEMORY") }

    static var original: String { String(localized: "persona.original", defaultValue: "Default") }

    static var reset: String { String(localized: "persona.reset", defaultValue: "Restore default") }

    static var resetQuestion: String {
      String(
        localized: "persona.resetQuestion",
        defaultValue: "Replace your text with the default one?")
    }

    static var failed: String { String(localized: "persona.failed", defaultValue: "The file could not be saved") }
  }

  enum Settings {
    static var title: String { String(localized: "settings.title", defaultValue: "Settings") }

    static var account: String { String(localized: "settings.account", defaultValue: "ChatGPT account") }

    static var signOut: String { String(localized: "settings.signOut", defaultValue: "Sign out") }

    static var signOutQuestion: String {
      String(
        localized: "settings.signOutQuestion",
        defaultValue: "Sign out of ChatGPT?")
    }

    static var cancel: String { String(localized: "settings.cancel", defaultValue: "Cancel") }

    static var unconfirmed: String {
      String(
        localized: "settings.unconfirmed",
        defaultValue: "Signed out on this phone")
    }

    static var unconfirmedMessage: String {
      String(
        localized: "settings.unconfirmedMessage",
        defaultValue: "ChatGPT did not confirm it. To be sure, disconnect Mia in ChatGPT settings.")
    }

    static var ok: String { String(localized: "settings.ok", defaultValue: "OK") }

    static var models: String { String(localized: "settings.models", defaultValue: "Models") }

    static var reload: String { String(localized: "settings.reload", defaultValue: "Reload models") }

    static var requests: String { String(localized: "settings.requests", defaultValue: "Recent requests") }

    static var noRequests: String { String(localized: "settings.noRequests", defaultValue: "No requests yet") }

    static var firstText: String { String(localized: "settings.firstText", defaultValue: "First words") }

    static var total: String { String(localized: "settings.total", defaultValue: "Total") }

    static var failed: String { String(localized: "settings.failed", defaultValue: "Failed") }

    static var done: String { String(localized: "settings.done", defaultValue: "Done") }
  }

  enum Voices {
    static var title: String { String(localized: "voices.title", defaultValue: "Voice") }

    static var system: String { String(localized: "voices.system", defaultValue: "Apple voice") }

    static var systemDetail: String { String(localized: "voices.systemDetail", defaultValue: "Built in, no download") }

    static var full: String { String(localized: "voices.full", defaultValue: "Pokka") }

    static var mini: String { String(localized: "voices.mini", defaultValue: "Pokka Mini") }

    static var languages: String { String(localized: "voices.languages", defaultValue: "Russian, English") }

    static var download: String { String(localized: "voices.download", defaultValue: "Download") }

    static var resume: String { String(localized: "voices.resume", defaultValue: "Continue download") }

    static var pause: String { String(localized: "voices.pause", defaultValue: "Pause") }

    static var retry: String { String(localized: "voices.retry", defaultValue: "Try again") }

    static var delete: String { String(localized: "voices.delete", defaultValue: "Delete") }

    static var deleteQuestion: String {
      String(
        localized: "voices.deleteQuestion",
        defaultValue: "Delete this voice from the phone?")
    }

    static var hint: String { String(localized: "voices.hint", defaultValue: "Uses this voice and plays a sample") }

    static var mobileData: String { String(localized: "voices.mobileData", defaultValue: "Download over mobile data") }

    static var speakTyped: String {
      String(
        localized: "voices.speakTyped",
        defaultValue: "Speak answers to typed messages")
    }

    static var credits: String {
      String(
        localized: "voices.credits",
        defaultValue: """
          Pokka 1.0 by bgub, Apache-2.0. The Russian voice is based on Google FLEURS-R \
          recordings, CC BY 4.0.
          """)
    }

    static var network: String {
      String(
        localized: "voices.network",
        defaultValue: "The download stopped. Check the internet and try again.")
    }

    static var needsWiFi: String {
      String(
        localized: "voices.needsWiFi",
        defaultValue: "Connect to Wi-Fi or allow mobile data below.")
    }

    static var noSpace: String {
      String(
        localized: "voices.noSpace",
        defaultValue: "There is not enough space on the phone.")
    }

    static var damaged: String {
      String(
        localized: "voices.damaged",
        defaultValue: "The file did not arrive correctly. Try again.")
    }
  }

  enum Failure {
    static var declined: String {
      String(
        localized: "failure.declined",
        defaultValue: "ChatGPT access was not allowed. Try again when you are ready.")
    }

    static var planUse: String {
      String(
        localized: "failure.planUse",
        defaultValue: "You are signed in, but plan use was not allowed. Sign in again and allow it.")
    }

    static var identity: String {
      String(
        localized: "failure.identity",
        defaultValue: "The answer from ChatGPT could not be verified, so it was not used. Try again.")
    }

    static var otherAccount: String {
      String(
        localized: "failure.otherAccount",
        defaultValue: "This is a different ChatGPT account from the one Mia is registered with.")
    }

    static var listener: String {
      String(
        localized: "failure.listener",
        defaultValue: "The sign-in page could not be opened. Try again.")
    }

    static var network: String {
      String(
        localized: "failure.network",
        defaultValue: "No connection to OpenAI. Check the internet and try again.")
    }

    static var signedOut: String {
      String(
        localized: "failure.signedOut",
        defaultValue: "The sign-in has expired. Sign in again.")
    }

    static var limit: String {
      String(
        localized: "failure.limit",
        defaultValue: "Usage limit reached. Review your plan or the limit for Mia in ChatGPT settings.")
    }

    static var notEligible: String {
      String(
        localized: "failure.notEligible",
        defaultValue: "This ChatGPT account cannot be used in other apps.")
    }

    static var unavailable: String {
      String(
        localized: "failure.unavailable",
        defaultValue: "ChatGPT is not available right now. Try again in a minute.")
    }

    static var noModel: String {
      String(
        localized: "failure.noModel",
        defaultValue: "No models are available for this account.")
    }

    static var interrupted: String {
      String(
        localized: "failure.interrupted",
        defaultValue: "The answer was cut off. Try again.")
    }

    static func server(_ detail: String) -> String {
      String(localized: "failure.server", defaultValue: "ChatGPT answered with an error: \(detail)")
    }
  }
}
