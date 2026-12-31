import Foundation
import Observation
import SwiftData
import UIKit

/// Creates the app's parts once and hands them to the views.
@Observable
final class AppModel {
  let permissions: PermissionsModel
  let account: Account
  let settings: AppSettings
  let log: RequestLog
  let library: ModelLibrary
  let claude: ClaudeAccount
  @ObservationIgnored let brain: ModelRouter
  let persona: Persona
  let conversation: Conversation
  let voices: VoiceStore
  let speaker: Speaker
  let home: HomeService
  let appleHome: AppleHome
  let weather: WeatherService
  let location: LocationStore
  let quotes: QuoteService
  let alerts: AlertStore
  let pomodoro: PomodoroStore
  let todos: TodoList
  let ear: Ear
  @ObservationIgnored let writer: Writer
  let talk: Talk
  let answerer: Answerer
  /// A notification about a reminder was tapped.
  var wantsReminders = false
  @ObservationIgnored let sound: SoundEngine
  @ObservationIgnored private let notifier: Notifier
  @ObservationIgnored private let presence: Presence
  @ObservationIgnored private let runLog = RunLog()
  @ObservationIgnored private var upkeep: Task<Void, Never>?
  private let tools = ToolRunner()
  @ObservationIgnored private let local: LocalBrain
  /// OpenAI did not confirm the last sign-out. Shown once on the sign-in screen.
  var isSignOutUnconfirmed = false

