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
  let voices: VoiceStore
  let speaker: Speaker
  /// OpenAI did not confirm the last sign-out. Shown once on the sign-in screen.
  var isSignOutUnconfirmed = false

  init(
    store: SecretStore = KeychainStore(service: Bundle.main.bundleIdentifier ?? "Mia"),
    defaults: UserDefaults = .standard,
    session: URLSession = AppModel.makeSession(),
    persona: Persona = Persona(),
    voiceFolder: URL = VoiceStore.defaultFolder,
    models: [Model] = [],
    messages: [ChatMessage] = []
  ) {
    account = Account(store: store, server: AuthServer(session: session))
    settings = AppSettings(defaults: defaults)
    log = RequestLog(defaults: defaults)
    let client = ResponsesClient(session: session, account: account)
    library = ModelLibrary(client: client, models: models)
    self.persona = persona
    voices = VoiceStore(folder: voiceFolder, downloader: VoiceDownloader(session: session))
    speaker = Speaker(voices: voices, settings: settings)
    conversation = Conversation(
      client: client, settings: settings, log: log, persona: persona, speaker: speaker, messages: messages)
  }

  func signOut() async {
    conversation.stop()
    await conversation.finish()
    conversation.clear()
    library.clear()
    isSignOutUnconfirmed = !(await account.signOut())
  }

  // MARK: - Voices

  /// The chosen voice, or `nil` for Apple's when the chosen one is not on the phone.
  var voiceInUse: String? { settings.voice.flatMap { voices.directory(of: $0) == nil ? nil : $0 } }

  /// The first downloaded voice is used at once.
  func downloadVoice(_ pack: VoicePack) {
    voices.download(pack, usesMobileData: settings.usesMobileData)
    Task {
      await voices.finish(pack)

      if voiceInUse == nil, voices.state(of: pack) == .ready { settings.voice = pack.id }
    }
  }

  func deleteVoice(_ pack: VoicePack) async {
    if settings.voice == pack.id {
      speaker.unload()
      settings.voice = nil
    }

    await voices.delete(pack)
  }

  func playSample() {
    speaker.say(settings.language.voiceSample, language: settings.language)
  }

  /// Nothing about the account or the answers is written to disk by the network layer.
  static func makeSession() -> URLSession {
    let configuration = URLSessionConfiguration.ephemeral
    configuration.waitsForConnectivity = false

    return URLSession(configuration: configuration)
  }
}
