#if DEBUG
  import Foundation

  /// An app state without network or Keychain, for previews and simulator screenshots.
  nonisolated final class MemoryStore: SecretStore, @unchecked Sendable {
    private let lock = NSLock()
    private var items: [String: Data]

    init(_ items: [String: Data] = [:]) { self.items = items }

    func load(_ name: String) -> Data? { lock.withLock { items[name] } }

    func save(_ data: Data, as name: String) { lock.withLock { items[name] = data } }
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
      defaults.set(true, forKey: "hasSeenPlanNotice")
      defaults.set(UserDefaults.standard.string(forKey: "sample") != "setup", forKey: "hasFinishedSetup")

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
        messages: messages)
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
