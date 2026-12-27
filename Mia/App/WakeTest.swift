#if DEBUG
  import AVFoundation
  import MiaTheme
  import Synchronization
  import SwiftUI

  /// The owner says «Эй, Мия» twenty times: first through the microphone as Mia uses it now, then as it was before.
  /// Started with `-lab wake`. The files stay in `Documents/wake`, `-lab wakes` measures them.
  struct WakeTestView: View {
    @State private var test = WakeTest()

    var body: some View {
      VStack(spacing: 32) {
        Text(verbatim: test.title)
          .font(.system(size: 56, weight: .bold))
          .minimumScaleFactor(0.5)
          .id(test.title)

        Text(verbatim: test.detail)
          .font(.title2)
          .foregroundStyle(Color.textSecondary)

        if !test.isRunning {
          Button {
            Task { await test.run() }
          } label: {
            Text(verbatim: test.isDone ? "Записать заново" : "Начать")
              .font(.title.bold())
              .padding(24)
          }
          .buttonStyle(.borderedProminent)
        }
      }
      .multilineTextAlignment(.center)
      .padding(24)
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      .background(test.isSpeaking ? Color.accentColor.opacity(0.35) : Color.surface)
    }
  }

  @Observable final class WakeTest {
    enum Take: String, CaseIterable {
      /// The processing of a call, as Mia listens now. The further channels are what went into it.
      case call
      /// The microphone at the bottom without any processing, as it was until the evening of 27.12.2026.
      case plain

      var file: URL { .documentsDirectory.appending(path: "wake/\(rawValue).caf") }
    }

    static let count = 10
    /// Seconds for one phrase.
    static let slot = 4.0

    private(set) var title = "Проверка «Эй, Мия»"
    private(set) var detail = """
      Нажми «Начать» и отойди туда, откуда обычно зовёшь. Есть 8 секунд. Когда экран станет цветным, скажи фразу \
      обычным голосом. Всего 20 раз, полторы минуты.
      """
    private(set) var isRunning = false
    private(set) var isDone = false
    private(set) var isSpeaking = false

    func run() async {
      isRunning = true
      UIApplication.shared.isIdleTimerDisabled = true
      defer { isRunning = false }

      guard await AVAudioApplication.requestRecordPermission() else { return title = "Нет доступа к микрофону" }

      try? FileManager.default.createDirectory(
        at: .documentsDirectory.appending(path: "wake"), withIntermediateDirectories: true)

      for left in (1...8).reversed() {
        (title, detail) = ("\(left)", "Иди на своё место")
        try? await Task.sleep(for: .seconds(1))
      }

      for (number, take) in Take.allCases.enumerated() {
        do { try await record(take, after: number * Self.count) } catch {
          return (title, detail) = ("Не получилось", "\(error)")
        }
      }

      isDone = true
      (title, detail) = ("Готово, спасибо", "Записи остались на этом телефоне")
    }

    private func record(_ take: Take, after said: Int) async throws {
      let session = AVAudioSession.sharedInstance()
      try session.setCategory(
        .playAndRecord, mode: take == .call ? .voiceChat : .default, options: [.defaultToSpeaker, .mixWithOthers])
      try session.setActive(true)
      let engine = AVAudioEngine()

      if take == .call { try engine.inputNode.setVoiceProcessingEnabled(true) }

      let format = engine.inputNode.outputFormat(forBus: 0)
      let store = Store()
      store.tap(engine.inputNode, format)
      engine.prepare()
      try engine.start()
      defer {
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
      }
      (title, detail) = ("…", "")
      try await Task.sleep(for: .seconds(1.5))

      // The processing of a call stops the engine once more right after the start.
      if !engine.isRunning {
        try engine.start()
        try await Task.sleep(for: .seconds(1))
      }

      store.start()
      let start = ContinuousClock.now

      for index in 0..<Self.count {
        (title, detail) = (
          index.isMultiple(of: 2) ? "Эй, Мия" : "Эй, Мия, какая сегодня погода?", "\(said + index + 1) из 20"
        )
        isSpeaking = true
        try await Task.sleep(until: start + .seconds((Double(index) + 0.8) * Self.slot), clock: .continuous)
        isSpeaking = false
        try await Task.sleep(until: start + .seconds(Double(index + 1) * Self.slot), clock: .continuous)
      }

      try await Task.sleep(for: .milliseconds(500))
      try store.save(to: take.file, rate: format.sampleRate)
    }
  }

  /// Collects all channels from the audio thread.
  private nonisolated final class Store: Sendable {
    private let channels = Mutex<[[Float]]?>(nil)

    func start() { channels.withLock { $0 = [] } }

    func tap(_ node: AVAudioInputNode, _ format: AVAudioFormat) {
      node.installTap(onBus: 0, bufferSize: 4_800, format: format) { [self] buffer, _ in
        guard let data = buffer.floatChannelData else { return }

        let pieces = (0..<Int(buffer.format.channelCount)).map {
          Array(UnsafeBufferPointer(start: data[$0], count: Int(buffer.frameLength)))
        }
        channels.withLock { all in
          guard let old = all else { return }

          all = old.isEmpty ? pieces : zip(old, pieces).map { $0 + $1 }
        }
      }
    }

    func save(to file: URL, rate: Double) throws {
      let all = channels.withLock { $0 } ?? []

      guard let count = all.first?.count, count > 0,
        let layout = AVAudioChannelLayout(
          layoutTag: kAudioChannelLayoutTag_DiscreteInOrder | AudioChannelLayoutTag(all.count))
      else { throw EarError.noSound }

      let format = AVAudioFormat(standardFormatWithSampleRate: rate, channelLayout: layout)

      guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(count)),
        let data = buffer.floatChannelData
      else { throw EarError.noSound }

      for (index, samples) in all.enumerated() { data[index].update(from: samples, count: count) }

      buffer.frameLength = AVAudioFrameCount(count)
      try AVAudioFile(forWriting: file, settings: format.settings).write(from: buffer)
    }
  }
#endif
