import Foundation
import Observation

/// A system that runs the home. To add one, write a type like this and give it to `HomeService` in `AppModel`.
protocol HomeProvider: AnyObject {
  var id: String { get }
  var title: String { get }
  var tools: [any MiaTool] { get }
  /// What the model is told about the home. Empty: nothing is connected.
  var prompt: String { get }
  /// Names the recognition on this phone should expect. They are not sent anywhere.
  var hints: [String] { get }
  /// It has been chosen, or the app starts with it.
  func start()
  /// Another one has been chosen. What was connected stays saved.
  func stop()
  /// Looks for new devices when that is due.
  func refresh() async
  /// The call for a command that is clear without a model.
  func command(in text: String, _ language: ConversationLanguage) -> ToolCall?
  /// The same when the words are already taken apart.
  func command(_ action: HomeCommand.Action, _ target: [String], _ language: ConversationLanguage) -> ToolCall?
  /// Connects ahead of a request.
  func warm() async
}

extension HomeProvider {
  func command(in text: String, _ language: ConversationLanguage) -> ToolCall? { nil }

  func command(_ action: HomeCommand.Action, _ target: [String], _ language: ConversationLanguage) -> ToolCall? { nil }

  func warm() async {}
}

/// Knows which system runs the home. Exactly one is in use, so nobody has to ask which of two a lamp belongs to.
@Observable
final class HomeService {
  let homeAssistant: HomeAssistant
  let providers: [any HomeProvider]
  private(set) var current: any HomeProvider

  @ObservationIgnored private let defaults: UserDefaults

  private static let key = "homeProvider"

  var tools: [any MiaTool] { current.tools }
  var prompt: String { current.prompt }
  var hints: [String] { current.hints }

  /// For the weather of Home Assistant.
  var connection: HomeConnection? { current === homeAssistant ? homeAssistant.connection : nil }

  init(homeAssistant: HomeAssistant, others: [any HomeProvider], defaults: UserDefaults) {
    self.homeAssistant = homeAssistant
    providers = [homeAssistant] + others
    self.defaults = defaults
    let id = defaults.string(forKey: Self.key)
    current = others.first { $0.id == id } ?? homeAssistant
  }

  func start() { current.start() }

  func use(_ id: String) {
    guard id != current.id, let provider = providers.first(where: { $0.id == id }) else { return }

    current.stop()
    current = provider
    defaults.set(id, forKey: Self.key)
    provider.start()
  }

  func refresh() async { await current.refresh() }

  func command(in text: String, _ language: ConversationLanguage) -> ToolCall? { current.command(in: text, language) }

  func command(_ action: HomeCommand.Action, _ target: [String], _ language: ConversationLanguage) -> ToolCall? {
    current.command(action, target, language)
  }

  func warm() async { await current.warm() }
}
