import Foundation

nonisolated enum Provider: Sendable { case openAI, claude }

nonisolated struct Model: Decodable, Equatable, Identifiable, Sendable {
  let slug: String
  let displayName: String
  let visibility: String?
  var provider = Provider.openAI
  /// Older Claude models cannot be told how much to think.
  var hasEffort = true

  var id: String { slug }

  enum CodingKeys: String, CodingKey {
    case slug
    case displayName = "display_name"
    case visibility
  }
}

nonisolated struct ModelCatalog: Decodable, Sendable {
  let models: [Model]

  /// The models meant for a picker, in the server's order.
  var visible: [Model] { models.filter { $0.visibility == "list" } }
}

/// The two jobs a model can have.
nonisolated enum ModelRole: String, CaseIterable, Codable, Identifiable, Sendable {
  case fast
  case expert

  var id: Self { self }

  /// Used until the user picks a model, first available one wins.
  var preferred: [String] {
    switch self {
    case .fast: ["gpt-6-luna", "gpt-5.6-luna", "gpt-6-sol"]
    case .expert: ["gpt-6.3-astra", "gpt-6-sol"]
    }
  }

  func model(chosen: String?, in models: [Model]) -> Model? {
    let wanted = [chosen].compactMap(\.self) + preferred

    return wanted.lazy.compactMap { slug in models.first { $0.slug == slug } }.first ?? models.first
  }
}

nonisolated enum Effort: String, CaseIterable, Codable, Identifiable, Sendable {
  case low
  case medium
  case high

  var id: Self { self }
}
