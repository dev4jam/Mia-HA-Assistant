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
  let quotes: QuoteService
  let alerts: AlertStore
  let tasks: TaskList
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
    quotes = QuoteService(session: session)
    let alerts = AlertStore(defaults: defaults)
    self.alerts = alerts
    tasks = TaskList(store: store, defaults: defaults, session: session)
    let conversation = Conversation(
      client: client, settings: settings, log: log, persona: persona, speaker: speaker, tools: tools, home: home,
      alerts: alerts.text, messages: messages)
    self.conversation = conversation
    let ear = Ear { [settings] in settings.microphone }
    self.ear = ear
    let answerer = Answerer(conversation: conversation, speaker: speaker, library: library, settings: settings)
    talk = Talk(
      ear: ear, language: { [settings] in settings.language },
      hints: { [settings] in Hints.all(settings.language, devices: home.devices) }, answer: answerer.answer,
      interrupt: conversation.stop, cue: speaker.cue, onQuiet: tools.forget,
      bell: Talk.Bell(
        text: { [settings] in alerts.due.isEmpty ? nil : Strings.Speech(settings.language).due(alerts.due) },
        time: { alerts.due.map(\.ringingTime).max() ?? 0 },
        ring: { [settings, speaker] text in await speaker.ring(text, language: settings.language) },
        silence: alerts.silence))
    let talk = talk
    alerts.start(isAudible: { talk.phase != .off }) { [settings, speaker] in
      if talk.phase != .off { return talk.ring() }

      // Nobody listens now, so it is said only once.
      Task {
        await speaker.ring(Strings.Speech(settings.language).due(alerts.due), language: settings.language)
        alerts.silence()
      }
    }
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
        await tasks.refresh()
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

  #if DEBUG
    /// The same for the to-do list.
    func connectTasksFromEnvironment() async {
      let values = ProcessInfo.processInfo.environment

      guard !tasks.isSet, let repository = values["MIA_TASKS_REPO"], let path = values["MIA_TASKS_PATH"],
        let token = values["MIA_TASKS_TOKEN"], !token.isEmpty
      else { return }

      await tasks.connect(repository: repository, path: path, token: token)
    }
  #endif

  // MARK: - Tools

  static let assistantSummary = """
    Your own abilities: weather, prices, timers, reminders, the to-do list of user, memory and a stronger model.
    """

  /// Everything the models can do. A new ability is one more line here.
  private var toolGroups: [ToolGroup] {
    [
      ToolGroup(name: "home", summary: "Devices, sensors and lists at home.", tools: home.tools),
      ToolGroup(
        name: "assistant", summary: Self.assistantSummary,
        tools: [
          ExpertTool(), WeatherTool(service: weather), QuoteTool(service: quotes), SetTimerTool(store: alerts),
          ChangeTimerTool(store: alerts), SetReminderTool(store: alerts), CancelAlertTool(store: alerts),
          RememberTool(persona: persona), ForgetTool(persona: persona),
        ] + taskTools),
    ]
  }

  /// Only when the list is connected, so that Mia does not promise what she cannot do.
  private var taskTools: [any MiaTool] {
    guard tasks.isSet else { return [] }

    return [
      ReadTasksTool(list: tasks), AddTaskTool(list: tasks, categories: tasks.categories),
      CompleteTaskTool(list: tasks),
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
    speaker.say(Strings.Speech(settings.language).sample, language: settings.language)
  }

  /// Nothing about the account or the answers is written to disk by the network layer.
  static func makeSession() -> URLSession {
    let configuration = URLSessionConfiguration.ephemeral
    configuration.waitsForConnectivity = false

    return URLSession(configuration: configuration)
  }
}
