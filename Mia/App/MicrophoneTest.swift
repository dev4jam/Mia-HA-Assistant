#if DEBUG
  import AVFoundation
  import MiaTheme
  import MiaUI
  import SwiftUI

  struct MicrophoneTestView: View {
    static let title = "Microphone test"

    @Environment(AppModel.self) private var model
    @State private var test = MicrophoneTest()
    @State private var task: Task<Void, Never>?

    var body: some View {
      @Bindable var settings = model.settings

      SoftPage(Self.title) {
        SoftSection {
          SoftMenu(
            "Mia listens with", selection: $settings.microphone,
            options: MicrophoneSetup.allCases.map { ($0, $0.rawValue.capitalized) })
        }

        SoftSection(
          footer: "Takes two minutes. Start, walk to where you usually talk and say “Эй, Мия, включи свет” after "
            + "every bell, in your normal voice. The recordings stay on this device."
        ) {
          Text(verbatim: test.status)

          Button(test.isRunning ? "Stop" : "Start") {
            if test.isRunning { task?.cancel() } else { task = Task { await test.run(model) } }
          }
        }
      }
      .onDisappear { task?.cancel() }
    }
  }

  /// Records the owner's voice from across the room with every microphone setup in turn. The files stay in
  /// `Documents/mics`, `-lab mics` measures them.
  @Observable final class MicrophoneTest {
    private(set) var status = "Ready"
    private(set) var isRunning = false

    static let rounds = 4

    func run(_ model: AppModel, rounds: Int = MicrophoneTest.rounds) async {
      isRunning = true
      UIApplication.shared.isIdleTimerDisabled = true
      defer {
        isRunning = false
        if Task.isCancelled { status = "Stopped" }
      }
      let folder = URL.documentsDirectory.appending(path: "mics")
      try? FileManager.default.removeItem(at: folder)
      try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
      status = "Walk to your place"
      model.speaker.say(
        "Отойди туда, откуда обычно говоришь. После каждого звонка скажи обычным голосом: эй, Мия, включи свет.",
        language: .russian)
      await model.speaker.finish()
      try? await Task.sleep(for: .seconds(6))
      let setups = MicrophoneSetup.allCases

      // Another order in every round, so that nobody gets the freshest voice every time.
      for round in 0..<rounds {
        for index in setups.indices {
          guard !Task.isCancelled else { return }

          let setup = setups[(index + round) % setups.count]
          status = "\(round * setups.count + index + 1) of \(rounds * setups.count)"
          await record(setup, model, to: folder.appending(path: "\(round)-\(setup.rawValue).caf"))
        }
      }

      guard !Task.isCancelled else { return }

      status = "Done, thank you"
      model.speaker.say("Готово, спасибо.", language: .russian)
    }

    private func record(_ setup: MicrophoneSetup, _ model: AppModel, to url: URL) async {
      let microphone = Microphone(setup)

      guard let sounds = try? microphone.start() else { return }

      try? await Task.sleep(for: .milliseconds(400))
      await model.speaker.ring(nil, language: .russian)
      let end = ContinuousClock.now + .seconds(4)
      let start = ContinuousClock.now
      var channels: [[Float]] = []
      var rate = 48_000.0

      // Pieces from before the bell are thrown away by their number, the stream has kept them.
      for await sound in sounds {
        if channels.isEmpty { channels = sound.channels.map { _ in [] } }

        if ContinuousClock.now - start > .milliseconds(100) {
          for index in channels.indices { channels[index] += sound.channels[index] }
        }

        rate = sound.rate

        if ContinuousClock.now > end { break }
      }

      microphone.stop()
      save(channels, rate, to: url)
    }

    private func save(_ channels: [[Float]], _ rate: Double, to url: URL) {
      guard let count = channels.first?.count, count > 0,
        let format = AVAudioFormat(standardFormatWithSampleRate: rate, channels: AVAudioChannelCount(channels.count)),
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(count)),
        let data = buffer.floatChannelData, let file = try? AVAudioFile(forWriting: url, settings: format.settings)
      else { return }

      for (index, samples) in channels.enumerated() { data[index].update(from: samples, count: count) }

      buffer.frameLength = AVAudioFrameCount(count)
      try? file.write(from: buffer)
    }
  }
#endif
