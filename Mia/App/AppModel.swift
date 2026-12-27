import Foundation
import Observation

/// Creates the app's parts once and hands them to the views.
@Observable
final class AppModel {
  let account: Account
  let settings: AppSettings
  let log: RequestLog
  let library: ModelLibrary
  let persona: Persona
  let conversation: Conversation
  /// OpenAI did not confirm the last sign-out. Shown once on the sign-in screen.
  var isSignOutUnconfirmed = false

  init(
    store: SecretStore = KeychainStore(service: Bundle.main.bundleIdentifier ?? "Mia"),
    defaults: UserDefaults = .standard,
    session: URLSession = AppModel.makeSession(),
    persona: Persona = Persona(),
    models: [Model] = [],
    messages: [ChatMessage] = []
  ) {
    account = Account(store: store, server: AuthServer(session: session))
    settings = AppSettings(defaults: defaults)
    log = RequestLog(defaults: defaults)
    let client = ResponsesClient(session: session, account: account)
    library = ModelLibrary(client: client, models: models)
    self.persona = persona
    conversation = Conversation(
      client: client, settings: settings, log: log, persona: persona, messages: messages)
  }

  func signOut() async {
    conversation.stop()
    await conversation.finish()
    conversation.clear()
    library.clear()
    isSignOutUnconfirmed = !(await account.signOut())
  }

  /// Nothing about the account or the answers is written to disk by the network layer.
  static func makeSession() -> URLSession {
    let configuration = URLSessionConfiguration.ephemeral
    configuration.waitsForConnectivity = false

    return URLSession(configuration: configuration)
  }
}
