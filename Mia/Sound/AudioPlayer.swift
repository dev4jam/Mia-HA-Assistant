import AVFoundation
import Synchronization

/// Where a player gets its node from: the engine of the app, or one without a loudspeaker in the tests.
protocol SoundOutput: AnyObject {
  func player() throws -> (node: AVAudioPlayerNode, mixer: AVAudioMixerNode)
  func endPlaying()
}

extension SoundEngine: SoundOutput {}

/// Plays samples as they are generated and knows how loud they are right now.
@Observable
final class AudioPlayer {
  // MARK: - Properties

  /// Loudness from 0 to 1, for the animation.
  private(set) var level: Float = 0

  @ObservationIgnored private let sound: any SoundOutput
  @ObservationIgnored private var output: (node: AVAudioPlayerNode, mixer: AVAudioMixerNode)?
  @ObservationIgnored private var levels: Task<Void, Never>?
  @ObservationIgnored private var pending = 0
  @ObservationIgnored private var generation = 0
  @ObservationIgnored private var waiters: [CheckedContinuation<Void, Never>] = []

  #if DEBUG
    /// For measurements that should not disturb anybody.
    var volume: Float = 1 { didSet { output?.node.volume = volume } }
  #endif

  // MARK: - Initialization

  init(_ sound: any SoundOutput) { self.sound = sound }

  // MARK: - Interface

  func start() throws {
    let output = try sound.player()

    if output.node !== self.output?.node {
      forget()
      self.output = output
    }

    #if DEBUG
      output.node.volume = volume
    #endif

    if levels == nil { watchLevel(output.mixer) }

    output.node.play()
  }

  func play(_ samples: [Float]) {
    // The node may be left from an engine that is gone, while a new one runs already.
    guard let output, output.node.engine?.isRunning == true,
      let buffer = SoundConverter.buffer(samples, rate: PokkaVoice.sampleRate)
    else { return }

    pending += 1
    let generation = generation
    Self.schedule(buffer, on: output.node) { [weak self] in
      Task { @MainActor in self?.didPlay(generation) }
    }
  }

  /// Waits until everything that was scheduled has been heard.
  func finish() async {
    guard pending > 0 else { return }

    await withCheckedContinuation { waiters.append($0) }
  }

  func stop() {
    output?.node.stop()
    forget()
    sound.endPlaying()
  }

  // MARK: - Private

  private func forget() {
    generation += 1
    pending = 0

    // Without its engine, which may be closed at any time, the mixer has no tap left, and asking it crashes the app.
    if let mixer = output?.mixer, let engine = mixer.engine {
      withExtendedLifetime(engine) { mixer.removeTap(onBus: 0) }
    }

    output = nil
    levels?.cancel()
    levels = nil
    level = 0
    resumeWaiters()
  }

  private func didPlay(_ generation: Int) {
    guard generation == self.generation else { return }

    pending -= 1

    if pending == 0 { resumeWaiters() }
  }

  private func resumeWaiters() {
    let waiting = waiters
    waiters = []

    for waiter in waiting { waiter.resume() }
  }

  private func watchLevel(_ mixer: AVAudioMixerNode) {
    let (stream, continuation) = AsyncStream.makeStream(of: Float.self, bufferingPolicy: .bufferingNewest(1))
    mixer.removeTap(onBus: 0)
    AudioLevel.tap(mixer, continuation)
    levels = Task { [weak self] in
      for await value in stream { self?.level = value }
    }
  }

  /// The callback comes on an audio thread, so it must not belong to the main actor.
  private nonisolated static func schedule(
    _ buffer: sending AVAudioPCMBuffer, on node: AVAudioPlayerNode, done: @escaping @Sendable () -> Void
  ) {
    node.scheduleBuffer(buffer, completionCallbackType: .dataPlayedBack) { _ in done() }
  }
}

nonisolated enum AudioLevel {
  static func tap(_ node: AVAudioNode, _ continuation: AsyncStream<Float>.Continuation) {
    node.installTap(onBus: 0, bufferSize: 1_024, format: nil) { buffer, _ in
      guard let samples = buffer.floatChannelData?[0], buffer.frameLength > 0 else { return }

      continuation.yield(of(UnsafeBufferPointer(start: samples, count: Int(buffer.frameLength))))
    }
  }

  #if DEBUG
    /// The plain root mean square, for measurements.
    static func tapRaw(_ node: AVAudioNode, _ continuation: AsyncStream<Float>.Continuation) {
      node.installTap(onBus: 0, bufferSize: 4_800, format: nil) { buffer, _ in
        guard let samples = buffer.floatChannelData?[0], buffer.frameLength > 0 else { return }

        let sum = (0..<Int(buffer.frameLength)).reduce(Float(0)) { $0 + samples[$1] * samples[$1] }
        continuation.yield((sum / Float(buffer.frameLength)).squareRoot())
      }
    }
  #endif

  /// Root mean square scaled so that ordinary speech uses the whole range.
  static func of(_ samples: some Collection<Float>) -> Float {
    guard !samples.isEmpty else { return 0 }

    let mean = samples.reduce(0) { $0 + $1 * $1 } / Float(samples.count)

    return min(1, mean.squareRoot() * 5)
  }
}
