import Foundation
import Observation

/// The key of the Claude API and the models it opens. The key is made and entered by the owner.
@Observable
final class ClaudeAccount {
  enum State: Equatable { case notSet, connecting, ready, failed(BrainError) }

  private(set) var state: State
  /// Kept from the last time, so a chosen model is there before the network is.
  private(set) var models: [Model]

  @ObservationIgnored private let store: SecretStore
  @ObservationIgnored private let defaults: UserDefaults
  @ObservationIgnored private let client: ClaudeClient

  private static let keyName = "claudeKey"
  private static let modelsName = "claudeModels"

  init(store: SecretStore, defaults: UserDefaults, session: WebSession) {
    self.store = store
    self.defaults = defaults
    client = ClaudeClient(session: session) { nil }
    models = defaults.data(forKey: Self.modelsName).map(ClaudeCatalog.models) ?? []
    state = .notSet

    if key == nil { models = [] } else { state = .ready }
  }

  var key: String? {
    (try? store.load(Self.keyName)).map { String(decoding: $0, as: UTF8.self) }.flatMap { $0.isEmpty ? nil : $0 }
  }

  /// Tries the key and keeps it only when it works.
  func connect(_ key: String) async {
    let key = key.trimmingCharacters(in: .whitespacesAndNewlines)

    guard !key.isEmpty, state != .connecting else { return }

    state = .connecting

    guard await load(key) else { return }

    do { try store.save(Data(key.utf8), as: Self.keyName) } catch {
      models = []
      state = .failed(.notSaved)
    }
  }

  /// Looks for new models. Without a network the known ones stay.
  func refresh() async {
    guard state != .connecting, let key else { return }

    _ = await load(key)
  }

  func disconnect() {
    try? store.save(Data(), as: Self.keyName)
    defaults.removeObject(forKey: Self.modelsName)
    models = []
    state = .notSet
  }

  private func load(_ key: String) async -> Bool {
    do {
      let data = try await client.models(key)
      models = ClaudeCatalog.models(data)
      defaults.set(data, forKey: Self.modelsName)
      state = models.isEmpty ? .failed(.noModel) : .ready

      return !models.isEmpty
    } catch {
      state = .failed(error as? BrainError ?? .network)

      return false
    }
  }
}

nonisolated enum ClaudeCatalog {
  /// The newest model of every line, in the order of the server, which puts the newest first.
  static func models(_ data: Data) -> [Model] {
    let list = (try? JSONDecoder().decode(JSONValue.self, from: data))?["data"]?.array ?? []
    var lines: Set<String> = []

    return list.compactMap { entry in
      guard let slug = entry["id"]?.string, lines.insert(entry["line"]?.string ?? slug).inserted else { return nil }

      let abilities = entry["capabilities"]
      let hasEffort =
        abilities?["effort"]?["supported"]?.bool == true
        && abilities?["thinking"]?["types"]?["adaptive"]?["supported"]?.bool == true

      return Model(
        slug: slug, displayName: entry["display_name"]?.string ?? slug, visibility: nil, provider: .claude,
        hasEffort: hasEffort)
    }
  }
}
