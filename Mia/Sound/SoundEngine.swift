import AVFoundation
import Observation
import Synchronization
import UIKit

nonisolated struct Sound: Sendable {
  let samples: [Float]
  let rate: Double
}

/// The one audio engine of the app: the microphone and the voice of Mia go through it together, as in a call on the
/// loudspeaker. A second engine would count as another program, and the phone turns those down during a call.
///
/// While Mia listens it runs without a break, also when nobody reads the microphone. That keeps the app alive in the
/// background, where a recording can hardly be started again.
@Observable
final class SoundEngine {
  private enum Purpose { case talking, playing }

  private struct Running {
    let engine: AVAudioEngine
    let player: AVAudioPlayerNode
    let purpose: Purpose
    /// Other programs may play at the same time.
    let isShared: Bool
    let observer: any NSObjectProtocol
  }

  // MARK: - Properties

  /// A phone call or Siri has the sound right now.
  private(set) var isInterrupted = false
  /// The sound was given back.
  @ObservationIgnored var onReturn: () -> Void = {}
  @ObservationIgnored private var running: Running?
  @ObservationIgnored private let sink = SoundSink()
  @ObservationIgnored private var interruptions: (any NSObjectProtocol)?

  var isRunning: Bool { running?.engine.isRunning ?? false }

  // MARK: - Initialization

  init() {
    interruptions = NotificationCenter.default.addObserver(
      forName: AVAudioSession.interruptionNotification, object: nil, queue: .main
    ) { [weak self] notification in
      let type = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt

      let hasEnded = type == AVAudioSession.InterruptionType.ended.rawValue

      MainActor.assumeIsolated {
        self?.isInterrupted = !hasEnded

        if hasEnded { self?.onReturn() }
      }
    }
  }

  // MARK: - Interface

  /// The microphone as a stream of short pieces. A new reader takes the place of the last one.
  func listen() throws(EarError) -> AsyncStream<Sound> {
    do {
      if running?.purpose != .talking || !isRunning { try build(.talking) }
    } catch {
      close()

      throw .noSound
    }

    return sink.open()
  }

  func endListening() { sink.close() }

  /// Mia does not listen any more, or the sound is lost and has to be built up anew.
  func close() {
    guard let running else { return }

    NotificationCenter.default.removeObserver(running.observer)
    running.engine.inputNodeIfUsed(running.purpose == .talking)?.removeTap(onBus: 0)
    running.player.stop()
    running.engine.stop()
    self.running = nil
  }

  /// The app is in front again: what was built up in the background lets others play from now on.
  func share() {
    isInterrupted = false

    guard let old = running, old.purpose == .talking, !old.isShared,
      (try? AVAudioSession.sharedInstance().setCategory(.playAndRecord, mode: .voiceChat, options: Self.shared)) != nil
    else { return }

    running = Running(
      engine: old.engine, player: old.player, purpose: .talking, isShared: true, observer: old.observer)
    goOn()
  }

  /// Where to play, and the mixer behind it. Without a microphone the phone plays as it does music.
  func player() throws -> (node: AVAudioPlayerNode, mixer: AVAudioMixerNode) {
    if running == nil { try build(.playing) }

    guard let running else { throw EarError.noSound }

    if !running.engine.isRunning { try running.engine.start() }

    return (running.player, running.engine.mainMixerNode)
  }

  func endPlaying() {
    if running?.purpose == .playing { close() }
  }

  // MARK: - Private

  private static let shared: AVAudioSession.CategoryOptions = [.defaultToSpeaker, .mixWithOthers]

  private func build(_ purpose: Purpose) throws {
    close()
    #if DEBUG
      // Tests must not talk through the speaker of the Mac, nor listen to its room.
      if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil { throw EarError.noSound }
    #endif

    // Other programs may go on playing. In the background only a recording that does not share can be started.
    let isShared = purpose == .playing || UIApplication.shared.applicationState != .background
    let session = AVAudioSession.sharedInstance()

    switch purpose {
    case .talking:
      try session.setCategory(
        .playAndRecord, mode: .voiceChat, options: isShared ? Self.shared : [.defaultToSpeaker])
    case .playing:
      try session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
    }

    try session.setActive(true)
    let engine = AVAudioEngine()

    if purpose == .talking {
      try engine.inputNode.setVoiceProcessingEnabled(true)
      // Music of other programs would be turned down for as long as Mia listens.
      engine.inputNode.voiceProcessingOtherAudioDuckingConfiguration = .init(
        enableAdvancedDucking: false, duckingLevel: .min)
    }

    let player = AVAudioPlayerNode()
    engine.attach(player)
    engine.connect(
      player, to: engine.mainMixerNode,
      format: AVAudioFormat(standardFormatWithSampleRate: PokkaVoice.sampleRate, channels: 1))

    if purpose == .talking {
      let format = engine.inputNode.outputFormat(forBus: 0)

      guard format.sampleRate > 0, format.channelCount > 0 else { throw EarError.noSound }

      sink.tap(engine.inputNode, format: format)
    }

    // The processing of a call stops the engine once more right after the start, and so does a new headset.
    let observer = NotificationCenter.default.addObserver(
      forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main
    ) { [weak self] _ in
      MainActor.assumeIsolated { self?.goOn() }
    }
    running = Running(engine: engine, player: player, purpose: purpose, isShared: isShared, observer: observer)
    engine.prepare()
    try engine.start()
    isInterrupted = false
  }

  private func goOn() {
    guard let running, !running.engine.isRunning else { return }

    try? running.engine.start()
  }
}

extension AVAudioEngine {
  /// Asking an engine for its input makes it use the microphone, so this is only done when it does already.
  fileprivate func inputNodeIfUsed(_ isUsed: Bool) -> AVAudioInputNode? { isUsed ? inputNode : nil }
}

/// Takes the pieces from the audio thread to whoever reads them right now.
private nonisolated final class SoundSink: Sendable {
  private let reader = Mutex<AsyncStream<Sound>.Continuation?>(nil)

  func open() -> AsyncStream<Sound> {
    // Ten seconds are kept while recognition starts, so the first words are not lost.
    let (stream, continuation) = AsyncStream.makeStream(of: Sound.self, bufferingPolicy: .bufferingNewest(100))
    reader.withLock { old in
      old?.finish()
      old = continuation
    }

    return stream
  }

  func close() {
    reader.withLock { old in
      old?.finish()
      old = nil
    }
  }

  /// After the processing the first channel is the result, the others are what went into it.
  func tap(_ node: AVAudioInputNode, format: AVAudioFormat) {
    node.installTap(onBus: 0, bufferSize: AVAudioFrameCount(format.sampleRate / 10), format: format) {
      [self] buffer, _ in
      guard let data = buffer.floatChannelData, buffer.frameLength > 0 else { return }

      let samples = Array(UnsafeBufferPointer(start: data[0], count: Int(buffer.frameLength)))
      _ = reader.withLock { $0?.yield(Sound(samples: samples, rate: buffer.format.sampleRate)) }
    }
  }
}
