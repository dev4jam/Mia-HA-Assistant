#if DEBUG
  import MiaTheme
  import MiaUI
  import SwiftUI

  /// All states of the dial at once, for screenshots.
  struct DialSamples: View {
    var body: some View {
      LazyVGrid(columns: [GridItem(), GridItem()], spacing: Spacing.xxxl) {
        ForEach([TalkMood.waiting, .listening, .thinking, .speaking], id: \.self) { mood in
          Dial(mode: mood.dial, level: 0.8) { _ in Pill("\(mood)", isStrong: mood == .listening || mood == .speaking) }
        }
      }
      .padding(Spacing.xxl)
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      .background(Color.surface.ignoresSafeArea())
    }
  }

  /// The picture of the app icon, 1024 pixels wide on a phone with three pixels to the point. `./icon.sh` takes it.
  struct IconSample: View {
    private static let side = 1024.0 / 3

    var body: some View {
      Dial(mode: .sound(isLive: true), level: 0.85) { size in
        VStack(spacing: size * 0.015) {
          Text(verbatim: "Mia")
            .font(Typography.clock(size * 0.2))
            .foregroundStyle(Color.textPrimary)

          Pill("Ready", isStrong: true)
            .environment(\.sizeFactor, size / 235)
        }
        .fixedSize()
      }
      .padding(Self.side * 0.055)
      .frame(width: Self.side, height: Self.side)
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      .background(Color.surface)
      .ignoresSafeArea()
      .statusBarHidden()
      .persistentSystemOverlays(.hidden)
    }
  }

  /// An app state without network or Keychain, for previews and simulator screenshots.
  nonisolated final class MemoryStore: SecretStore, @unchecked Sendable {
    private let lock = NSLock()
    private var items: [String: Data]

    init(_ items: [String: Data] = [:]) { self.items = items }

    func load(_ name: String) -> Data? { lock.withLock { items[name] } }

    func save(_ data: Data, as name: String) { lock.withLock { items[name] = data } }
  }

  /// The last permission is not asked yet, the others are allowed. `-sample refused` shows a refusal.
  final class SampleGate: PermissionGate {
    private var statuses: [AppPermission: AppPermission.Status] =
      UserDefaults.standard.string(forKey: "sample") == "refused"
      ? [
        .microphone: .turnedOff, .localNetwork: .granted, .location: .granted, .alarms: .granted,
        .notifications: .granted,
      ]
      : [.microphone: .granted, .localNetwork: .granted, .location: .granted, .alarms: .granted]

    func isAsked(_ permission: AppPermission) -> Bool { statuses[permission] != nil }

    func status(of permission: AppPermission) async -> AppPermission.Status { statuses[permission] ?? .notAsked }

    func request(_ permission: AppPermission) async -> AppPermission.Status {
      statuses[permission] = .granted

      return .granted
    }
  }

  /// Everything is allowed, for samples of other screens.
  final class OpenGate: PermissionGate {
    func isAsked(_ permission: AppPermission) -> Bool { true }

    func status(of permission: AppPermission) async -> AppPermission.Status { .granted }

    func request(_ permission: AppPermission) async -> AppPermission.Status { .granted }
  }

  extension AppModel {
    static func sample(isSignedIn: Bool = true, messages: [ChatMessage] = AppModel.sampleMessages) -> AppModel {
      let registration = Registration(
        clientID: "oaiapp_sample",
        identity: Identity(subject: "user", email: "name@example.com", name: nil),
        tokens: isSignedIn
          ? .init(
            accessToken: "sample", refreshToken: "sample", idToken: "sample", scopes: [OAuth.planScope],
            expiresAt: .distantFuture) : nil)
      let store = MemoryStore(["registration": (try? JSONEncoder().encode(registration)) ?? Data()])
      let defaults = UserDefaults(suiteName: "sample") ?? .standard
      defaults.removePersistentDomain(forName: "sample")
      let isAsking = ["permissions", "refused"].contains(UserDefaults.standard.string(forKey: "sample"))
      defaults.set(!isAsking, forKey: PermissionsModel.passedKey)
      defaults.set(true, forKey: "hasSeenPlanNotice")
      defaults.set(UserDefaults.standard.string(forKey: "theme") != "system", forKey: "followsDaylight")
      defaults.set(UserDefaults.standard.string(forKey: "sample") != "setup", forKey: "hasFinishedSetup")

      if UserDefaults.standard.string(forKey: "sample") == "apple" { defaults.set("apple", forKey: "homeProvider") }

      if UserDefaults.standard.string(forKey: "sample") == "pomodoro" {
        PomodoroStore.save(Pomodoro(text: "Сценарий", start: .now.addingTimeInterval(-2_364)), in: defaults)
      }

      let persona = Persona(folder: .temporaryDirectory.appending(path: "SampleAgent"))
      try? persona.save("- The cat is called Tom.", as: .memory)

      let model = AppModel(
        store: store, defaults: defaults,
        persona: persona,
        voiceFolder: .temporaryDirectory.appending(path: "SampleVoices"),
        models: [
          Model(slug: "gpt-6-luna", displayName: "GPT-6 Luna", visibility: "list"),
          Model(slug: "gpt-6.3-astra", displayName: "GPT-6.3 Astra", visibility: "list"),
        ],
        messages: messages, container: Database.open(isStored: false), gate: isAsking ? SampleGate() : OpenGate())
      let hobart = Coordinate(latitude: -42.8806, longitude: 147.325)
      model.weather.use(
        WeatherPlace(id: "IDT16710/TAS_PT021", name: "Hobart", region: "Tasmania", coordinate: hobart))
      let day = { Calendar.current.date(byAdding: .day, value: $0, to: .now) }
      model.todos.add("Купить молоко и сыр", on: day(0))
      model.todos.add("Позвонить в мастерскую насчёт велосипеда, узнать про тормоза и новую цепь", on: day(0))
      model.todos.add("Забрать посылку", on: day(1))
      model.todos.add("Записаться к стоматологу", on: day(5))
      model.todos.add("Разобрать фотографии", on: nil)

      for text in ["Полить цветы", "Заказать корм коту"] {
        if let done = model.todos.add(text, on: day(0)) { model.todos.setDone(done, true) }
      }

      if UserDefaults.standard.string(forKey: "sample") == "reminders" {
        Task {
          await model.alerts.addReminder("Выключить духовку", at: .now.addingTimeInterval(1))
          await model.alerts.addReminder("Позвонить в банк", at: .now.addingTimeInterval(7_200))
          await model.alerts.addReminder("Отправить счета", at: .now, every: .monthEnd)
          await model.alerts.addReminder("Полить цветы на балконе", at: .now.addingTimeInterval(100_000))
        }
      }

      if UserDefaults.standard.string(forKey: "sample") == "timers" {
        Task {
          await model.alerts.addTimer(272, text: "макароны")
          await model.alerts.addTimer(1_500, text: "пирог")
        }
      }

      if UserDefaults.standard.string(forKey: "sample") == "offline" {
        Task {
          try? await Task.sleep(for: .seconds(3))
          model.setTalking(false)
          model.talk.pretend(.waiting, "")
          model.answerer.show(.network)
        }
      }

      if UserDefaults.standard.string(forKey: "sample") == "hearing" { Task { await hear(model) } }

      if UserDefaults.standard.string(forKey: "sample") == "saying" { Task { await say(model) } }

      model.log.add(
        .init(
          date: .now, model: "GPT-6 Luna", role: .fast, firstText: .milliseconds(640), total: .milliseconds(1_180),
          isSuccess: true))
      model.log.add(
        .init(
          date: .now, model: "GPT-6.3 Astra", role: .expert, firstText: nil, total: .milliseconds(900),
          isSuccess: false))

      return model
    }

    /// Phrases as the writer has them, piece by piece, with a word that is put right.
    private static func hear(_ model: AppModel) async {
      let phrases = [
        ["Запиши.", "Запиши на завтра.", "Запиши на завтра забрать.", "Запиши на завтра забрать по сыну.",
          "Запиши на завтра забрать посылку и.", "Запиши на завтра забрать посылку и купить молоко."],
        ["Remind me.", "Remind me on Friday.", "Remind me on Friday to pay the.",
          "Remind me on Friday to pay the internet bill, and then.",
          "Remind me on Friday to pay the internet bill, and then turn off the lights.",
          "Remind me on Friday to pay the internet bill, and then turn off the lights in the living room and.",
          "Remind me on Friday to pay the internet bill, and then turn off the lights in the living room and close the "
            + "garage before it starts to rain."],
      ]
      try? await Task.sleep(for: .seconds(3))
      model.setTalking(false)

      while !Task.isCancelled {
        for phrase in phrases {
          model.talk.pretend(.listening, "")
          try? await Task.sleep(for: .seconds(1))

          for text in phrase {
            model.talk.pretend(.listening, text)
            try? await Task.sleep(for: .milliseconds(480))
          }

          try? await Task.sleep(for: .seconds(1))
          model.talk.pretend(.answering, phrase.last ?? "")
          try? await Task.sleep(for: .seconds(2))
        }
      }
    }

    /// Answers as they are said, a short one and a long one.
    private static func say(_ model: AppModel) async {
      let answers = [
        "Открываю.",
        "Секунду, смотрю. Дождь начнётся после 15:00 и закончится к вечеру. Зонт лучше взять, ветер слабый.",
        "Three or four runs a week are enough. Every day is a sure way to an injury, because the tendons need about 48 "
          + "hours to recover. Start with twenty minutes at a pace that lets you talk, add ten percent a week, and keep "
          + "one day for strength. If something hurts for more than two days, stop and rest until it is gone.",
      ]
      try? await Task.sleep(for: .seconds(3))
      model.setTalking(false)

      while !Task.isCancelled {
        for answer in answers {
          model.talk.pretend(.answering, "")
          try? await Task.sleep(for: .seconds(1))
          model.speaker.pretend(answer)
          try? await Task.sleep(for: .seconds(Double(answer.count) / 14 + 1.5))
          model.speaker.stop()
          model.talk.pretend(.listening, "")
          try? await Task.sleep(for: .seconds(1))
        }
      }
    }

    static var sampleMessages: [ChatMessage] {
      [
        ChatMessage(role: .user, text: "Стоит ли бегать каждый день?"),
        ChatMessage(role: .assistant, text: "Три-четыре раза в неделю хватит. Каждый день - верный путь к травме."),
        ChatMessage(role: .user, text: "А если медленно?"),
        ChatMessage(role: .assistant, status: .waiting),
      ]
    }
  }
#endif
