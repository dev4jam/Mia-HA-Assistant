import Foundation
import Observation
import UIKit

/// Creates the app's parts once and hands them to the views.
@Observable
final class AppModel {
  let permissions: PermissionsModel
  let account: Account
  let settings: AppSettings
  let log: RequestLog
  let library: ModelLibrary
  let persona: Persona
  let conversation: Conversation
  let voices: VoiceStore
  let speaker: Speaker
  let home: HomeAssistant
  let weather: WeatherService
  let location: LocationStore
  let ear: Ear
  let talk: Talk
  @ObservationIgnored private let runLog = RunLog()
  private let tools = ToolRunner()
  /// OpenAI did not confirm the last sign-out. Shown once on the sign-in screen.
  var isSignOutUnconfirmed = false

  init(
    store: SecretStore = KeychainStore(service: Bundle.main.bundleIdentifier ?? "Mia"),
    defaults: UserDefaults = .standard,
    session: URLSession = AppModel.makeSession(),
    persona: Persona = Persona(),
    voiceFolder: URL = VoiceStore.defaultFolder,
    models: [Model] = [],
    messages: [ChatMessage] = [],
    gate: (any PermissionGate)? = nil
  ) {
    permissions = PermissionsModel(gate: gate ?? SystemPermissionGate(defaults: defaults), defaults: defaults)
    account = Account(store: store, server: AuthServer(session: session))
    settings = AppSettings(defaults: defaults)
    log = RequestLog(defaults: defaults)
    let client = ResponsesClient(session: session, account: account)
    library = ModelLibrary(client: client, models: models)
    self.persona = persona
    voices = VoiceStore(folder: voiceFolder, downloader: VoiceDownloader(session: session))
    speaker = Speaker(voices: voices, settings: settings)
    let home = HomeAssistant(store: store, defaults: defaults, session: session)
    self.home = home
    let location = LocationStore(defaults: defaults)
    self.location = location
    weather = WeatherService(defaults: defaults, session: session, location: location.current) { home.connection }
    let conversation = Conversation(
      client: client, settings: settings, log: log, persona: persona, speaker: speaker, tools: tools, home: home,
      messages: messages)
    self.conversation = conversation
    let ear = Ear()
    self.ear = ear
    let answerer = Answerer(conversation: conversation, speaker: speaker, library: library, settings: settings)
    talk = Talk(
      ear: ear, language: { [settings] in settings.language },
      hints: { [settings] in Hints.all(settings.language, devices: home.devices) }, answer: answerer.answer,
      interrupt: conversation.stop, onQuiet: tools.forget)
    tools.use { [weak self] in self?.toolGroups ?? [] }
  }

  func signOut() async {
    conversation.stop()
    await conversation.finish()
    conversation.clear()
    library.clear()
    isSignOutUnconfirmed = !(await account.signOut())
  }

  // MARK: - Talking

  /// Words the recognition should expect.
  var hints: [String] { Hints.all(settings.language, devices: home.devices) }

  /// The phone stays awake while Mia listens.
  func setTalking(_ isOn: Bool) {
    UIApplication.shared.isIdleTimerDisabled = isOn

    if isOn {
      talk.start()
      runLog.start(talk)
      location.refresh()
      Task {
        await home.refresh()
        await speaker.prepare()
      }
    } else {
      talk.stop()
      runLog.stop(talk)
    }
  }

  #if DEBUG
    /// `./device.sh` passes the address and the token from `.env`, so they need not be typed on the phone.
    func connectHomeFromEnvironment() async {
      let values = ProcessInfo.processInfo.environment

      guard home.address.isEmpty, let address = values["MIA_HOME_URL"], let token = values["MIA_HOME_TOKEN"],
        !address.isEmpty, !token.isEmpty
      else { return }

      // Goes on until it works: the phone may still ask for access or be in another network.
      while home.address.isEmpty {
        await home.connect(address: address, token: token)

        guard case .failed = home.state, (try? await Task.sleep(for: .seconds(5))) != nil else { return }
      }
    }
  #endif

  // MARK: - Tools

  /// Everything the models can do. A new ability is one more line here.
  private var toolGroups: [ToolGroup] {
    [
      ToolGroup(name: "home", summary: "Devices, sensors and lists at home.", tools: home.tools),
      ToolGroup(
        name: "assistant", summary: "Your own abilities: weather, memory and a stronger model.",
        tools: [
          ExpertTool(), WeatherTool(service: weather), RememberTool(persona: persona), ForgetTool(persona: persona),
        ]),
    ]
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
