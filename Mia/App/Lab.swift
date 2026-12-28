#if DEBUG
  import AVFoundation
  import Foundation
  import FoundationModels
  import UIKit
  import UserNotifications

  /// Measurements on a real phone, started with `-lab voice|ear|weather|home|brain|local`. Results go to `Documents/lab-*.json`.
  enum Lab {
    static func runIfAsked(_ model: AppModel) async {
      switch UserDefaults.standard.string(forKey: "lab") {
      case "download": await download(model)
      case "voice": await voice(model)
      case "ear": await ear(model)
      case "weather": await weather(model)
      case "home": await home()
      case "network": await network()
      case "microphone": await microphone()
      case "far": await far(model)
      case "tempo": await tempo(model)
      case "wakes": await wakes(model)
      case "talk": await wholeTalk(model)
      case "speeches": await speeches(model)
      case "giga": await giga(model)
      case "bell": await bell(model)
      case "cue": await cue(model)
      case "background": await background(model)
      case "manner": await manner(model)
      case "nearest": await nearest(model)
      case "permissions": await permissions()
      case "abilities": await abilities(model)
      case "commands": await commands(model)
      case "apple": await apple(model)
      case "local": await local(model)
      case "brain": await brain(model)
      default: return
      }
    }

    nonisolated static func write(_ value: Any, to name: String) {
      guard let data = try? JSONSerialization.data(withJSONObject: value, options: [.prettyPrinted, .sortedKeys])
      else { return }

      try? data.write(to: .documentsDirectory.appending(path: "lab-\(name).json"))
    }

    /// Asks the first source for its places and for a report. `-place name` picks another place.
    private static func weather(_ model: AppModel) async {
      let wanted = UserDefaults.standard.string(forKey: "place")
      let service = WeatherService(
        defaults: UserDefaults(suiteName: "lab") ?? .standard, session: WebSession(AppModel.makeSession)
      ) { nil }

      do {
        let clock = ContinuousClock()
        let start = clock.now
        let places = try await service.places()
        let listed = clock.now

        guard let place = places.first(where: { $0.name == wanted }) ?? places.first else { return }

        service.use(place)
        let text = WeatherText.json(try await service.report())
        write(
          [
            "places": places.count, "list": seconds(start.duration(to: listed)),
            "report": seconds(listed.duration(to: clock.now)), "text": text,
          ], to: "weather")
      } catch {
        write(["error": "\(error)"], to: "weather")
      }
    }

    /// Which of the addresses in LAB_HOSTS (comma between them) answer, and which networks the phone is in.
    private static func network() async {
      let hosts = (ProcessInfo.processInfo.environment["LAB_HOSTS"] ?? "").split(separator: ",").map(String.init)
      var rows: [[String: Any]] = []
      let clock = ContinuousClock()

      for host in hosts {
        guard let url = URL(string: host) else { continue }

        let start = clock.now
        var result = ""

        do {
          let (_, response) = try await AppModel.makeSession().data(for: URLRequest(url: url, timeoutInterval: 8))
          result = "\((response as? HTTPURLResponse)?.statusCode ?? 0)"
        } catch {
          result = "\((error as NSError).code) \((error as NSError).userInfo["_kCFStreamErrorCodeKey"] ?? "")"
        }

        rows.append(["host": host, "result": result, "seconds": seconds(start.duration(to: clock.now))])
      }

      var names: [String] = []
      var list: UnsafeMutablePointer<ifaddrs>?
      getifaddrs(&list)
      var next = list

      while let item = next {
        if let address = item.pointee.ifa_addr, address.pointee.sa_family == UInt8(AF_INET) {
          var text = [CChar](repeating: 0, count: 64)
          getnameinfo(address, socklen_t(address.pointee.sa_len), &text, 64, nil, 0, NI_NUMERICHOST)
          names.append(
            String(cString: item.pointee.ifa_name) + " "
              + String(decoding: text.prefix { $0 != 0 }.map(UInt8.init(bitPattern:)), as: UTF8.self))
        }

        next = item.pointee.ifa_next
      }

      freeifaddrs(list)
      write(["rows": rows, "interfaces": names], to: "network")
    }

    /// The real tools of the home with a made-up result, so that nothing in the home is switched.
    private nonisolated struct DryTool: MiaTool {
      let tool: any MiaTool
      let isFailing: Bool

      var name: String { tool.name }
      var summary: String { tool.summary }
      var parameters: JSONValue { tool.parameters }

      func risk(of input: JSONValue) -> ToolRisk { tool.risk(of: input) }

      func confirmation(of input: JSONValue, result: String) -> String? {
        tool.confirmation(of: input, result: result)
      }

      func run(_ input: JSONValue) async throws -> String {
        if tool.risk(of: input) == .read { return try await tool.run(input) }

        return isFailing
          ? "Error: the device does not answer."
          : #"{"speech":{},"response_type":"action_done","data":{"targets":[],"success":[{"type":"entity"}],"failed":[]}}"#
      }
    }

    /// Asks for everything in `Documents/commands.txt` without doing it. A line with "!" in front fails.
    private static func commands(_ model: AppModel) async {
      if model.library.models.isEmpty { await model.library.load() }

      await model.home.refresh()
      let text = (try? String(contentsOf: .documentsDirectory.appending(path: "commands.txt"), encoding: .utf8)) ?? ""
      let log = RequestLog(defaults: UserDefaults(suiteName: "lab-commands") ?? .standard)
      let client = model.brain
      let runner = ToolRunner()
      let conversation = Conversation(
        client: client, settings: model.settings, log: log, persona: model.persona, speaker: model.speaker,
        tools: runner, home: model.home)
      var rows: [[String: Any]] = []

      for line in text.split(separator: "\n").map(String.init) {
        let isFailing = line.hasPrefix("!")
        let home = model.home.homeAssistant.tools.map { DryTool(tool: $0, isFailing: isFailing) }
        runner.use { [ToolGroup(name: "home", summary: "Devices, sensors and lists at home.", tools: home)] }
        conversation.send(String(line.drop { $0 == "!" }), to: .fast, models: model.library.models, isSpoken: false)
        await conversation.finish()
        let entry = log.entries.first
        rows.append([
          "asked": line, "answer": conversation.messages.last?.text ?? "", "actions": entry?.actions ?? [],
          "first": entry?.firstText.map(seconds) ?? -1,
        ])
        write(["rows": rows, "home": "\(model.home.homeAssistant.state)"], to: "commands")
      }

      write(["rows": rows, "finished": true], to: "commands")
      UserDefaults(suiteName: "lab-commands")?.removePersistentDomain(forName: "lab-commands")
    }

    /// What the microphone of this phone can do, and how loud the empty room is in every mode. Keeps no sound.
    private static func microphone() async {
      let session = AVAudioSession.sharedInstance()
      var rows: [[String: Any]] = []
      let modes: [AVAudioSession.Mode] = [.default, .measurement, .videoRecording, .spokenAudio]

      for mode in modes {
        try? session.setCategory(.playAndRecord, mode: mode, options: [.defaultToSpeaker])
        try? session.setActive(true)

        for wantsGain in [false, true] {
          if wantsGain { try? session.setInputGain(1) }

          let engine = AVAudioEngine()
          let format = engine.inputNode.outputFormat(forBus: 0)
          let (stream, continuation) = AsyncStream.makeStream(of: Float.self)
          AudioLevel.tapRaw(engine.inputNode, continuation)
          try? engine.start()
          var levels: [Float] = []

          for await level in stream {
            levels.append(level)

            if levels.count >= 25 { break }
          }

          engine.inputNode.removeTap(onBus: 0)
          engine.stop()
          rows.append([
            "mode": mode.rawValue, "gain settable": session.isInputGainSettable, "gain": session.inputGain,
            "channels": format.channelCount, "rate": format.sampleRate,
            "quietest": levels.min() ?? -1, "middle": levels.sorted()[levels.count / 2],
            "source": session.inputDataSource?.dataSourceName ?? "-",
            "sources": (session.inputDataSources ?? []).map {
              "\($0.dataSourceName) \($0.supportedPolarPatterns?.map(\.rawValue) ?? [])"
            },
          ])
          write(rows, to: "microphone")
        }
      }
    }

    private final class NoAlerts: PhoneAlerts {
      func isAllowed(for alert: Alert) -> Bool { false }
      func set(_ alert: Alert) async {}
      func remove(_ id: UUID) {}
      func stop(_ series: UUID) {}
      func show(_ alert: Alert) {}
    }

    private nonisolated final class CallNotes: @unchecked Sendable {
      private let lock = NSLock()
      private var notes: [String] = []

      func add(_ note: String) { lock.withLock { notes.append(note) } }

      func take() -> [String] {
        lock.withLock {
          defer { notes = [] }

          return notes
        }
      }
    }

    /// Writes down what the model asks for. With `answer` the real tool does not run.
    private nonisolated struct NotedTool: MiaTool {
      let tool: any MiaTool
      let notes: CallNotes
      var answer: String?

      var name: String { tool.name }
      var summary: String { tool.summary }
      var parameters: JSONValue { tool.parameters }
      func risk(of input: JSONValue) -> ToolRisk { tool.risk(of: input) }

      func run(_ input: JSONValue) async throws -> String {
        let text = (try? JSONEncoder().encode(input)).map { String(decoding: $0, as: UTF8.self) } ?? ""
        notes.add("\(name) \(text)")

        if let answer { return answer }

        return try await tool.run(input)
      }

      func confirmation(of input: JSONValue, result: String) -> String? { tool.confirmation(of: input, result: result) }

      var staysOnDevice: Bool { tool.staysOnDevice }
    }

    /// Asks the lines of `Documents/abilities.txt`. Prices are real, timers, reminders and tasks stay in the lab,
    /// the home is only noted.
    private static func abilities(_ model: AppModel) async {
      if model.library.models.isEmpty { await model.library.load() }

      await model.home.refresh()
      let text = (try? String(contentsOf: .documentsDirectory.appending(path: "abilities.txt"), encoding: .utf8)) ?? ""
      let defaults = UserDefaults(suiteName: "lab-abilities") ?? .standard
      defaults.removePersistentDomain(forName: "lab-abilities")
      let container = Database.open(isStored: false)
      let alerts = AlertStore(container, phone: NoAlerts())
      let todos = TodoList(container)
      todos.add("Купить лампу", on: .now)
      todos.add("Растяжка", on: .now)
      let notes = CallNotes()
      let real: [any MiaTool] = [
        ExpertTool(), QuoteTool(service: model.quotes), WeatherTool(service: model.weather),
        ReadAlertsTool(store: alerts), SetTimerTool(store: alerts),
        ChangeTimerTool(store: alerts), SetReminderTool(store: alerts), CancelAlertTool(store: alerts),
        ReadTodosTool(list: todos), AddTodoTool(list: todos), ChangeTodoTool(list: todos),
        CompleteTodoTool(list: todos), DeleteTodoTool(list: todos),
      ]
      let assistant: [any MiaTool] = real.map { NotedTool(tool: $0, notes: notes) }
      let home = model.home.homeAssistant.tools.map {
        NotedTool(tool: $0, notes: notes, answer: #"{"response_type":"action_done"}"#)
      }
      let runner = ToolRunner()
      runner.use {
        [
          ToolGroup(name: "home", summary: "Devices, sensors and lists at home.", tools: home),
          ToolGroup(name: "assistant", summary: AppModel.assistantSummary, tools: assistant),
        ]
      }
      let log = RequestLog(defaults: defaults)
      let conversation = Conversation(
        client: model.brain, settings: model.settings,
        log: log, persona: model.persona, speaker: model.speaker, tools: runner, home: model.home, alerts: alerts.text)
      var rows: [[String: Any]] = []

      for line in text.split(separator: "\n").map(String.init) {
        conversation.send(line, to: .fast, models: model.library.models, isSpoken: false)
        await conversation.finish()
        rows.append([
          "asked": line, "answer": conversation.messages.last?.text ?? "", "calls": notes.take(),
          "status": conversation.messages.last.map { "\($0.status)" } ?? "",
          "first": log.entries.first?.firstText.map(seconds) ?? -1, "running": alerts.text(),
          "tasks": TodoText.list(todos),
        ])
        write(["rows": rows], to: "abilities")
      }

      write(["rows": rows, "finished": true], to: "abilities")
      defaults.removePersistentDomain(forName: "lab-abilities")
    }

    /// A home that is not there, for trying Apple Home without touching anything.
    private final class MadeUpHome: AppleHomeAccess, HomeProvider {
      let id = "apple"
      let title = ""
      let tools: [any MiaTool] = []
      let prompt = AppleHome.prompt
      let hints: [String] = []
      func start() {}
      func stop() {}
      func refresh() async {}

      private(set) var log: [String] = []

      let devices: [AppleDevice] = [
        device("1", "Потолок", "Мастерская", .light, [.power, .brightness]),
        device("2", "Верстак", "Мастерская", .light, [.power]),
        device("3", "Лампа для чтения", "Гостевая", .light, [.power, .brightness]),
        device("4", "Большая лампа", "Гостевая", .light, [.power]),
        device("5", "Увлажнитель", "Гостевая", .outlet, [.power]),
        device("6", "Side Door", "Мастерская", .lock, [.lock, .battery]),
        device("7", "Climate Sensor", "Гостевая", .sensor, [.temperature, .humidity]),
        device("8", "Шторы", "Гостевая", .blinds, [.position]),
        device("9", "Кинотеатр", nil, .scene, []),
      ]

      private static func device(
        _ id: String, _ name: String, _ room: String?, _ kind: AppleDevice.Kind,
        _ properties: Set<AppleDevice.Property>
      ) -> AppleDevice {
        AppleDevice(id: id, names: [name], room: room, kind: kind, properties: properties)
      }

      func value(_ property: AppleDevice.Property, of id: String) async throws -> Double? {
        log.append("read \(id) \(property)")

        return property == .temperature ? 21.6 : property == .humidity ? 48 : 0
      }

      func set(_ property: AppleDevice.Property, to value: Double, of id: String) async throws {
        log.append("\(id) \(property) \(value)")
      }

      func run(scene id: String) async throws { log.append("scene \(id)") }

      func take() -> [String] {
        defer { log = [] }

        return log
      }
    }

    /// The model on the phone alone, then whole questions about a made-up Apple Home. Silent.
    private static func apple(_ model: AppModel) async {
      let home = MadeUpHome()
      let system = SystemLanguageModel.default
      let clock = ContinuousClock()
      var result: [String: Any] = [
        "model": "\(system.availability)",
        "languages": system.supportedLanguages.compactMap { $0.languageCode?.identifier }.sorted(),
      ]
      let lights = home.devices.filter { $0.kind == .light }
      var choices: [String] = []

      for words in [
        "включи лампу над верстаком", "свет, чтобы почитать", "включи свет", "the big lamp please",
        "самую большую лампу",
        "turn on the ceiling light", "включи чайник",
      ] {
        let start = clock.now
        let choice = await LocalChooser.choose(words, from: lights)
        choices.append("\(words) -> \(choice?.name ?? "-"), \(String(format: "%.2f", seconds(clock.now - start))) s")
      }

      result["choices"] = choices
      write(result, to: "apple")

      if model.library.models.isEmpty { await model.library.load() }

      let notes = CallNotes()
      let tool = AppleHomeTool(home: home, language: { .russian }, isInFront: { true })
      let runner = ToolRunner()
      runner.use {
        [
          ToolGroup(
            name: "home", summary: "Devices, sensors and lists at home.", tools: [NotedTool(tool: tool, notes: notes)]),
          ToolGroup(name: "assistant", summary: AppModel.assistantSummary, tools: [ExpertTool()]),
        ]
      }
      let log = RequestLog(defaults: UserDefaults(suiteName: "lab-apple") ?? .standard)
      let defaults = UserDefaults(suiteName: "lab-apple") ?? .standard
      defaults.set("apple", forKey: "homeProvider")
      let service = HomeService(homeAssistant: model.home.homeAssistant, others: [home], defaults: defaults)
      let conversation = Conversation(
        client: model.brain, settings: model.settings, log: log, persona: model.persona, speaker: model.speaker,
        tools: runner, home: service)
      var rows: [[String: Any]] = []

      for line in [
        "Включи свет в мастерской", "Выключи верстак", "Включи лампу для чтения на тридцать процентов",
        "Сколько градусов в гостевой?", "Какая влажность в гостевой?", "Включи увлажнитель", "Закрой шторы в гостевой",
        "Заперта ли боковая дверь?", "Отопри боковую дверь", "Да", "Запусти кинотеатр", "Включи лампу в гостевой",
        "Включи свет в мастерской и закрой шторы в гостевой", "Спасибо", "Сколько градусов в гостевой?", "Спасибо, Мия",
        "Включи верстак",
        "Ты молодец",
      ] {
        conversation.send(line, to: .fast, models: model.library.models, isSpoken: false)
        await conversation.finish()
        let last = conversation.messages.last
        rows.append([
          "asked": line, "answer": last?.text ?? "", "sent": last?.forModel ?? "", "calls": notes.take(),
          "done": home.take(), "status": last.map { "\($0.status)" } ?? "",

        ])
        result["rows"] = rows
        write(result, to: "apple")
      }

      result["finished"] = true
      write(result, to: "apple")
    }

    /// Whether the microphone goes on while the sound for "I am listening" plays, and how long the first piece takes.
    /// Nothing is heard of it.
    private static func cue(_ model: AppModel) async {
      model.setTalking(false)
      let sound = SoundEngine()
      let player = AudioPlayer(sound)
      player.volume = 0
      let clock = ContinuousClock()
      let start = clock.now
      var last = start
      var first = -1.0
      var longest = 0.0
      var count = 0
      var cues = 0

      guard let sounds = try? sound.listen() else { return write(["error": "no sound"], to: "cue") }

      for await _ in sounds {
        let now = clock.now

        if count == 0 { first = seconds(now - start) }

        if count > 5 { longest = max(longest, seconds(now - last)) }

        last = now
        count += 1

        if cues < 3, now - start > .seconds(Double(cues + 1)) {
          cues += 1
          try? player.start()
          player.play(Chime.cue())
        }

        if now - start > .seconds(5) { break }
      }

      sound.close()
      write(
        ["first piece": first, "pieces": count, "longest gap": longest, "cues": cues, "finished": true], to: "cue")
      model.setTalking(true)
    }

    /// Waits until the app is in the background and then tries everything Mia needs there. Silent.
    private static func background(_ model: AppModel) async {
      model.speaker.player.volume = 0
      let clock = ContinuousClock()
      let start = clock.now
      var rows: [[String: Any]] = []
      let note = { (step: String, result: String) in
        rows.append([
          "step": step, "result": result, "time": seconds(clock.now - start), "phase": "\(model.talk.phase)",
          "problem": model.talk.problem.map { "\($0)" } ?? "", "memory": RunLog.memory(),
          "hidden": UIApplication.shared.applicationState == .background,
        ])
        write(["rows": rows], to: "background")
      }

      // The permissions screen may be open, and then nobody has started her.
      model.setTalking(true)
      try? await Task.sleep(for: .seconds(3))
      note("in front", "level \(model.ear.level)")

      while UIApplication.shared.applicationState != .background { try? await Task.sleep(for: .milliseconds(300)) }

      note("hidden", "")
      try? await Task.sleep(for: .seconds(3))
      note("after 3 s", "level \(model.ear.level)")
      let network = try? await AppModel.makeSession().data(from: URL(string: "https://www.apple.com") ?? .homeDirectory)
      note("network", network == nil ? "failed" : "works")

      if let directory = model.voices.directory(of: model.settings.voice ?? "full") {
        for graphics in UserDefaults.standard.bool(forKey: "graphics") ? [false, true] : [false] {
          let voice = PokkaVoice()
          note("voice opens, graphics \(graphics)", "")
          try? await voice.open(directory, usesGraphics: graphics)
          note("voice open", "")

          for text in ["Готово.", "Завтра до двадцати пяти градусов, дождя не будет."] {
            let stats = try? await voice.speak(text, language: .russian) { _ in }
            note("voice", stats.map { "first \($0.first), total \($0.total), audio \($0.audio)" } ?? "failed")
          }
        }
      }

      model.conversation.send(
        "Сколько будет два плюс два?", to: .fast, models: model.library.models, isSpoken: true)
      await model.conversation.finish()
      note("answer", model.conversation.messages.last?.text ?? "")
      await model.alerts.addTimer(3, text: "проверка")
      try? await Task.sleep(for: .seconds(6))
      note("timer", "")

      let shown = await UNUserNotificationCenter.current().deliveredNotifications().map(\.request.content)
      note("notifications", shown.map { "\($0.title): \($0.body)" }.joined(separator: "; "))

      // Two recognizers at once stop each other, so Mia pauses. The engine goes on and keeps the app alive.
      model.talk.stop()

      if let directory = model.voices.directory(of: model.settings.voice ?? "full") {
        let voice = PokkaVoice()
        try? await voice.open(directory)
        let (audio, continuation) = AsyncStream.makeStream(of: [Float].self)
        _ = try? await voice.speak("Эй, Мия, какая завтра погода", language: .russian) { continuation.yield($0) }
        continuation.finish()
        var samples = [Float](repeating: 0, count: 12_000)

        for await piece in audio { samples += piece }

        note("hears", "\(await called(samples + [Float](repeating: 0, count: 24_000), isTrained: true))")
      }

      // As after a call: everything is built up anew.
      model.setTalking(false)
      model.setTalking(true)
      try? await Task.sleep(for: .seconds(8))
      note("started again", "level \(model.ear.level)")
      model.speaker.player.volume = 1
      write(["rows": rows, "finished": true], to: "background")
    }

    /// The same questions with other positions of the sliders. Uses the plan, changes nothing at home or in Settings.
    private static func manner(_ model: AppModel) async {
      if model.library.models.isEmpty { await model.library.load() }

      await model.home.refresh()
      let settings = AppSettings(defaults: UserDefaults(suiteName: "lab-manner") ?? .standard)
      let log = RequestLog(defaults: UserDefaults(suiteName: "lab-manner") ?? .standard)
      let runner = ToolRunner()
      let home = model.home.homeAssistant.tools.map { DryTool(tool: $0, isFailing: false) }
      runner.use { [ToolGroup(name: "home", summary: "Devices, sensors and lists at home.", tools: home)] }
      let manners = [
        Manner(), Manner(sarcasm: 0), Manner(sarcasm: 4), Manner(warmth: 0), Manner(warmth: 4), Manner(length: 0),
        Manner(length: 4), Manner(sarcasm: 4, warmth: 4, length: 4),
      ]
      var rows: [[String: Any]] = []

      for manner in manners {
        settings.manner = manner

        let asked = ["Почему небо голубое?", "Я опять проспал будильник.", "Включи свет на кухне"].map { question in
          let conversation = Conversation(
            client: model.brain, settings: settings,
            log: log, persona: model.persona, speaker: model.speaker, tools: runner, home: model.home)
          conversation.send(question, to: .fast, models: model.library.models, isSpoken: false)

          return (question, conversation)
        }

        for (question, conversation) in asked {
          await conversation.finish()
          rows.append([
            "manner": "\(manner.sarcasm)\(manner.warmth)\(manner.length)", "question": question,
            "answer": conversation.messages.last?.text ?? "",
          ])
          write(["rows": rows], to: "manner")
        }
      }

      write(["rows": rows, "finished": true], to: "manner")
      UserDefaults(suiteName: "lab-manner")?.removePersistentDomain(forName: "lab-manner")
    }

    private static func bell(_ model: AppModel) async {
      try? await Task.sleep(for: .seconds(2))
      model.speaker.player.volume = 0.12
      let clock = ContinuousClock()
      await model.alerts.addTimer(2, text: "проверка")
      let start = clock.now
      var rows: [[String: Any]] = []
      var last = ""
      var stop: AudioPlayer?

      while clock.now - start < .seconds(26) {
        let state = "\(model.talk.phase) \(model.speaker.isSpeaking) \(model.talk.problem.map { "\($0)" } ?? "")"

        if state != last {
          last = state
          rows.append(["time": seconds(clock.now - start), "state": state])
          write(["rows": rows], to: "bell")
        }

        if stop == nil, clock.now - start > .seconds(14) {
          let player = AudioPlayer(SoundEngine())
          stop = player
          rows.append(["time": seconds(clock.now - start), "state": "says stop"])
          let voice = PokkaVoice()

          if let directory = model.voices.directory(of: "mini") ?? model.voices.directory(of: "full"),
            (try? await voice.open(directory)) != nil
          {
            let (audio, continuation) = AsyncStream.makeStream(of: [Float].self)
            _ = try? await voice.speak("Стоп!", language: .russian) { continuation.yield($0) }
            continuation.finish()
            try? player.start()
            player.volume = 0.3

            for await piece in audio { player.play(piece) }
          }
        }

        try? await Task.sleep(for: .milliseconds(50))
      }

      model.speaker.player.volume = 1
      write(["rows": rows, "finished": true], to: "bell")
    }

    /// How often the trigger is seen in quiet speech with the echo and the noise of a room, and how often it is seen
    /// where nobody has said it, without and with the training.
    private static func far(_ model: AppModel) async {
      let calls = [
        "Эй, Мия, включи свет на кухне", "Эй, Мия, открой гараж", "Эй, Мия, какая завтра погода",
        "Эй, Мия, поставь таймер на десять минут", "Эй, Мия, выключи телевизор", "Эй, Мия, сколько времени",
      ]
      let others = [
        "Ты меня поняла? Поставь чайник", "Эй, милая, иди сюда", "У меня завтра встреча в банке",
        "Премия за лучший фильм года", "Химия и физика в школе", "Эй, подожди меня", "Включи свет на кухне",
        "Какая завтра погода", "Российская армия и флот", "Имя этого человека неизвестно", "Поставь чайник, пожалуйста",
        "Сегодня в мире произошло много событий", "Не знаю, какая там погода", "Нет, давай лучше завтра",
        "Мне нужно открыть окно", "Это не так просто",
      ]
      var rows: [[String: Any]] = []

      guard let directory = model.voices.directory(of: "full") ?? model.voices.directory(of: "mini") else { return }

      var times: [String: Double] = [:]

      for language in ConversationLanguage.allCases {
        let start = ContinuousClock().now
        let training = await TriggerTraining.shared.configuration(for: language)
        times["\(language) \(training == nil ? "failed" : "trained")"] = seconds(
          start.duration(to: ContinuousClock().now))
      }

      let voice = PokkaVoice()
      try? await voice.open(directory)
      let echoes = (0..<60).map { _ in
        (delay: Int.random(in: 200...9_000), strength: Float.random(in: -0.25...0.25))
      }

      for text in calls + others {
        let isCall = calls.contains(text)
        let (audio, continuation) = AsyncStream.makeStream(of: [Float].self)
        _ = try? await voice.speak(text, language: .russian) { continuation.yield($0) }
        continuation.finish()
        var dry = [Float](repeating: 0, count: 24_000)

        for await piece in audio { dry += piece }

        dry += [Float](repeating: 0, count: 24_000)
        var wet = dry

        for echo in echoes {
          let strength = echo.strength * exp(-Float(echo.delay) / 3_500)

          for index in echo.delay..<dry.count { wet[index] += dry[index - echo.delay] * strength }
        }

        let speech = wet.filter { abs($0) > 0.01 }
        let loudness = (speech.reduce(0) { $0 + $1 * $1 } / Float(max(1, speech.count))).squareRoot()

        for level in isCall ? [Float(0.008), 0.005, 0.003] : [0.05, 0.005] {
          let sound = wet.map { $0 / loudness * level + Float.random(in: -0.002...0.002) }
          // One after the other: two recognizers at once stop each other.
          let plain = await called(sound, isTrained: false)
          let trained = await called(sound, isTrained: true)
          rows.append([
            "text": text, "call": isCall, "level": level, "plain": plain, "trained": trained,
          ])
          write(["rows": rows, "training": times], to: "far")
        }
      }

      write(["rows": rows, "finished": true, "training": times], to: "far")
    }

    /// "called" when a waiting Mia would react, and the phrase she hears.
    private static func called(
      _ samples: [Float], rate: Double = PokkaVoice.sampleRate, isTrained: Bool,
      hints: [String]? = nil
    ) async
      -> [String]
    {
      guard
        let recognizer = try? await Recognizer(
          language: .russian, hints: hints ?? Trigger.hints(for: .russian), isTrained: isTrained),
        let buffer = SoundConverter.buffer(samples, rate: rate),
        let sound = SoundConverter(from: buffer.format, to: recognizer.format)?.convert(buffer)
      else { return ["error", ""] }

      let reading = Task {
        var tracker = PhraseTracker(mode: .waiting, now: 0)
        var phrase = ""
        var text = ""

        for try await heard in recognizer.results {
          for case .partial(let words) in tracker.hear(heard, now: 0) { phrase = words }

          if heard.isFinal { text += heard.text }
        }

        return tracker.mode == .listening ? ["called", phrase] : ["-", text]
      }
      recognizer.add(sound)
      await recognizer.finish()

      return (try? await reading.value) ?? ["error", ""]
    }

    /// A recording instead of the microphone, at the speed of real life. Every listening gets the next piece.
    private final class Tape: SoundSource {
      var pieces: [[Float]] = []
      private(set) var end = ContinuousClock.now
      private var task: Task<Void, Never>?

      func listen() throws -> AsyncStream<Sound> {
        let (stream, continuation) = AsyncStream.makeStream(of: Sound.self)
        let samples = pieces.isEmpty ? [] : pieces.removeFirst()
        let step = Int(LogMel.rate / 10)
        // The last loud moment, for measuring how long Mia needs after it.
        let loud = Array(stride(from: 0, to: max(0, samples.count - step), by: step)).last { start in
          samples[start..<start + step].contains { abs($0) > 0.03 }
        }
        end = .now + .seconds(Double((loud ?? 0) + step) / LogMel.rate)
        task = Task {
          var position = 0
          let start = ContinuousClock.now

          while !Task.isCancelled {
            let piece = Array(samples.dropFirst(position).prefix(step))
            continuation.yield(
              Sound(samples: piece + [Float](repeating: 0, count: step - piece.count), rate: LogMel.rate))
            position += step
            try? await Task.sleep(until: start + .seconds(Double(position) / LogMel.rate), clock: .continuous)
          }
        }

        return stream
      }

      func endListening() { task?.cancel() }

      func close() {}
    }

    private static func recording(_ take: WakeTest.Take) -> [Float] {
      guard let file = try? AVAudioFile(forReading: take.file),
        let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)),
        (try? file.read(into: buffer)) != nil,
        let format = AVAudioFormat(standardFormatWithSampleRate: LogMel.rate, channels: 1),
        let sound = SoundConverter(from: file.processingFormat, to: format)?.convert(buffer),
        let data = sound.floatChannelData?[0]
      else { return [] }

      return Array(UnsafeBufferPointer(start: data, count: Int(sound.frameLength)))
    }

    /// The recordings of `-lab speech` and `-lab wake` through all of Mia's hearing, without an answer.
    private static func wholeTalk(_ model: AppModel) async {
      // Two recognitions of Apple stop each other, so the real Mia does not listen meanwhile.
      try? await Task.sleep(for: .seconds(1))
      model.setTalking(false)
      UIApplication.shared.isIdleTimerDisabled = true
      let clock = ContinuousClock()
      let start = clock.now
      write(["rows": ["loading"]], to: "talk")
      await model.writer.prepare()
      var rows = ["ready \(model.writer.isReady) after \(start.duration(to: clock.now) / .seconds(1)) s"]
      write(["rows": rows], to: "talk")
      let tape = Tape()
      let slot = Int(WakeTest.speechSlot * LogMel.rate)
      let speech = recording(.speech)
      let calls = recording(.call)
      let chosen = UserDefaults.standard.string(forKey: "list") == "calls"
      // For comparison: only the recognition of Apple.
      let isOld = UserDefaults.standard.string(forKey: "list") == "old"
      tape.pieces =
        chosen
        ? stride(from: 2 * Int(LogMel.rate), to: calls.count, by: 4 * Int(LogMel.rate)).map {
          Array(calls[$0..<min($0 + 4 * Int(LogMel.rate), calls.count)])
        }
        : stride(from: 0, to: speech.count - slot / 2, by: slot).map {
          Array(speech[$0..<min($0 + slot, speech.count)])
        }
      // Talk that is not for Mia, then a call with a question, then only the noise of a room.
      let isRoom = UserDefaults.standard.string(forKey: "list") == "room"

      if isRoom {
        let noise = { (seconds: Double) in
          (0..<Int(seconds * LogMel.rate)).map { _ in Float.random(in: -0.005...0.005) }
        }
        tape.pieces = [speech.prefix(5 * slot) + speech.suffix(slot) + noise(20), noise(20), noise(20)]
      }

      let count = tape.pieces.count
      let talk = Talk(
        ear: Ear(tape), writer: isOld ? nil : model.writer,
        pace: Talk.Pace(phrase: .init(patience: 3), renewal: isRoom ? 90 : 5),
        language: { .russian }, hints: { model.hints },
        answer: { text in
          let wait = (tape.end.duration(to: .now) / .seconds(1)).formatted(.number.precision(.fractionLength(1)))
          rows.append("\(count - tape.pieces.count): \(wait) s | \(text)")
          write(["rows": rows], to: "talk")

          return !chosen
        }, interrupt: {},
        onQuiet: {
          rows.append("\(count - tape.pieces.count): quiet")
          write(["rows": rows], to: "talk")
        })

      if !chosen { talk.start() }

      if !isRoom { talk.tap() }

      for _ in 0..<150 where !tape.pieces.isEmpty || talk.phase == .listening {
        try? await Task.sleep(for: .seconds(1))
      }

      talk.stop()
      write(["rows": rows, "calls": talk.calls, "finished": true], to: "talk")
    }

    /// GigaAM on this phone: how long it loads and writes, and what it makes of `-lab speech`.
    private static func giga(_ model: AppModel) async {
      model.setTalking(true)
      var result: [String: Any] = [:]
      let folder = VoiceStore.defaultFolder.appending(path: "gigaam-v4")
      let clock = ContinuousClock()

      do {
        var samples: [Float] = []

        if let file = try? AVAudioFile(forReading: WakeTest.Take.speech.file),
          let buffer = AVAudioPCMBuffer(
            pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)),
          (try? file.read(into: buffer)) != nil,
          let format = AVAudioFormat(standardFormatWithSampleRate: LogMel.rate, channels: 1),
          let sound = SoundConverter(from: file.processingFormat, to: format)?.convert(buffer),
          let data = sound.floatChannelData?[0]
        {
          samples = Array(UnsafeBufferPointer(start: data, count: Int(sound.frameLength)))
        }

        var start = clock.now
        let writer = try await GigaModel(folder: folder)
        result["load"] = start.duration(to: clock.now) / .seconds(1)
        result["memory"] = os_proc_available_memory() / 1_000_000
        write(result, to: "giga")
        let slot = Int(WakeTest.speechSlot * LogMel.rate)
        var rows: [String] = []

        for from in stride(from: 0, to: samples.count - slot / 2, by: slot) {
          start = clock.now
          let text = try await writer.text(of: Array(samples[from..<min(from + slot, samples.count)]))
          rows.append("\(start.duration(to: clock.now) / .milliseconds(1)) \(text)")
          result["rows"] = rows
          write(result, to: "giga")
        }

        // Meanwhile another app is opened: Mia also has to understand from behind it.
        var states: [String] = []

        for _ in 0..<20 {
          start = clock.now
          let text = try? await writer.text(of: Array(samples.prefix(slot)))
          let state = UIApplication.shared.applicationState.rawValue
          states.append("state \(state): \(start.duration(to: clock.now) / .milliseconds(1)) \(text ?? "failed")")
          result["behind"] = states
          write(result, to: "giga")
          try? await Task.sleep(for: .seconds(1))
        }
      } catch {
        result["error"] = "\(error)"
      }

      result["finished"] = true
      write(result, to: "giga")
    }

    /// What was read for `-lab speech`, phrase by phrase, by the recognition of the phone in both languages.
    private static func speeches(_ model: AppModel) async {
      try? await Task.sleep(for: .seconds(4))

      guard let file = try? AVAudioFile(forReading: WakeTest.Take.speech.file),
        let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)),
        (try? file.read(into: buffer)) != nil, let data = buffer.floatChannelData?[0]
      else { return write(["error": "no recording", "finished": true], to: "speeches") }

      let rate = file.processingFormat.sampleRate
      let samples = Array(UnsafeBufferPointer(start: data, count: Int(buffer.frameLength)))
      let slot = Int(WakeTest.speechSlot * rate)
      var rows: [[String: Any]] = []

      for start in stride(from: 0, to: samples.count - slot / 2, by: slot) {
        let piece = Array(samples[start..<min(start + slot, samples.count)])
        var row: [String: Any] = [:]

        for language in ConversationLanguage.allCases {
          let lines = await heard(piece, rate, language, hints: Hints.all(language, home: model.home.hints))
          row[language.rawValue] = lines.filter { $0.contains(" final") }
        }

        rows.append(row)
        write(["rows": rows], to: "speeches")
      }

      write(["rows": rows, "finished": true], to: "speeches")
    }

    /// What was said for `-lab wake`, played to the recognition in one piece like the sound of a room.
    private static func wakes(_ model: AppModel) async {
      // The names of the devices belong to what the recognizer expects in real use.
      try? await Task.sleep(for: .seconds(4))
      var result: [String: Any] = [:]

      for take in [WakeTest.Take.call, .plain] {
        guard let file = try? AVAudioFile(forReading: take.file),
          let buffer = AVAudioPCMBuffer(
            pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)),
          (try? file.read(into: buffer)) != nil, let data = buffer.floatChannelData?[0]
        else { continue }

        let rate = file.processingFormat.sampleRate
        let samples = Array(UnsafeBufferPointer(start: data, count: Int(buffer.frameLength)))
        let step = Int(rate / 4)
        result["\(take.rawValue) loudness"] = stride(from: 0, to: samples.count - step, by: step).map { start in
          Int(1_000 * (samples[start..<start + step].reduce(0) { $0 + $1 * $1 } / Float(step)).squareRoot())
        }
        let real = model.hints
        // One after the other: of two trained recognitions at the same time one hears nothing.
        result["\(take.rawValue) now"] = await heard(samples, rate, .russian, hints: real)
        result["\(take.rawValue) untrained"] = await heard(samples, rate, .russian, hints: real, isTrained: false)
        write(result, to: "wakes")
      }

      result["finished"] = true
      write(result, to: "wakes")
    }

    /// Everything the recognition reports, and "CALLED" where a waiting Mia would react.
    private static func heard(
      _ samples: [Float], _ rate: Double, _ language: ConversationLanguage, hints: [String], isTrained: Bool = true
    ) async -> [String] {
      guard
        let recognizer = try? await Recognizer(
          language: language, hints: hints, isTrained: isTrained)
      else { return ["error"] }

      let reading = Task {
        var tracker = PhraseTracker(mode: .waiting, now: 0)
        var lines: [String] = []

        for try await heard in recognizer.results {
          let isCalled = tracker.hear(heard, now: 0).contains(.called)
          let start = heard.start.formatted(.number.precision(.fractionLength(1)).locale(Locale(identifier: "en")))
          lines.append(
            "\(start)\(heard.isFinal ? " final" : "")\(isCalled ? " CALLED" : "") "
              + ([heard.text] + heard.others.filter { $0 != heard.text }).joined(separator: " | "))

          if heard.isFinal { tracker = PhraseTracker(mode: .waiting, now: 0) }
        }

        return lines
      }
      let step = Int(rate / 10)
      var converter: SoundConverter?

      for start in stride(from: 0, to: samples.count - step, by: step) {
        guard let piece = SoundConverter.buffer(Array(samples[start..<start + step]), rate: rate) else { continue }

        if converter == nil { converter = SoundConverter(from: piece.format, to: recognizer.format) }

        if let converted = converter?.convert(piece) {
          nonisolated(unsafe) let ready = converted
          recognizer.add(ready)
        }

        // Five times as fast as real life, so that early readings still come.
        try? await Task.sleep(for: .milliseconds(20))
      }

      await recognizer.finish()

      return (try? await reading.value) ?? ["error"]
    }

    /// Says sentences without a sound, as the voice speaks and faster, and reads both back. The files of the last one
    /// stay in `Documents/tempo`.
    private static func tempo(_ model: AppModel) async {
      guard let directory = model.voices.directory(of: "full") ?? model.voices.directory(of: "mini") else { return }

      let voice = PokkaVoice()
      try? await voice.open(directory)
      let folder = URL.documentsDirectory.appending(path: "tempo")
      try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
      var rows: [[String: Any]] = []

      for text in [
        "Свет на кухне включила.", "Включила.", "Выключила.", "Поставила.", "Телевизор я выключила.",
        "Гараж закрыт, а стиральная машина закончила десять минут назад.",
        "Сейчас двадцать два градуса, днём будет до тридцати одного, дождь маловероятен.",
      ] {
        let (audio, continuation) = AsyncStream.makeStream(of: [Float].self)
        _ = try? await voice.speak(text, language: .russian) { continuation.yield($0) }
        continuation.finish()
        var plain: [Float] = []
        var fast: [Float] = []
        var tempo = Tempo(rate: Speaker.tempo)
        var work = 0.0

        for await piece in audio {
          let start = ContinuousClock.now
          plain += piece
          fast += tempo.add(piece)
          work += seconds(start.duration(to: .now))
        }

        fast += tempo.finish()
        // Without a pause the recognition loses last syllables by itself.
        let pause = [Float](repeating: 0, count: 14_400)
        rows.append([
          "text": text, "plain seconds": Double(plain.count) / PokkaVoice.sampleRate,
          "fast seconds": Double(fast.count) / PokkaVoice.sampleRate, "work": work,
          "plain": await called(pause + plain + pause, isTrained: false),
          "fast": await called(pause + fast + pause, isTrained: false),
        ])

        for (name, samples) in [("plain", plain), ("fast", fast)] {
          guard let buffer = SoundConverter.buffer(samples, rate: PokkaVoice.sampleRate) else { continue }

          let file = folder.appending(path: "\(name).caf")
          try? AVAudioFile(forWriting: file, settings: buffer.format.settings).write(from: buffer)
        }

        write(["rows": rows], to: "tempo")
      }

      write(["rows": rows, "finished": true], to: "tempo")
    }

    /// Reads the real permissions. Asks only for the local network, everything else stays as it is.
    private static func permissions() async {
      let defaults = UserDefaults(suiteName: "lab-permissions") ?? .standard
      let gate = SystemPermissionGate(defaults: defaults)
      let start = ContinuousClock().now
      let network = await gate.request(.localNetwork)
      write(
        [
          "microphone": "\(await gate.status(of: .microphone))", "location": "\(await gate.status(of: .location))",
          "network": "\(network)", "network seconds": seconds(start.duration(to: ContinuousClock().now)),
        ], to: "permissions")
      defaults.removePersistentDomain(forName: "lab-permissions")
    }

    /// The way of the app itself: location, nearest place, report. Writes no coordinates.
    private static func nearest(_ model: AppModel) async {
      let clock = ContinuousClock()
      let start = clock.now
      let isKnown = await model.location.current() != nil
      let located = clock.now
      let report = try? await model.weather.report()
      write(
        [
          "location": isKnown, "search": seconds(start.duration(to: located)), "follows": model.weather.followsLocation,
          "report": seconds(located.duration(to: clock.now)), "text": report.map { WeatherText.json($0) } ?? "-",
        ], to: "nearest")
    }

    /// Connects with the address and token from the environment, reads and changes nothing.
    private static func home() async {
      let values = ProcessInfo.processInfo.environment
      let defaults = UserDefaults(suiteName: "lab-home") ?? .standard
      let home = HomeAssistant(store: MemoryStore(), defaults: defaults, session: WebSession(AppModel.makeSession))
      await home.connect(address: values["LAB_HOME"] ?? "", token: values["LAB_TOKEN"] ?? "")
      let provider = home.connection.map(HomeAssistantWeather.init)
      let report = try? await provider?.report()
      write(
        [
          "state": "\(home.state)", "devices": home.devices.split(separator: "\n").count,
          "weather": report.map { WeatherText.json($0) } ?? "-",
          "tools": home.tools.map { "\($0.name) \($0.risk(of: [:]))" },
        ], to: "home")
      defaults.removePersistentDomain(forName: "lab-home")
    }

    /// Asks the models real questions from `Documents/questions.txt`, silently.
    /// The phrases of `Documents/local-cases.txt` through the model of the phone and the checks after it. Nothing is done:
    /// only what would be done is written down. The lists are made up, the names of the devices are the real ones.
    private static func local(_ model: AppModel) async {
      await model.home.refresh()
      let container = Database.open(isStored: false)
      let todos = TodoList(container)
      let alerts = AlertStore(container, phone: NoAlerts())
      for text in ["Купить молоко", "Полить цветы", "Buy bread"] { todos.add(text, on: .now) }
      await alerts.addTimer(420, text: "чай")
      await alerts.addReminder("Позвонить в банк", at: .now.addingTimeInterval(86_400))
      let brain = LocalBrain(sorter: AppleSorter(), home: model.home, todos: todos, alerts: alerts)
      let clock = ContinuousClock()
      let text =
        (try? String(contentsOf: .documentsDirectory.appending(path: "local-cases.txt"), encoding: .utf8)) ?? ""
      var rows: [String] = []

      for phrase in text.split(separator: "\n").map(String.init) {
        // "~90" waits so many seconds, as between two calls at home. Then the trigger and the time it takes to speak.
        if phrase.hasPrefix("~") {
          try? await Task.sleep(for: .seconds(Int(phrase.dropFirst()) ?? 0))
          await brain.prepare()
          try? await Task.sleep(for: .seconds(2))

          continue
        }

        await brain.prepare()
        try? await Task.sleep(for: .milliseconds(300))
        let start = clock.now
        let language = ConversationLanguage.of(phrase) ?? .russian
        let outcome: String
        if let call = model.home.command(in: phrase, language) {
          outcome = "words \(call.name) \(call.arguments)"
        } else {
          outcome =
            switch await brain.understand(phrase, language) {
            case .calls(let calls): "phone " + calls.map { "\($0.name) \($0.arguments)" }.joined(separator: "; ")
            case .say(let text): "phone says \(text)"
            case .lookup: "fast"
            case .hard: "expert"
            case .unknown: "no model"
            }
        }

        rows.append("\(String(format: "%.2f", seconds(start.duration(to: clock.now))))|\(phrase)|\(outcome)")

        if rows.count.isMultiple(of: 10) { write(["rows": rows], to: "local") }
      }

      write(["rows": rows, "finished": true, "home": "\(model.home.homeAssistant.state)"], to: "local")
    }

    private static func brain(_ model: AppModel) async {
      if model.library.models.isEmpty { await model.library.load() }

      let role: ModelRole = UserDefaults.standard.string(forKey: "role") == "expert" ? .expert : .fast
      let text = (try? String(contentsOf: .documentsDirectory.appending(path: "questions.txt"), encoding: .utf8)) ?? ""
      var rows: [[String: Any]] = []

      for question in text.split(separator: "\n").map(String.init) {
        // Every question by itself: the ones before would make the later ones slower.
        model.conversation.clear()
        model.conversation.send(question, to: role, models: model.library.models, isSpoken: false)
        await model.conversation.finish()
        let entry = model.log.entries.first
        let answer = model.conversation.messages.last
        rows.append([
          "question": question, "answer": answer?.text ?? "", "status": answer.map { "\($0.status)" } ?? "",
          "model": entry?.model ?? "", "first": entry?.firstText.map(seconds) ?? -1,
          "total": entry.map { seconds($0.total) } ?? -1, "actions": entry?.actions ?? [], "steps": entry?.steps ?? [],
        ])
        write(["rows": rows], to: "brain")
      }

      write(
        [
          "rows": rows, "finished": true, "home": "\(model.home.homeAssistant.state)",
          "devices": !model.home.homeAssistant.devices.isEmpty,
        ],
        to: "brain")
    }

    private static func download(_ model: AppModel) async {
      let clock = ContinuousClock()

      for pack in VoicePack.all.reversed() {
        let start = clock.now
        model.voices.download(pack, usesMobileData: false)
        await model.voices.finish(pack)
        write(
          ["state": "\(model.voices.state(of: pack))", "seconds": seconds(start.duration(to: clock.now))],
          to: "download-\(pack.id)")
      }
    }

    private static func voice(_ model: AppModel) async {
      let phrases: [(ConversationLanguage, String)] = [
        (.russian, "Готово."), (.russian, "Гараж закрыт."), (.russian, "Ага, сделала."),
        (.russian, "Открываю."), (.russian, "Закрываю."), (.russian, "Включила."), (.russian, "Выключила."),
        (.russian, "Запустила."), (.russian, "Поставила."),
        (.russian, "Завтра будет тепло, около двадцати шести градусов, но к вечеру обещают дождь."),
        (.russian, "Свет на кухне включила. И кстати, стиральная машина закончила десять минут назад."),
        (.english, "The garage door is closed, and the kitchen light is on."),
      ]
      var report: [[String: Any]] = []

      for pack in VoicePack.all {
        guard let directory = model.voices.directory(of: pack.id) else { continue }

        for graphics in [true, false] {
          let clock = ContinuousClock()
          let start = clock.now
          let before = RunLog.memory()
          let voice = PokkaVoice()

          do { try await voice.open(directory, usesGraphics: graphics) } catch {
            report.append(["pack": pack.id, "graphics": graphics, "error": "\(error)"])
            continue
          }

          let load = seconds(start.duration(to: clock.now))
          var rows: [[String: Any]] = []

          for (language, text) in phrases + phrases {
            guard let stats = try? await voice.speak(text, language: language, onAudio: { _ in }) else { continue }

            rows.append([
              "text": text, "first": stats.first, "total": stats.total, "audio": stats.audio,
              "repeats": stats.repeats,
            ])
          }

          report.append([
            "pack": pack.id, "asked graphics": graphics, "uses graphics": await voice.usesGraphics, "load": load,
            "memory before": before, "memory after": RunLog.memory(), "rows": rows,
          ])
          write(report, to: "voice")
        }
      }

      write(report + [["finished": true]], to: "voice")
    }

    /// Speaks every line of `Documents/<list>.txt` (language, tab, text) into the recognizer, without any sound.
    private static func ear(_ model: AppModel) async {
      let pack = UserDefaults.standard.string(forKey: "pack") ?? "full"
      let name = UserDefaults.standard.string(forKey: "list") ?? "phrases"

      guard let list = try? String(contentsOf: .documentsDirectory.appending(path: "\(name).txt"), encoding: .utf8),
        let directory = model.voices.directory(of: pack)
      else {
        write(["error": "no phrases or voice"], to: "ear-\(name)-\(pack)")

        return
      }

      var rows: [[String: Any]] = []

      do {
        let voice = PokkaVoice()
        try await voice.open(directory)

        for (index, line) in list.split(separator: "\n").enumerated() {
          let parts = line.split(separator: "\t")
          let language = parts[0] == "en" ? ConversationLanguage.english : .russian
          let text = String(parts[1])
          let (audio, continuation) = AsyncStream.makeStream(of: [Float].self)
          let stats = try await voice.speak(text, language: language, seed: UInt64(index)) { continuation.yield($0) }
          continuation.finish()
          var samples = [Float](repeating: 0, count: 12_000)

          for await piece in audio { samples += piece }

          samples += [Float](repeating: 0, count: 24_000)
          let start = ContinuousClock().now
          let heard = try await transcribe(samples, language: language)
          rows.append([
            "text": text, "heard": heard, "command": Trigger.command(in: heard) ?? "-", "audio": stats.audio,
            "repeats": stats.repeats, "first": stats.first,
            "recognition": seconds(start.duration(to: ContinuousClock().now)),
          ])

          if index % 10 == 0 { write(["rows": rows], to: "ear-\(name)-\(pack)") }
        }

        write(["rows": rows, "finished": true, "memory": RunLog.memory()], to: "ear-\(name)-\(pack)")
      } catch {
        write(["rows": rows, "error": "\(error)"], to: "ear-\(name)-\(pack)")
      }
    }

    private static func transcribe(_ samples: [Float], language: ConversationLanguage) async throws -> String {
      let recognizer = try await Recognizer(language: language, hints: Trigger.hints(for: language))

      guard let buffer = SoundConverter.buffer(samples, rate: PokkaVoice.sampleRate),
        let sound = SoundConverter(from: buffer.format, to: recognizer.format)?.convert(buffer)
      else { return "" }

      let reading = Task {
        var text = ""

        for try await heard in recognizer.results where heard.isFinal { text += heard.text }

        return text
      }
      recognizer.add(sound)
      await recognizer.finish()

      return try await reading.value
    }

    static func seconds(_ duration: Duration) -> Double { duration / .seconds(1) }
  }
#endif
