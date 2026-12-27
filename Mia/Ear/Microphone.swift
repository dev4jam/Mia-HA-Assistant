import AVFoundation

nonisolated struct Sound: Sendable {
  let samples: [Float]
  let rate: Double
}

/// The microphone of the phone as a stream of short pieces.
final class Microphone {
  private var engine: AVAudioEngine?

  func start() throws(EarError) -> AsyncStream<Sound> {
    stop()

    do {
      let session = AVAudioSession.sharedInstance()
      try session.setCategory(.playAndRecord, options: [.defaultToSpeaker])
      try session.setActive(true)
    } catch {
      throw .noSound
    }

    let engine = AVAudioEngine()
    let format = engine.inputNode.outputFormat(forBus: 0)

    guard format.sampleRate > 0, format.channelCount > 0 else { throw .noSound }

    // Ten seconds are kept while recognition starts, so the first words are not lost.
    let (stream, continuation) = AsyncStream.makeStream(of: Sound.self, bufferingPolicy: .bufferingNewest(100))
    Self.tap(engine.inputNode, format: format, continuation)

    do { try engine.start() } catch { throw .noSound }

    self.engine = engine

    return stream
  }

  func stop() {
    engine?.inputNode.removeTap(onBus: 0)
    engine?.stop()
    engine = nil
  }

  /// The callback comes on an audio thread, so it must not belong to the main actor.
  private nonisolated static func tap(
    _ node: AVAudioInputNode, format: AVAudioFormat, _ continuation: AsyncStream<Sound>.Continuation
  ) {
    node.installTap(onBus: 0, bufferSize: AVAudioFrameCount(format.sampleRate / 10), format: format) { buffer, _ in
      guard let channel = buffer.floatChannelData?[0], buffer.frameLength > 0 else { return }

      let samples = Array(UnsafeBufferPointer(start: channel, count: Int(buffer.frameLength)))
      continuation.yield(Sound(samples: samples, rate: format.sampleRate))
    }
  }
}
