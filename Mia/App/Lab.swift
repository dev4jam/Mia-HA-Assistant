#if DEBUG
  import AVFoundation
  import Foundation

  /// Measurements on a real phone, started with `-lab voice|ear|weather|home|brain`. Results go to `Documents/lab-*.json`.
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
      case "mics": await mics()
      case "silentmics":
        // One round without a sound, to check the microphone test itself.
        model.setTalking(false)
        model.speaker.player.volume = 0
        await MicrophoneTest().run(model, rounds: 1)
        model.speaker.player.volume = 1
        await mics()
      case "bell": await bell(model)
      case "cue": await cue(model)
      case "manner": await manner(model)
      case "nearest": await nearest(model)
      case "permissions": await permissions()
      case "abilities": await abilities(model)
      case "commands": await commands(model)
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
        defaults: UserDefaults(suiteName: "lab") ?? .standard, session: AppModel.makeSession()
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
      let client = ResponsesClient(session: AppModel.makeSession(), account: model.account)
      let runner = ToolRunner()
      let conversation = Conversation(
        client: client, settings: model.settings, log: log, persona: model.persona, speaker: model.speaker,
        tools: runner, home: model.home)
      var rows: [[String: Any]] = []

      for line in text.split(separator: "\n").map(String.init) {
        let isFailing = line.hasPrefix("!")
        let home = model.home.tools.map { DryTool(tool: $0, isFailing: isFailing) }
        runner.use { [ToolGroup(name: "home", summary: "Devices, sensors and lists at home.", tools: home)] }
        conversation.send(String(line.drop { $0 == "!" }), to: .fast, models: model.library.models, isSpoken: false)
        await conversation.finish()
        let entry = log.entries.first
        rows.append([
          "asked": line, "answer": conversation.messages.last?.text ?? "", "actions": entry?.actions ?? [],
          "first": entry?.firstText.map(seconds) ?? -1,
        ])
        write(["rows": rows, "home": "\(model.home.state)"], to: "commands")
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

    private final class NoAlarms: SystemAlarms, ReminderBook {
      let isAllowed = false
      func set(_ alert: Alert) async {}
      func remove(_ id: UUID) {}
      func add(_ text: String, at date: Date) async -> String? { "lab" }
      func remove(_ id: String) {}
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
    }

    /// Asks the lines of `Documents/abilities.txt`. Prices are real, timers and reminders stay in the lab, tasks and
    /// the home are only noted.
    private static func abilities(_ model: AppModel) async {
      if model.library.models.isEmpty { await model.library.load() }

      await model.home.refresh()
      let text = (try? String(contentsOf: .documentsDirectory.appending(path: "abilities.txt"), encoding: .utf8)) ?? ""
      let defaults = UserDefaults(suiteName: "lab-abilities") ?? .standard
      defaults.removePersistentDomain(forName: "lab-abilities")
      let none = NoAlarms()
      let alerts = AlertStore(defaults: defaults, alarms: none, reminders: none)
      let notes = CallNotes()
      let tasks = "today: \n- Дом: купить лампу\n- Спорт: растяжка\ntomorrow: nothing\nlater: nothing"
      let real: [any MiaTool] = [
        ExpertTool(), QuoteTool(service: model.quotes), WeatherTool(service: model.weather),
        SetTimerTool(store: alerts),
        ChangeTimerTool(store: alerts), SetReminderTool(store: alerts), CancelAlertTool(store: alerts),
      ]
      let assistant: [any MiaTool] =
        real.map { NotedTool(tool: $0, notes: notes) } + [
          NotedTool(
            tool: AddTaskTool(list: model.tasks, categories: ["Дом", "Спорт"]), notes: notes,
            answer: "Added under Today."),
          NotedTool(tool: ReadTasksTool(list: model.tasks), notes: notes, answer: tasks),
          NotedTool(tool: CompleteTaskTool(list: model.tasks), notes: notes, answer: "Done."),
        ]
      let home = model.home.tools.map { NotedTool(tool: $0, notes: notes, answer: #"{"response_type":"action_done"}"#) }
      let runner = ToolRunner()
      runner.use {
        [
          ToolGroup(name: "home", summary: "Devices, sensors and lists at home.", tools: home),
          ToolGroup(name: "assistant", summary: AppModel.assistantSummary, tools: assistant),
        ]
      }
      let log = RequestLog(defaults: defaults)
      let conversation = Conversation(
        client: ResponsesClient(session: AppModel.makeSession(), account: model.account), settings: model.settings,
        log: log, persona: model.persona, speaker: model.speaker, tools: runner, home: model.home, alerts: alerts.text)
      var rows: [[String: Any]] = []

      for line in text.split(separator: "\n").map(String.init) {
        conversation.send(line, to: .fast, models: model.library.models, isSpoken: false)
        await conversation.finish()
        rows.append([
          "asked": line, "answer": conversation.messages.last?.text ?? "", "calls": notes.take(),
          "status": conversation.messages.last.map { "\($0.status)" } ?? "",
          "first": log.entries.first?.firstText.map(seconds) ?? -1, "running": alerts.text(),
        ])
        write(["rows": rows], to: "abilities")
      }

      write(["rows": rows, "finished": true], to: "abilities")
      defaults.removePersistentDomain(forName: "lab-abilities")
    }

    /// What every microphone setup gives in a quiet room, then what was heard in the recordings of the microphone test.
    private static func mics() async {
      let session = AVAudioSession.sharedInstance()
      var setups: [[String: Any]] = []

      for setup in MicrophoneSetup.allCases {
        let microphone = Microphone(setup)

        guard let sounds = try? microphone.start() else {
          setups.append(["setup": setup.rawValue, "error": true])

          continue
        }

        var pieces: [Sound] = []

        for await sound in sounds {
          pieces.append(sound)

          if pieces.count >= 25 { break }
        }

        let source = session.inputDataSource
        setups.append([
          "setup": setup.rawValue, "channels": pieces.last?.channels.count ?? 0, "rate": pieces.last?.rate ?? 0,
          "source": source?.dataSourceName ?? "-", "pattern": source?.selectedPolarPattern?.rawValue ?? "-",
          "noise": loudness(pieces.dropFirst(10).flatMap(\.samples)),
        ])
        microphone.stop()
        write(["setups": setups], to: "mics")
      }

      let folder = URL.documentsDirectory.appending(path: "mics")
      let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
      var rows: [[String: Any]] = []

      for file in files.sorted(by: { $0.path < $1.path }) {
        guard let audio = try? AVAudioFile(forReading: file),
          let buffer = AVAudioPCMBuffer(
            pcmFormat: audio.processingFormat, frameCapacity: AVAudioFrameCount(audio.length)),
          (try? audio.read(into: buffer)) != nil, let data = buffer.floatChannelData
        else { continue }

        let channels = (0..<Int(audio.processingFormat.channelCount)).map {
          Array(UnsafeBufferPointer(start: data[$0], count: Int(buffer.frameLength)))
        }
        let sound = Sound(channels: channels, rate: audio.processingFormat.sampleRate)
        let samples = sound.samples
        let parts = stride(from: 0, to: samples.count, by: 4_800).map {
          loudness(samples[$0..<min($0 + 4_800, samples.count)])
        }.sorted()
        rows.append([
          "file": file.lastPathComponent, "quiet": parts[parts.count / 10], "loud": parts[parts.count * 9 / 10],
          "plain": await called(samples, rate: sound.rate, isTrained: false),
          "trained": await called(samples, rate: sound.rate, isTrained: true),
        ])
        write(["setups": setups, "rows": rows], to: "mics")
      }

      write(["setups": setups, "rows": rows, "finished": true], to: "mics")
    }

    private static func loudness(_ samples: some Collection<Float>) -> Float {
      (samples.reduce(0) { $0 + $1 * $1 } / Float(max(1, samples.count))).squareRoot()
    }

    /// A real timer, very quiet. After some bells the phone says "stop" to itself.
    /// Whether the microphone goes on while the sound for "I am listening" plays. Nothing is heard of it.
    private static func cue(_ model: AppModel) async {
      model.setTalking(false)
      model.speaker.player.volume = 0
      var rows: [[String: Any]] = []

      for setup in MicrophoneSetup.allCases {
        let microphone = Microphone(setup)

        guard let sounds = try? microphone.start() else { continue }

        let clock = ContinuousClock()
        let start = clock.now
        var last = start
        var longest = 0.0
        var count = 0
        var cues = 0

        for await sound in sounds {
          let now = clock.now

          if count > 5 { longest = max(longest, seconds(now - last)) }

          last = now
          count += sound.samples.isEmpty ? 0 : 1

          if cues < 3, now - start > .seconds(Double(cues + 1)) {
            cues += 1
            model.speaker.cue()
          }

          if now - start > .seconds(5) { break }
        }

        microphone.stop()
        rows.append(["setup": setup.rawValue, "pieces": count, "longest gap": longest, "cues": cues])
        write(["rows": rows], to: "cue")
      }

      model.speaker.player.volume = 1
      write(["rows": rows, "finished": true], to: "cue")
      model.setTalking(true)
    }

    /// The same questions with other positions of the sliders. Uses the plan, changes nothing at home or in Settings.
    private static func manner(_ model: AppModel) async {
      if model.library.models.isEmpty { await model.library.load() }

      await model.home.refresh()
      let settings = AppSettings(defaults: UserDefaults(suiteName: "lab-manner") ?? .standard)
      let log = RequestLog(defaults: UserDefaults(suiteName: "lab-manner") ?? .standard)
      let runner = ToolRunner()
      let home = model.home.tools.map { DryTool(tool: $0, isFailing: false) }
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
            client: ResponsesClient(session: AppModel.makeSession(), account: model.account), settings: settings,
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
          let player = AudioPlayer()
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
        "Сегодня в мире произошло много событий",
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
          rows.append(["text": text, "call": isCall, "level": level, "plain": plain, "trained": trained])
          write(["rows": rows, "training": times], to: "far")
        }
      }

      write(["rows": rows, "finished": true, "training": times], to: "far")
    }

    /// "called" when a waiting Mia would react, and the phrase she hears.
    private static func called(_ samples: [Float], rate: Double = PokkaVoice.sampleRate, isTrained: Bool) async
      -> [String]
    {
      guard
        let recognizer = try? await Recognizer(
          language: .russian, hints: Trigger.hints(for: .russian), isTrained: isTrained),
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
      let home = HomeAssistant(store: MemoryStore(), defaults: defaults, session: AppModel.makeSession())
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
    private static func brain(_ model: AppModel) async {
      if model.library.models.isEmpty { await model.library.load() }

      let text = (try? String(contentsOf: .documentsDirectory.appending(path: "questions.txt"), encoding: .utf8)) ?? ""
      var rows: [[String: Any]] = []

      for question in text.split(separator: "\n").map(String.init) {
        model.conversation.send(question, to: .fast, models: model.library.models, isSpoken: false)
        await model.conversation.finish()
        let entry = model.log.entries.first
        let answer = model.conversation.messages.last
        rows.append([
          "question": question, "answer": answer?.text ?? "", "status": answer.map { "\($0.status)" } ?? "",
          "model": entry?.model ?? "", "first": entry?.firstText.map(seconds) ?? -1,
          "total": entry.map { seconds($0.total) } ?? -1, "actions": entry?.actions ?? [],
        ])
        write(["rows": rows], to: "brain")
      }

      write(
        ["rows": rows, "finished": true, "home": "\(model.home.state)", "devices": !model.home.devices.isEmpty],
        to: "brain")
    }

    private static func download(_ model: AppModel) async {
      let clock = ContinuousClock()

      for pack in model.voices.packs.reversed() {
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

      for pack in model.voices.packs {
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
