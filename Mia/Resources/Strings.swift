import Foundation

/// Type-safe access to `Localizable.xcstrings`, one enum for every part of the app. No other file holds text for the
/// user. `tools/lint_strings.py` checks both files against each other.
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
        defaultValue: """
          Mia answers in the language of the question. This one is for what she says by herself, and for listening \
          until speech recognition for both languages is downloaded on the Voice page.
          """)
    }
  }

  enum Persona {
    static var title: String { String(localized: "persona.title", defaultValue: "Assistant") }

    static var footer: String {
      String(
        localized: "persona.footer",
        defaultValue:
          "These files are sent to the maker of the chosen model with every request. Do not keep passwords in them.")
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

  enum Abilities {
    static var title: String { String(localized: "abilities.title", defaultValue: "What you can say") }

    static var footer: String {
      String(
        localized: "abilities.footer",
        defaultValue:
          "“On the device” works without a model in the cloud. If I do not understand a phrase in full, it goes to the cloud too. Tasks, timers and reminders stay on the device only with Apple Intelligence.")
    }

    static var onDevice: String { String(localized: "abilities.onDevice", defaultValue: "On the device") }

    static var inCloud: String { String(localized: "abilities.inCloud", defaultValue: "Cloud") }

    static func title(_ ability: Ability) -> String {
      switch ability {
      case .pomodoro: String(localized: "abilities.pomodoro", defaultValue: "Pomodoro")
      case .timer: String(localized: "abilities.timer", defaultValue: "Timer")
      case .reminder: String(localized: "abilities.reminder", defaultValue: "Reminder")
      case .tasks: String(localized: "abilities.tasks", defaultValue: "To-do list")
      case .home: String(localized: "abilities.home", defaultValue: "Smart home")
      case .homeQuestion: String(localized: "abilities.homeQuestion", defaultValue: "Questions about the home")
      case .weather: String(localized: "abilities.weather", defaultValue: "Weather")
      case .prices: String(localized: "abilities.prices", defaultValue: "Prices and rates")
      case .memory: String(localized: "abilities.memory", defaultValue: "Memory")
      case .advice: String(localized: "abilities.advice", defaultValue: "Any question")
      case .web: String(localized: "abilities.web", defaultValue: "Web search, if it is on in Settings")
      }
    }
  }

  enum Manner {
    static var title: String { String(localized: "manner.title", defaultValue: "Manner") }

    static var sarcasm: String { String(localized: "manner.sarcasm", defaultValue: "Sarcasm") }

    static var warmth: String { String(localized: "manner.warmth", defaultValue: "Warmth") }

    static var length: String { String(localized: "manner.length", defaultValue: "Length of answers") }

    static var none: String { String(localized: "manner.none", defaultValue: "None") }

    static var little: String { String(localized: "manner.little", defaultValue: "A little") }

    static var normal: String { String(localized: "manner.normal", defaultValue: "Normal") }

    static var much: String { String(localized: "manner.much", defaultValue: "A lot") }

    static var most: String { String(localized: "manner.most", defaultValue: "Maximum") }

    static var shortest: String { String(localized: "manner.shortest", defaultValue: "Very short") }

    static var short: String { String(localized: "manner.short", defaultValue: "Short") }

    static var longer: String { String(localized: "manner.longer", defaultValue: "Longer") }

    static var long: String { String(localized: "manner.long", defaultValue: "Long") }

    static var footer: String {
      String(
        localized: "manner.footer",
        defaultValue: "In the middle the files above decide. A change counts from the next answer.")
    }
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
        defaultValue: "Signed out on this device")
    }

    static var unconfirmedMessage: String {
      String(
        localized: "settings.unconfirmedMessage",
        defaultValue: "ChatGPT did not confirm it. To be sure, disconnect Mia in ChatGPT settings.")
    }

    static var ok: String { String(localized: "settings.ok", defaultValue: "OK") }

    static var models: String { String(localized: "settings.models", defaultValue: "Models") }

    static var reload: String { String(localized: "settings.reload", defaultValue: "Load the models again") }

    static var requests: String { String(localized: "settings.requests", defaultValue: "Recent requests") }

    static var noRequests: String { String(localized: "settings.noRequests", defaultValue: "No requests yet") }

    static var firstText: String { String(localized: "settings.firstText", defaultValue: "First words") }

    static var total: String { String(localized: "settings.total", defaultValue: "Total") }

    static var failed: String { String(localized: "settings.failed", defaultValue: "Failed") }

    static var done: String { String(localized: "settings.done", defaultValue: "Done") }

    static var daylight: String { String(localized: "settings.daylight", defaultValue: "Theme by daylight") }

    static var daylightFooter: String {
      String(
        localized: "settings.daylightFooter",
        defaultValue: """
          Light from sunrise to sunset, dark at night, worked out on the device from its \
          location. When this is off, Mia follows the theme of the device.
          """)
    }

    static var webSearch: String { String(localized: "settings.webSearch", defaultValue: "Web search") }

    static var webSearchFooter: String {
      String(
        localized: "settings.webSearchFooter",
        defaultValue: "Lets the models search the web through OpenAI. It may not be included in your plan.")
    }
  }

  enum Home {
    static var title: String { String(localized: "home.title", defaultValue: "Home") }

    static var source: String { String(localized: "home.source", defaultValue: "Runs with") }

    static var address: String { String(localized: "home.address", defaultValue: "Address") }

    static var addressExample: String {
      String(
        localized: "home.addressExample",
        defaultValue: "homeassistant.local:8123")
    }

    static var token: String { String(localized: "home.token", defaultValue: "Access token") }

    static var connect: String { String(localized: "home.connect", defaultValue: "Connect") }

    static var connecting: String { String(localized: "home.connecting", defaultValue: "Connecting…") }

    static var connected: String { String(localized: "home.connected", defaultValue: "Connected") }

    static var disconnect: String { String(localized: "home.disconnect", defaultValue: "Disconnect") }

    static var disconnectQuestion: String {
      String(
        localized: "home.disconnectQuestion",
        defaultValue: "Disconnect from Home Assistant?")
    }

    static var footer: String {
      String(
        localized: "home.footer",
        defaultValue: """
          Use a token made for Mia: in Home Assistant open your profile, Security, Long-lived \
          access tokens. It is kept in the Keychain of this device. The names of your devices are sent to the maker of the chosen model with every request, their states only when Mia looks them up.
          """)
    }

    static var needs: String {
      String(
        localized: "home.needs",
        defaultValue: """
          Home Assistant needs the Model Context Protocol Server integration, and only devices \
          exposed to Assist are visible.
          """)
    }

    static var badAddress: String {
      String(
        localized: "home.badAddress",
        defaultValue: "This address does not look right. Example: homeassistant.local:8123")
    }

    static var unreachable: String {
      String(
        localized: "home.unreachable",
        defaultValue: """
          Home Assistant did not answer. Check the address, and that the device is in the same \
          Wi-Fi network.
          """)
    }

    static var badToken: String {
      String(
        localized: "home.badToken",
        defaultValue: "Home Assistant did not accept the token.")
    }

    static var noServer: String {
      String(
        localized: "home.noServer",
        defaultValue: "Add the Model Context Protocol Server integration in Home Assistant and try again.")
    }

    static var notSaved: String {
      String(
        localized: "home.notSaved",
        defaultValue: "The token could not be saved on this device.")
    }

    static func server(_ detail: String) -> String {
      String(localized: "home.server", defaultValue: "Home Assistant answered with an error: \(detail)")
    }

    static func tools(_ detail: String) -> String {
      String(localized: "home.tools", defaultValue: "Tools available: \(detail)")
    }
  }

  enum Talk {
    static var mute: String { String(localized: "talk.mute", defaultValue: "Turn the microphone off") }

    static var unmute: String { String(localized: "talk.unmute", defaultValue: "Turn the microphone on") }

    static var chat: String { String(localized: "talk.chat", defaultValue: "Type instead") }

    static var captions: String { String(localized: "talk.captions", defaultValue: "Show captions") }

    static var pomodoro: String { String(localized: "talk.pomodoro", defaultValue: "Pomodoro") }

    static var pomodoroPause: String { String(localized: "talk.pomodoroPause", defaultValue: "Pause") }

    static var pomodoroResume: String { String(localized: "talk.pomodoroResume", defaultValue: "Continue") }

    static var pomodoroSkip: String { String(localized: "talk.pomodoroSkip", defaultValue: "Next part") }

    static var pomodoroStop: String { String(localized: "talk.pomodoroStop", defaultValue: "Stop the pomodoro") }

    static var pomodoroHint: String {
      String(localized: "talk.pomodoroHint", defaultValue: "Opens pause, next part and stop")
    }

    static var cancelTimer: String { String(localized: "talk.cancelTimer", defaultValue: "Cancel this timer") }

    static var tapHint: String { String(localized: "talk.tapHint", defaultValue: "Tap to talk or to interrupt") }
  }

  enum Permissions {
    static var title: String { String(localized: "permissions.title", defaultValue: "Before we start") }

    static var subtitle: String {
      String(
        localized: "permissions.subtitle",
        defaultValue: "Mia works best with these. You can change them later in the Settings app.")
    }

    static var microphone: String { String(localized: "permissions.microphone", defaultValue: "Microphone") }

    static var microphoneReason: String {
      String(
        localized: "permissions.microphoneReason",
        defaultValue: "To hear you. Speech is recognized on this device.")
    }

    static var localNetwork: String { String(localized: "permissions.localNetwork", defaultValue: "Local network") }

    static var localNetworkReason: String {
      String(
        localized: "permissions.localNetworkReason",
        defaultValue: "To reach Home Assistant in your home.")
    }

    static var location: String { String(localized: "permissions.location", defaultValue: "Location") }

    static var locationReason: String {
      String(
        localized: "permissions.locationReason",
        defaultValue:
          "For the weather near you and the name of your suburb. Only Apple gets the position, to find that name.")
    }

    static var hintLocation: String {
      String(
        localized: "permissions.hintLocation",
        defaultValue: "Next, the device asks about your location.")
    }

    static var alarms: String { String(localized: "permissions.alarms", defaultValue: "Alarms") }

    static var alarmsReason: String {
      String(
        localized: "permissions.alarmsReason",
        defaultValue: "So that timers ring when Mia is closed.")
    }

    static var notifications: String { String(localized: "permissions.notifications", defaultValue: "Notifications") }

    static var notificationsReason: String {
      String(
        localized: "permissions.notificationsReason",
        defaultValue: "For reminders, and for answers while another app is open.")
    }

    static var hintAlarms: String {
      String(
        localized: "permissions.hintAlarms",
        defaultValue: "Next, the device asks about alarms.")
    }

    static var hintNotifications: String {
      String(localized: "permissions.hintNotifications", defaultValue: "The device will now ask about notifications.")
    }

    static var hintMicrophone: String {
      String(
        localized: "permissions.hintMicrophone",
        defaultValue: "Next, the device asks about the microphone.")
    }

    static var hintLocalNetwork: String {
      String(
        localized: "permissions.hintLocalNetwork",
        defaultValue: "Next, the device asks about the local network.")
    }

    static var hintTurnedOff: String {
      String(
        localized: "permissions.hintTurnedOff",
        defaultValue: "You can go on without it and allow it later in the Settings app.")
    }

    static var hintReady: String { String(localized: "permissions.hintReady", defaultValue: "All set.") }

    static var notAsked: String { String(localized: "permissions.notAsked", defaultValue: "Not asked yet") }

    static var allowed: String { String(localized: "permissions.allowed", defaultValue: "Allowed") }

    static var notAllowed: String { String(localized: "permissions.notAllowed", defaultValue: "Not allowed") }

    static var unclear: String { String(localized: "permissions.unclear", defaultValue: "Could not be checked") }

    static var settings: String { String(localized: "permissions.settings", defaultValue: "Open the Settings app") }

    static var proceed: String { String(localized: "permissions.proceed", defaultValue: "Continue") }
  }

  enum Setup {
    static var title: String { String(localized: "setup.title", defaultValue: "Set up Mia") }

    static var next: String { String(localized: "setup.next", defaultValue: "Next") }

    static var finish: String { String(localized: "setup.finish", defaultValue: "Start talking") }

    static var back: String { String(localized: "setup.back", defaultValue: "Back") }
  }

  enum Tasks {
    static var title: String {
      String(
        localized: "tasks.title",
        defaultValue: "Tasks")
    }

    static var today: String {
      String(
        localized: "tasks.today",
        defaultValue: "Today")
    }

    static var tomorrow: String {
      String(
        localized: "tasks.tomorrow",
        defaultValue: "Tomorrow")
    }

    static var later: String {
      String(
        localized: "tasks.later",
        defaultValue: "For the future")
    }

    static var done: String {
      String(
        localized: "tasks.done",
        defaultValue: "Done")
    }

    static var empty: String {
      String(
        localized: "tasks.empty",
        defaultValue: "No tasks yet")
    }

    static var emptyMessage: String {
      String(
        localized: "tasks.emptyMessage",
        defaultValue: "Say “Hey Mia, buy milk tomorrow” or tap plus.")
    }

    static var new: String {
      String(
        localized: "tasks.new",
        defaultValue: "New task")
    }

    static var edit: String {
      String(
        localized: "tasks.edit",
        defaultValue: "Task")
    }

    static var text: String {
      String(
        localized: "tasks.text",
        defaultValue: "What has to be done")
    }

    static var hasDay: String {
      String(
        localized: "tasks.hasDay",
        defaultValue: "On a day")
    }

    static var day: String {
      String(
        localized: "tasks.day",
        defaultValue: "Day")
    }

    static var markDone: String {
      String(
        localized: "tasks.markDone",
        defaultValue: "Mark as done")
    }

    static var markOpen: String {
      String(
        localized: "tasks.markOpen",
        defaultValue: "Mark as open")
    }
  }

  enum Reminders {
    static var title: String {
      String(
        localized: "reminders.title",
        defaultValue: "Reminders")
    }

    static var one: String {
      String(
        localized: "reminders.one",
        defaultValue: "Reminder")
    }

    static var timer: String {
      String(
        localized: "reminders.timer",
        defaultValue: "Time is up")
    }

    static var coming: String {
      String(
        localized: "reminders.coming",
        defaultValue: "Coming up")
    }

    static var past: String {
      String(
        localized: "reminders.past",
        defaultValue: "Not ticked off")
    }

    static var empty: String {
      String(
        localized: "reminders.empty",
        defaultValue: "No reminders yet")
    }

    static var emptyMessage: String {
      String(
        localized: "reminders.emptyMessage",
        defaultValue: "Say “Hey Mia, remind me at six to call the bank” or tap plus.")
    }

    static var new: String {
      String(
        localized: "reminders.new",
        defaultValue: "New reminder")
    }

    static var text: String {
      String(
        localized: "reminders.text",
        defaultValue: "What to remind you of")
    }

    static var time: String {
      String(
        localized: "reminders.time",
        defaultValue: "When")
    }

    static var tick: String {
      String(
        localized: "reminders.tick",
        defaultValue: "Tick off")
    }
  }

  enum Repeats {
    static var title: String {
      String(
        localized: "repeats.title",
        defaultValue: "Repeat")
    }

    static var never: String {
      String(
        localized: "repeats.never",
        defaultValue: "Never")
    }

    static var daily: String {
      String(
        localized: "repeats.daily",
        defaultValue: "Every day")
    }

    static var weekdays: String {
      String(
        localized: "repeats.weekdays",
        defaultValue: "On weekdays")
    }

    static var weekly: String {
      String(
        localized: "repeats.weekly",
        defaultValue: "Every week")
    }

    static var biweekly: String {
      String(
        localized: "repeats.biweekly",
        defaultValue: "Every two weeks")
    }

    static var monthly: String {
      String(
        localized: "repeats.monthly",
        defaultValue: "Every month")
    }

    static var monthEnd: String {
      String(
        localized: "repeats.monthEnd",
        defaultValue: "On the last day of the month")
    }

    static var yearly: String {
      String(
        localized: "repeats.yearly",
        defaultValue: "Every year")
    }
  }

  enum Lists {
    static var save: String {
      String(
        localized: "lists.save",
        defaultValue: "Save")
    }

    static var delete: String {
      String(
        localized: "lists.delete",
        defaultValue: "Delete")
    }
  }

  enum Activity {
    static var asleep: String {
      String(
        localized: "activity.asleep",
        defaultValue: "Mia is not listening. Tap to wake her.")
    }

    static var returnHint: String {
      String(
        localized: "activity.returnHint",
        defaultValue: "Tap to open Mia")
    }
  }

  enum Weather {
    static var title: String { String(localized: "weather.title", defaultValue: "Weather") }

    static var source: String { String(localized: "weather.source", defaultValue: "Source") }

    static var place: String { String(localized: "weather.place", defaultValue: "Place") }

    static var noPlace: String { String(localized: "weather.noPlace", defaultValue: "Not chosen") }

    static var now: String { String(localized: "weather.now", defaultValue: "Now") }

    static var nearest: String { String(localized: "weather.nearest", defaultValue: "Nearest forecast") }

    static var pickPlace: String {
      String(
        localized: "weather.pickPlace",
        defaultValue: "Pick a place or allow the location to see the forecast.")
    }

    static var followsLocation: String { String(localized: "weather.followsLocation", defaultValue: "Use my location") }

    static var tooFar: String {
      String(
        localized: "weather.tooFar",
        defaultValue: "This source has no place near you. Pick another place or source.")
    }

    static var notConnected: String {
      String(
        localized: "weather.notConnected",
        defaultValue: "Connect Home Assistant to use its weather.")
    }

    static var unavailable: String {
      String(
        localized: "weather.unavailable",
        defaultValue: "The weather source does not answer. Try again later.")
    }

    static var bureau: String { String(localized: "weather.bureau", defaultValue: "Bureau of Meteorology") }

    static var bureauCredit: String {
      String(
        localized: "weather.bureauCredit",
        defaultValue: "Australian Government Bureau of Meteorology, free public files for personal use.")
    }

    static var homeAssistant: String { String(localized: "weather.homeAssistant", defaultValue: "Home Assistant") }

    static var homeAssistantCredit: String {
      String(
        localized: "weather.homeAssistantCredit",
        defaultValue: "The first working weather entity of your Home Assistant.")
    }
  }

  enum Voices {
    static var title: String { String(localized: "voices.title", defaultValue: "Voice") }

    static var system: String { String(localized: "voices.system", defaultValue: "Apple voice") }

    static var systemDetail: String { String(localized: "voices.systemDetail", defaultValue: "Built in, no download") }

    static var full: String { String(localized: "voices.full", defaultValue: "Pokka") }

    static var mini: String { String(localized: "voices.mini", defaultValue: "Pokka Mini") }

    static var languages: String { String(localized: "voices.languages", defaultValue: "Russian, English") }

    static var license: String { String(localized: "voices.license", defaultValue: "Apache-2.0") }

    static var download: String { String(localized: "voices.download", defaultValue: "Download") }

    static var resume: String { String(localized: "voices.resume", defaultValue: "Continue download") }

    static var pause: String { String(localized: "voices.pause", defaultValue: "Pause") }

    static var retry: String { String(localized: "voices.retry", defaultValue: "Try again") }

    static var delete: String { String(localized: "voices.delete", defaultValue: "Delete") }

    static var deleteQuestion: String {
      String(
        localized: "voices.deleteQuestion",
        defaultValue: "Delete this voice from the device?")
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

    static var writing: String { String(localized: "voices.writing", defaultValue: "Speech recognition") }

    static var writer: String { String(localized: "voices.writer", defaultValue: "GigaAM v4") }

    static var writingFooter: String {
      String(
        localized: "voices.writingFooter",
        defaultValue: """
          Understands Russian and English without switching. Without it Mia listens with Apple's recognition, only in \
          the language chosen in Settings. GigaAM v4 by SaluteDevices, Core ML by smkrv.
          """)
    }

    static var deleteWriterQuestion: String {
      String(
        localized: "voices.deleteWriterQuestion",
        defaultValue: "Delete the recognition of both languages from the device?")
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
        defaultValue: "There is not enough space on the device.")
    }

    static var damaged: String {
      String(
        localized: "voices.damaged",
        defaultValue: "The file did not arrive correctly. Try again.")
    }
  }

  enum Claude {
    static var title: String {
      String(
        localized: "claude.title",
        defaultValue: "Claude")
    }

    static var key: String {
      String(
        localized: "claude.key",
        defaultValue: "API key")
    }

    static var connect: String {
      String(
        localized: "claude.connect",
        defaultValue: "Connect")
    }

    static var connecting: String {
      String(
        localized: "claude.connecting",
        defaultValue: "Checking the key…")
    }

    static var connected: String {
      String(
        localized: "claude.connected",
        defaultValue: "Connected")
    }

    static var disconnect: String {
      String(
        localized: "claude.disconnect",
        defaultValue: "Remove the key")
    }

    static var question: String {
      String(
        localized: "claude.question",
        defaultValue: "Remove the key from this device?")
    }

    static var footer: String {
      String(
        localized: "claude.footer",
        defaultValue:
          "Make a key in the Claude Console and paste it here. It is kept in the Keychain of this device. A Claude subscription does not work in other apps, the key is billed by use."
      )
    }

    static var next: String {
      String(
        localized: "claude.next",
        defaultValue:
          "Then choose a Claude model for the fast or the expert role in Settings. What you say, your assistant files and the names of your Home Assistant devices then go to Anthropic instead of OpenAI for that role."
      )
    }

    static var console: String {
      String(
        localized: "claude.console",
        defaultValue: "Open the Claude Console")
    }
  }

  enum Apple {
    static var footer: String {
      String(
        localized: "apple.footer",
        defaultValue:
          "Names, rooms and states of Apple Home stay on this device. The model gets only what you say, Mia finds the device here and answers by herself. Works while Mia is open on the screen."
      )
    }

    static var waiting: String {
      String(
        localized: "apple.waiting",
        defaultValue: "Waiting for access…")
    }

    static var refused: String {
      String(
        localized: "apple.refused",
        defaultValue: "Access to Apple Home is off. Allow it for Mia in the Settings app.")
    }

    static func devices(_ count: String) -> String {
      String(
        localized: "apple.devices",
        defaultValue: "Devices and scenes: \(count)")
    }

    static var smart: String {
      String(
        localized: "apple.smart",
        defaultValue: "Apple Intelligence helps when several devices fit.")
    }

    static var plain: String {
      String(
        localized: "apple.plain",
        defaultValue:
          "Apple Intelligence is not available here. Mia then asks for the full name when several devices fit.")
    }
  }

  enum Failure {
    static var badKey: String {
      String(
        localized: "failure.badKey",
        defaultValue: "The Claude key does not work. Check it in Settings, Claude.")
    }

    static var noCredit: String {
      String(
        localized: "failure.noCredit",
        defaultValue: "The Claude credit is used up. Add some in the Claude Console.")
    }

    static var tooMany: String {
      String(
        localized: "failure.tooMany",
        defaultValue: "Too many requests at once. Try again in a minute.")
    }

    static var refused: String {
      String(
        localized: "failure.refused",
        defaultValue: "The model does not want to answer this. Ask in other words or choose another model.")
    }

    static var notSaved: String {
      String(
        localized: "failure.notSaved",
        defaultValue: "The key could not be saved on this device.")
    }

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
        defaultValue: "No connection to the model. Check the internet and try again.")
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
        defaultValue: "The model is not available right now. Try again in a minute.")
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

  /// What Mia says, and the words of the voice screen that belong to the conversation. They come from the same catalog in
  /// the language of the conversation, everything else follows the device.
  struct Speech {
    let language: ConversationLanguage

    init(_ language: ConversationLanguage) { self.language = language }

    var hint: String { text("speech.hint", defaultValue: "Say “Hey Mia”") }

    var ready: String { text("speech.ready", defaultValue: "Ready") }

    var listening: String { text("speech.listening", defaultValue: "Listening") }

    var thinking: String { text("speech.thinking", defaultValue: "Thinking") }

    var speaking: String { text("speech.speaking", defaultValue: "Speaking") }

    var ringing: String { text("speech.ringing", defaultValue: "Ringing") }

    /// How to end the bell.
    var ringingHint: String { text("speech.ringingHint", defaultValue: "Say “Stop” or tap the screen") }

    /// Said and shown when a timer is over, with what it was for.
    var timerEnd: String { text("speech.timerEnd", defaultValue: "Time is up") }

    var reminder: String { text("speech.reminder", defaultValue: "Reminder") }

    var off: String { text("speech.off", defaultValue: "Not listening") }

    var muted: String { text("speech.muted", defaultValue: "Muted") }

    var mutedHint: String { text("speech.mutedHint", defaultValue: "The microphone is off") }

    var noMicrophone: String {
      text("speech.noMicrophone", defaultValue: "Allow the microphone for me in the Settings app.")
    }

    var noSound: String { text("speech.noSound", defaultValue: "The microphone gives no sound. Trying again.") }

    var noLanguage: String { text("speech.noLanguage", defaultValue: "This device does not recognize English speech.") }

    var noSpeechFiles: String {
      text("speech.noSpeechFiles", defaultValue: "The speech files could not be downloaded. Check the internet.")
    }

    var failed: String { text("speech.failed", defaultValue: "I stopped hearing you. Trying again.") }

    /// For a request without the part that matters.
    func question(_ kind: OpenRequest.Kind) -> String {
      switch kind {
      case .task: text("speech.askTask", defaultValue: "What should I write down?")
      case .reminder: text("speech.askReminder", defaultValue: "What should I remind you about?")
      case .timer: text("speech.askTimer", defaultValue: "For how long?")
      }
    }

    /// Said while a big model thinks. Some are like an assistant, some are for a smile.
    var thinkingFillers: [String] {
      [
        text("speech.thinking1", defaultValue: "Ooh, my brain is boiling, let me think this over."),
        text("speech.thinking2", defaultValue: "Let me rummage around a bit, then I will tell you."),
        text("speech.thinking3", defaultValue: "Let me think."),
        text("speech.thinking4", defaultValue: "Hang on, it is coming."),
        text("speech.thinking5", defaultValue: "Wait, the gears are already turning."),
        text("speech.thinking6", defaultValue: "One second, I am herding my thoughts."),
        text("speech.thinking7", defaultValue: "One moment, I am asking the smart part of me."),
        text("speech.thinking8", defaultValue: "Right, let me work this out."),
        text("speech.thinking9", defaultValue: "Stay right there, I am working on it."),
        text("speech.thinking10", defaultValue: "Thinking already. Can you hear it creak?"),
        text("speech.thinking11", defaultValue: "Give me a moment to come up with something clever."),
        text("speech.thinking12", defaultValue: "Right, switching on both brain cells."),
      ]
    }

    /// Said while a model looks something up.
    var lookupFillers: [String] {
      [
        text("speech.lookup1", defaultValue: "Wait, let me check."),
        text("speech.lookup2", defaultValue: "Let me get this exactly right."),
        text("speech.lookup3", defaultValue: "Oh, let me look in my notes."),
        text("speech.lookup4", defaultValue: "One second, looking."),
        text("speech.lookup5", defaultValue: "I will take a look and tell you."),
        text("speech.lookup6", defaultValue: "One moment, checking."),
        text("speech.lookup7", defaultValue: "Let me find out."),
        text("speech.lookup8", defaultValue: "Running to have a look."),
      ]
    }

    // MARK: - Done on the phone

    var tomorrow: String { text("speech.tomorrow", defaultValue: "tomorrow") }

    var taskDone: String { text("speech.taskDone", defaultValue: "Ticked off.") }

    var taskDeleted: String { text("speech.taskDeleted", defaultValue: "Deleted.") }

    /// Asked before the whole list goes.
    func deleteAll(_ count: Int) -> String {
      let number = SpokenWords.spelled(count, isRussian: language == .russian, isFeminine: true, isSubject: true)

      return text("speech.deleteAll", defaultValue: "Tasks on the list: \(number). Delete them all?")
    }

    /// After a no.
    var leftAlone: String { text("speech.leftAlone", defaultValue: "All right, I will leave it.") }

    var cancelled: String { text("speech.cancelled", defaultValue: "Cancelled.") }

    var noTimers: String { text("speech.noTimers", defaultValue: "No timer is running.") }

    /// `day` goes after «на»: «завтра», «пятницу».
    func taskAdded(_ day: String?) -> String {
      guard let day else { return text("speech.taskAdded", defaultValue: "Added.") }

      return text("speech.taskAddedFor", defaultValue: "Added for \(day).")
    }

    func taskMoved(_ day: String?) -> String {
      guard let day else { return text("speech.taskMoved", defaultValue: "Moved.") }

      return text("speech.taskMovedTo", defaultValue: "Moved to \(day).")
    }

    func timerSet(_ length: String) -> String {
      text("speech.timerSet", defaultValue: "The timer is set for \(length).")
    }

    func reminderSet(_ time: String) -> String {
      text("speech.reminderSet", defaultValue: "I will remind you \(time).")
    }

    /// «В девять часов», "at three PM".
    func atHour(_ hour: Int) -> String {
      let time =
        language == .russian
        ? spelled(.seconds(hour * 3_600), [.hours])
        : SpokenWords.spelled((hour + 11) % 12 + 1, isRussian: false, isFeminine: false) + (hour < 12 ? " AM" : " PM")

      return text("speech.atTime", defaultValue: "at \(time)")
    }

    func timeLeft(_ seconds: Double) -> String {
      let minutes = (seconds / 60).rounded()
      let time =
        minutes < 1 ? spelled(.seconds(seconds), [.seconds]) : spelled(.seconds(minutes * 60), [.hours, .minutes])

      return text("speech.timeLeft", defaultValue: "\(time) left.")
    }

    var noTasks: String { text("speech.noTasks", defaultValue: "Nothing is planned.") }

    /// Tasks by day, as sentences.
    func tasks(_ sections: [(TodoSection, [String])]) -> String {
      let filled = sections.filter { !$0.1.isEmpty }

      guard !filled.isEmpty else { return noTasks }

      return filled.map { section, tasks in
        let list = tasks.formatted(.list(type: .and).locale(language.locale))

        return switch section {
        case .today: text("speech.tasksToday", defaultValue: "Today: \(list).")
        case .tomorrow: text("speech.tasksTomorrow", defaultValue: "Tomorrow: \(list).")
        case .later, .done: text("speech.tasksLater", defaultValue: "Later: \(list).")
        }
      }
      .joined(separator: " ")
    }

    /// With numbers as words.
    private func spelled(_ length: Duration, _ units: Set<Duration.UnitsFormatStyle.Unit>) -> String {
      let text = length.formatted(
        .units(allowed: units, width: .wide, fractionalPart: .hide).locale(language.locale))

      return SpokenWords.spelled(text.split { !$0.isLetter && !$0.isNumber }.map(String.init)).joined(separator: " ")
    }

    // Said and shown when there is no answer.
    var noNetwork: String { text("speech.noNetwork", defaultValue: "The network is not available.") }

    var noLimit: String { text("speech.noLimit", defaultValue: "The limit of your plan is used up.") }

    var noAccess: String { text("speech.noAccess", defaultValue: "I have no access to the model. Check the account in Settings.") }

    var busy: String { text("speech.busy", defaultValue: "The model is not available right now. Try again in a minute.") }

    var refused: String { text("speech.refused", defaultValue: "The model does not want to answer this.") }

    var cutOff: String { text("speech.cutOff", defaultValue: "The answer was cut off. Ask again.") }

    var serverError: String { text("speech.serverError", defaultValue: "The model answered with an error.") }

    /// Stands in the history that a model gets, in the place of what must not leave the phone.
    var appleShared: String {
      text("speech.appleShared", defaultValue: "Done, you have heard the result.")
    }

    /// A reading of Apple Home. Numbers are written as words, the voice reads them better.
    func appleValue(_ property: AppleDevice.Property, _ value: Double, _ kind: AppleDevice.Kind) -> String {
      let number = Int(value.rounded()).formatted(.number.locale(language.locale))
      let formatter = NumberFormatter()
      formatter.numberStyle = .spellOut
      formatter.locale = language.locale
      let words = formatter.string(from: NSNumber(value: Int(value.rounded()))) ?? number

      return switch property {
      case .power: value == 0 ? stateOff : stateOn
      case .opening: HomeKitMap.isOpen(value, kind) ? stateOpen : stateClosed
      case .lock: value == 1 ? stateLocked : stateUnlocked
      case .motion: value == 0 ? stateQuiet : stateMotion
      case .position: value == 0 ? stateClosed : statePosition(words)
      case .brightness: stateBrightness(words)
      case .temperature: stateTemperature(words)
      case .target: stateTarget(words)
      case .humidity: stateHumidity(words)
      case .battery: stateBattery(words)
      }
    }

    /// Said after a command that needed no model.
    func homeCommand(_ action: HomeCommand.Action) -> String {
      switch action {
      case .on: appleOn
      case .off: appleOff
      case .open: appleOpening
      case .close: appleClosing
      }
    }

    var appleOn: String {
      text("speech.appleOn", defaultValue: "Switched on.")
    }

    var appleOff: String {
      text("speech.appleOff", defaultValue: "Switched off.")
    }

    var appleOpening: String {
      text("speech.appleOpening", defaultValue: "Opening.")
    }

    var appleClosing: String {
      text("speech.appleClosing", defaultValue: "Closing.")
    }

    var appleLocked: String {
      text("speech.appleLocked", defaultValue: "Locked.")
    }

    var appleUnlocked: String {
      text("speech.appleUnlocked", defaultValue: "Unlocked.")
    }

    var appleDone: String {
      text("speech.appleDone", defaultValue: "Done.")
    }

    var appleNone: String {
      text("speech.appleNone", defaultValue: "I found nothing like that in Apple Home.")
    }

    var appleFailed: String {
      text("speech.appleFailed", defaultValue: "Apple Home did not do that.")
    }

    var appleOpenMe: String {
      text("speech.appleOpenMe", defaultValue: "Apple Home works only while I am open on the screen.")
    }

    func appleSeveral(_ names: String) -> String {
      text("speech.appleSeveral", defaultValue: "Several fit: \(names). Say it again with the full name.")
    }

    func appleFullName(_ name: String) -> String {
      text("speech.appleFullName", defaultValue: "There is \(name). Say it again with this name.")
    }

    func appleOpens(_ name: String) -> String {
      text("speech.appleOpens", defaultValue: "The scene \(name) opens the house. Start it in the Home app.")
    }

    var stateOn: String {
      text("speech.stateOn", defaultValue: "on")
    }

    var stateOff: String {
      text("speech.stateOff", defaultValue: "off")
    }

    var stateOpen: String {
      text("speech.stateOpen", defaultValue: "open")
    }

    var stateClosed: String {
      text("speech.stateClosed", defaultValue: "closed")
    }

    var stateLocked: String {
      text("speech.stateLocked", defaultValue: "locked")
    }

    var stateUnlocked: String {
      text("speech.stateUnlocked", defaultValue: "not locked")
    }

    var stateMotion: String {
      text("speech.stateMotion", defaultValue: "someone is there")
    }

    var stateQuiet: String {
      text("speech.stateQuiet", defaultValue: "nobody is there")
    }

    func statePosition(_ number: String) -> String {
      text("speech.statePosition", defaultValue: "open by \(number) percent")
    }

    func stateBrightness(_ number: String) -> String {
      text("speech.stateBrightness", defaultValue: "brightness \(number)")
    }

    func stateTemperature(_ number: String) -> String {
      text("speech.stateTemperature", defaultValue: "temperature \(number)")
    }

    func stateTarget(_ number: String) -> String {
      text("speech.stateTarget", defaultValue: "set to \(number)")
    }

    func stateHumidity(_ number: String) -> String {
      text("speech.stateHumidity", defaultValue: "humidity \(number)")
    }

    func stateBattery(_ number: String) -> String {
      text("speech.stateBattery", defaultValue: "battery \(number)")
    }

    // MARK: - Pomodoro

    var pomodoroStarted: String { text("speech.pomodoroStarted", defaultValue: "Pomodoro is on. Twenty-five minutes of work.") }

    var pomodoroAlready: String { text("speech.pomodoroAlready", defaultValue: "Pomodoro is already on.") }

    var pomodoroNone: String { text("speech.pomodoroNone", defaultValue: "No pomodoro is on.") }

    var pomodoroHeld: String { text("speech.pomodoroHeld", defaultValue: "Paused.") }

    var pomodoroGoesOn: String { text("speech.pomodoroGoesOn", defaultValue: "Going on.") }

    /// Beside the part, on the screen.
    var pomodoroPause: String { text("speech.pomodoroPause", defaultValue: "Paused") }

    var pomodoroBreak: String { text("speech.pomodoroBreak", defaultValue: "Break") }

    var pomodoroLongBreak: String { text("speech.pomodoroLongBreak", defaultValue: "Long break") }

    /// Short, for the screen.
    func pomodoroRound(_ round: Int) -> String {
      let round = "\(round)"

      return text("speech.pomodoroRound", defaultValue: "Work \(round) of 4")
    }

    func pomodoroWork(_ round: Int) -> String {
      let number = spelledRound(round)

      return text("speech.pomodoroWork", defaultValue: "Work, round \(number) of four.")
    }

    /// Said when a break is over.
    func pomodoroToWork(_ round: Int) -> String {
      let number = spelledRound(round)

      return text("speech.pomodoroToWork", defaultValue: "Back to work, round \(number) of four.")
    }

    func pomodoroRest(_ length: TimeInterval) -> String {
      let time = spelled(.seconds(length), [.minutes])

      return text("speech.pomodoroRest", defaultValue: "Break, \(time).")
    }

    func pomodoroLongRest(_ length: TimeInterval) -> String {
      let time = spelled(.seconds(length), [.minutes])

      return text("speech.pomodoroLongRest", defaultValue: "Long break, \(time).")
    }

    func pomodoroStopped(_ rounds: Int) -> String {
      text("speech.pomodoroStopped", defaultValue: "Pomodoro is off.") + pomodoroDone(rounds)
    }

    func pomodoroOver(_ rounds: Int) -> String {
      text("speech.pomodoroOver", defaultValue: "The pomodoro is over.") + pomodoroDone(rounds)
    }

    private func pomodoroDone(_ rounds: Int) -> String {
      guard rounds > 0 else { return "" }

      let number = spelledRound(rounds)

      return " " + text("speech.pomodoroDone", defaultValue: "Rounds done: \(number).")
    }

    private func spelledRound(_ round: Int) -> String {
      SpokenWords.spelled(round, isRussian: language == .russian, isFeminine: false)
    }

    /// What to say to try an ability, for Settings.
    func example(_ ability: Ability) -> String {
      switch ability {
      case .pomodoro: text("speech.example.pomodoro", defaultValue: "Start a pomodoro")
      case .timer: text("speech.example.timer", defaultValue: "Set a timer for ten minutes")
      case .reminder: text("speech.example.reminder", defaultValue: "Remind me tomorrow at nine AM to call the bank")
      case .tasks: text("speech.example.tasks", defaultValue: "Add a task for tomorrow: buy milk")
      case .home: text("speech.example.home", defaultValue: "Turn off the fan")
      case .homeQuestion: text("speech.example.homeQuestion", defaultValue: "What is the temperature in the bedroom?")
      case .weather: text("speech.example.weather", defaultValue: "Will it rain tomorrow?")
      case .prices: text("speech.example.prices", defaultValue: "What is the euro worth today?")
      case .memory: text("speech.example.memory", defaultValue: "Remember that my cat is called Tom")
      case .advice: text("speech.example.advice", defaultValue: "How do I get coffee out of a shirt?")
      case .web: text("speech.example.web", defaultValue: "Find out what is on at the cinema tonight")
      }
    }

    /// To try a voice.
    var sample: String {
      text("speech.sample", defaultValue: "Hi, I'm Mia. The kitchen light is on, and the garage is already closed.")
    }

    private func text(_ key: StaticString, defaultValue: String.LocalizationValue) -> String {
      String(localized: LocalizedStringResource(key, defaultValue: defaultValue, locale: language.locale))
    }
  }
}