  init(
    store: SecretStore = KeychainStore(service: Bundle.main.bundleIdentifier ?? "Mia"),
    defaults: UserDefaults = .standard,
    session: WebSession = WebSession(AppModel.makeSession),
    persona: Persona = Persona(),
    voiceFolder: URL = VoiceStore.defaultFolder,
    models: [Model] = [],
    messages: [ChatMessage] = [],
    container: ModelContainer = Database.open(),
    sorter: any LocalSorting = AppleSorter(),
    gate: (any PermissionGate)? = nil
  ) {
    permissions = PermissionsModel(gate: gate ?? SystemPermissionGate(defaults: defaults), defaults: defaults)
    account = Account(store: store, server: AuthServer(session: session))
    settings = AppSettings(defaults: defaults)
    log = RequestLog(defaults: defaults)
    let client = ResponsesClient(session: session, account: account)
    let claude = ClaudeAccount(store: store, defaults: defaults, session: session)
    self.claude = claude
    brain = ModelRouter(openAI: client, claude: ClaudeClient(session: session, key: { claude.key }))
    library = ModelLibrary(client: client, claude: claude, models: models)
    self.persona = persona
    voices = VoiceStore(folder: voiceFolder, downloader: VoiceDownloader(session: session))
    let sound = SoundEngine()
    self.sound = sound
    speaker = Speaker(voices: voices, settings: settings, sound: sound)
    notifier = Notifier()
    presence = Presence(notifier)
    let appleHome = AppleHome { [settings] in ConversationLanguage.current ?? settings.language }
    self.appleHome = appleHome
    let home = HomeService(
      homeAssistant: HomeAssistant(store: store, defaults: defaults, session: session),
      others: [appleHome], defaults: defaults)
    self.home = home
    let location = LocationStore(defaults: defaults)
    self.location = location
    weather = WeatherService(
      defaults: defaults, session: session, location: location.current, locality: { location.locality }
    ) { home.connection }
    quotes = QuoteService(session: session)
    let phone = SystemAlerts(notifier)
    let alerts = AlertStore(container, phone: phone)
    self.alerts = alerts
    let pomodoro = PomodoroStore(
      defaults: defaults, phone: phone, words: { [settings] in Strings.Speech(settings.language).pomodoro($0) })
    self.pomodoro = pomodoro
    todos = TodoList(container)
    let local = LocalBrain(sorter: sorter, home: home, todos: todos, alerts: alerts, pomodoro: pomodoro)
    self.local = local
    let conversation = Conversation(
      client: brain, settings: settings, log: log, persona: persona, speaker: speaker, tools: tools, home: home,
      alerts: { [alerts.text(), pomodoro.text()].filter { !$0.isEmpty }.joined(separator: "\n") },
      whereabouts: { [weather] in weather.followsLocation ? location.locality?.full : nil },
      local: local, messages: messages)
    self.conversation = conversation
    let ear = Ear(sound)
    self.ear = ear
    let writer = Writer { [voices] in voices.directory(of: VoicePack.writer.id) }
    self.writer = writer
    let answerer = Answerer(conversation: conversation, speaker: speaker, library: library)
    self.answerer = answerer
    talk = Talk(
      ear: ear, writer: writer, language: { [settings] in settings.language },
      hints: { [settings, todos] in Hints.all(settings.language, home: home.hints, tasks: todos.hints) },
      answer: answerer.answer,
      isAsking: { conversation.messages.last { $0.role == .assistant }?.text.contains("?") == true },
      interrupt: conversation.stop,
      cue: { [speaker, session, home, settings, library] in
        speaker.cue()
        // While the words are still being said.
        let isClaude = Set(
          ModelRole.allCases.compactMap { $0.model(chosen: settings.model(for: $0), in: library.models)?.provider }
            .map { $0 == .claude })
        Task { await local.prepare() }

        for address in isClaude.isEmpty
          ? [OAuth.resource]
          : isClaude.map({
            $0 ? "https://api.anthropic.com/" : OAuth.resource
          })
        {
          Task { if let url = URL(string: address) { await session.warm(url) } }
        }

        Task { await home.warm() }
      }, onQuiet: tools.forget,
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
    pomodoro.start(
      // In front of the user the app gives the signal also while the microphone is off.
      isAudible: { talk.phase != .off || UIApplication.shared.applicationState == .active },
      isFree: { [speaker] in [.waiting, .off].contains(talk.phase) && !speaker.isSpeaking }
    ) { [settings, speaker] event in
      let language = settings.language
      Task { await speaker.signal(event, language: language) }
    }
    tools.use { [weak self] in self?.toolGroups ?? [] }
    sound.onReturn = talk.retry
  }

  /// What reaches out of the app: notifications and the Live Activity. Called once, before the first screen.
  func launch() {
    notifier.onTap = { [weak self] kind in
      // A bell that still rings is ended on the main screen.
      if kind == .reminder, self?.talk.phase != .ringing { self?.wantsReminders = true }
    }
    notifier.start()
    home.start()
    presence.start { [weak self] in self?.picture ?? Presence.Picture() }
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
  var hints: [String] { Hints.all(settings.language, home: home.hints, tasks: todos.hints) }

  /// The app is in front again.
  func appear() {
    sound.share()
    talk.retry()
    presence.appear()
    Task { await notifier.refresh() }
  }

  /// The phone stays awake while Mia listens.
  func setTalking(_ isOn: Bool) {
    #if DEBUG
      // A sample is only a picture. In the simulator it would take the microphone and the speaker of the Mac.
      if isOn, UserDefaults.standard.string(forKey: "sample") != nil { return talk.pretend(.waiting, "") }
    #endif

    UIApplication.shared.isIdleTimerDisabled = isOn

    if isOn {
      talk.start()
      runLog.start(talk)
      location.refresh()
      Task { await speaker.prepare() }
      Task { await local.prepare() }
      Task {
        await writer.prepare()
        runLog.note(writer.isReady ? "writer" : "no writer", talk)
      }
      upkeep?.cancel()
      upkeep = Task { await keepReady() }
    } else {
      upkeep?.cancel()
      upkeep = nil
      talk.stop()
      sound.close()
      runLog.stop(talk)
    }
  }

  /// Does ahead of time what a question should not have to wait for.
  private func keepReady() async {
    while !Task.isCancelled {
      await account.keepFresh()
      await home.refresh()
      Trace.note("app", "\(RunLog.openFiles()) files open, \(RunLog.memory()) MB")
      try? await Task.sleep(for: .seconds(600))
    }
  }

  #if DEBUG
    /// `./device.sh` passes the address and the token from `.env`, so they need not be typed on the phone.
    func connectHomeFromEnvironment() async {
      let home = home.homeAssistant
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

  static let assistantSummary = """
    Your own abilities: weather, prices, timers, reminders, pomodoro, the to-do list of user, memory and a stronger model.
    """

  /// Everything the models can do. A new ability is one more line here.
  private var toolGroups: [ToolGroup] {
    [
      ToolGroup(name: "home", summary: "Devices, sensors and lists at home.", tools: home.tools),
      ToolGroup(
        name: "assistant", summary: Self.assistantSummary,
        tools: [
          ExpertTool(), WeatherTool(service: weather), QuoteTool(service: quotes), ReadAlertsTool(store: alerts),
          SetTimerTool(store: alerts),
          ChangeTimerTool(store: alerts), SetReminderTool(store: alerts), CancelAlertTool(store: alerts),
          PomodoroTool(store: pomodoro),
          ReadTodosTool(list: todos), AddTodoTool(list: todos), ChangeTodoTool(list: todos),
          CompleteTodoTool(list: todos), DeleteTodoTool(list: todos), RememberTool(persona: persona),
          ForgetTool(persona: persona),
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

  func download(_ pack: VoicePack) {
    if pack == .writer { downloadWriter() } else { downloadVoice(pack) }
  }

  private func downloadWriter() {
    voices.download(.writer, usesMobileData: settings.usesMobileData)
    Task {
      await voices.finish(.writer)
      await writer.prepare()
    }
  }

  func deleteWriter() async {
    await writer.unload()
    await voices.delete(.writer)
  }

  func playSample() {
    speaker.say(Strings.Speech(settings.language).sample, language: settings.language)
  }

  /// Nothing about the account or the answers is written to disk by the network layer.
  nonisolated static func makeSession() -> URLSession {
    let configuration = URLSessionConfiguration.ephemeral
    configuration.waitsForConnectivity = false

    #if DEBUG
      return URLSession(configuration: configuration, delegate: RequestTrace(), delegateQueue: nil)
    #else
      return URLSession(configuration: configuration)
    #endif
  }
}
