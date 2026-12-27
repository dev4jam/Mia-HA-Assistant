#if DEBUG
  import Foundation

  /// Measurements on a real phone, started with `-lab voice`. Results go to `Documents/lab-*.json`.
  enum Lab {
    static func runIfAsked(_ model: AppModel) async {
      switch UserDefaults.standard.string(forKey: "lab") {
      case "download": await download(model)
      case "voice": await voice(model)
      case "ear": await ear(model)
      default: return
      }
    }

    nonisolated static func write(_ value: Any, to name: String) {
      guard let data = try? JSONSerialization.data(withJSONObject: value, options: [.prettyPrinted, .sortedKeys])
      else { return }

      try? data.write(to: .documentsDirectory.appending(path: "lab-\(name).json"))
    }

    static func memory() -> Int {
      var info = task_vm_info_data_t()
      var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
      let result = withUnsafeMutablePointer(to: &info) {
        $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
          task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
        }
      }

      return result == KERN_SUCCESS ? Int(info.phys_footprint) / 1_048_576 : -1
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
          let before = memory()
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
            "memory before": before, "memory after": memory(), "rows": rows,
          ])
          write(report, to: "voice")
        }
      }

      write(report + [["finished": true]], to: "voice")
    }

    /// Speaks every line of `Documents/phrases.txt` (language, tab, text) into the recognizer, without any sound.
    private static func ear(_ model: AppModel) async {
      let pack = UserDefaults.standard.string(forKey: "pack") ?? "full"

      guard let list = try? String(contentsOf: .documentsDirectory.appending(path: "phrases.txt"), encoding: .utf8),
        let directory = model.voices.directory(of: pack)
      else {
        write(["error": "no phrases or voice"], to: "ear")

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
            "text": text, "heard": heard, "audio": stats.audio, "repeats": stats.repeats, "first": stats.first,
            "recognition": seconds(start.duration(to: ContinuousClock().now)),
          ])

          if index % 10 == 0 { write(["rows": rows], to: "ear") }
        }

        write(["rows": rows, "finished": true, "memory": memory()], to: "ear")
      } catch {
        write(["rows": rows, "error": "\(error)"], to: "ear")
      }
    }

    private static func transcribe(_ samples: [Float], language: ConversationLanguage) async throws -> String {
      let recognizer = try await Recognizer(language: language, hints: [])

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
