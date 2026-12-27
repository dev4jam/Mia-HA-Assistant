import AVFoundation
import Synchronization

/// Plays samples as they are generated and knows how loud they are right now.
@Observable
final class AudioPlayer {
  // MARK: - Properties

  /// Loudness from 0 to 1, for the animation.
  private(set) var level: Float = 0

  @ObservationIgnored private let engine = AVAudioEngine()
  @ObservationIgnored private let node = AVAudioPlayerNode()
  @ObservationIgnored private let format = AVAudioFormat(
    standardFormatWithSampleRate: PokkaVoice.sampleRate, channels: 1)
  @ObservationIgnored private var levels: Task<Void, Never>?
  @ObservationIgnored private var pending = 0
  @ObservationIgnored private var generation = 0
  @ObservationIgnored private var waiters: [CheckedContinuation<Void, Never>] = []

  #if DEBUG
    /// For measurements that should not disturb anybody.
    var volume: Float {
      get { node.volume }
      set { node.volume = newValue }
    }
  #endif

  // MARK: - Interface

  func start() throws {
    guard let format else { return }

    if node.engine == nil {
      engine.attach(node)
      engine.connect(node, to: engine.mainMixerNode, format: format)
    }

    if !engine.isRunning {
      watchLevel()
      try engine.start()
    }

    node.play()
  }

  func play(_ samples: [Float]) {
    guard let format, !samples.isEmpty, engine.isRunning,
      let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count)),
      let channel = buffer.floatChannelData?[0]
    else { return }

    channel.update(from: samples, count: samples.count)
    buffer.frameLength = buffer.frameCapacity
    pending += 1
    let generation = generation
    Self.schedule(buffer, on: node) { [weak self] in
      Task { @MainActor in self?.didPlay(generation) }
    }
  }

  /// Waits until everything that was scheduled has been heard.
  func finish() async {
    guard pending > 0 else { return }

    await withCheckedContinuation { waiters.append($0) }
  }

  func stop() {
    generation += 1
    pending = 0
    node.stop()
    engine.stop()
    engine.mainMixerNode.removeTap(onBus: 0)
    levels?.cancel()
    levels = nil
    level = 0
    resumeWaiters()
  }

  // MARK: - Private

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

  private func watchLevel() {
    let (stream, continuation) = AsyncStream.makeStream(of: Float.self, bufferingPolicy: .bufferingNewest(1))
    engine.mainMixerNode.removeTap(onBus: 0)
    AudioLevel.tap(engine.mainMixerNode, continuation)
    levels?.cancel()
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
