import AVFoundation

nonisolated struct Sound: Sendable {
  /// The channels one after the other. Recognition gets their average.
  let channels: [[Float]]
  let rate: Double

  var samples: [Float] {
    guard let first = channels.first else { return [] }

    guard channels.count > 1 else { return first }

    let share = 1 / Float(channels.count)

    return first.indices.map { index in channels.reduce(0) { $0 + $1[index] } * share }
  }
}

/// Which microphones of the phone listen.
nonisolated enum MicrophoneSetup: String, CaseIterable, Sendable {
  /// What the system picks by itself: the one at the bottom.
  case bottom
  /// At the top of the screen, directed towards the person in front of it.
  case front
  /// Several microphones as a pair, directed to the front.
  case stereo
  /// The processing of a call on the loudspeaker: echo and noise are taken out, quiet speech is made louder.
  case speakerphone
}

/// The microphone of the phone as a stream of short pieces.
final class Microphone {
  private let setup: MicrophoneSetup
  private var engine: AVAudioEngine?

  init(_ setup: MicrophoneSetup) { self.setup = setup }

  func start() throws(EarError) -> AsyncStream<Sound> {
    stop()
    let engine = AVAudioEngine()

    do {
      let session = AVAudioSession.sharedInstance()
      try session.setCategory(
        .playAndRecord, mode: setup == .speakerphone ? .voiceChat : .default, options: [.defaultToSpeaker])
      try session.setActive(true)
      try choose(session)

      if setup == .speakerphone {
        try engine.inputNode.setVoiceProcessingEnabled(true)
        // As in a call everything else would be turned down, also the bell and the voice of Mia.
        engine.inputNode.voiceProcessingOtherAudioDuckingConfiguration = .init(
          enableAdvancedDucking: false, duckingLevel: .min)
      }
    } catch {
      throw .noSound
    }

    let format = engine.inputNode.outputFormat(forBus: 0)

    guard format.sampleRate > 0, format.channelCount > 0 else { throw .noSound }

    // Ten seconds are kept while recognition starts, so the first words are not lost.
    let (stream, continuation) = AsyncStream.makeStream(of: Sound.self, bufferingPolicy: .bufferingNewest(100))
    // After voice processing the first channel is the result, the others are what went into it.
    Self.tap(
      engine.inputNode, format: format, channels: setup == .speakerphone ? 1 : Int(format.channelCount), continuation)

    do { try engine.start() } catch { throw .noSound }

    self.engine = engine

    return stream
  }

  func stop() {
    engine?.inputNode.removeTap(onBus: 0)
    engine?.stop()
    engine = nil
  }

  // MARK: - Private

  /// The choice stays with the session, so the default takes an earlier one back.
  private func choose(_ session: AVAudioSession) throws {
    let input = session.availableInputs?.first { $0.portType == .builtInMic }

    guard setup == .front || setup == .stereo else {
      try input?.setPreferredDataSource(nil)

      return
    }

    guard let input, let front = input.dataSources?.first(where: { $0.orientation == .front }) else { return }

    let pattern: AVAudioSession.PolarPattern = setup == .stereo ? .stereo : .cardioid

    if front.supportedPolarPatterns?.contains(pattern) == true { try front.setPreferredPolarPattern(pattern) }

    try session.setPreferredInput(input)
    try input.setPreferredDataSource(front)

    if setup == .stereo { try session.setPreferredInputOrientation(.portrait) }
  }

  /// The callback comes on an audio thread, so it must not belong to the main actor.
  private nonisolated static func tap(
    _ node: AVAudioInputNode, format: AVAudioFormat, channels: Int, _ continuation: AsyncStream<Sound>.Continuation
  ) {
    node.installTap(onBus: 0, bufferSize: AVAudioFrameCount(format.sampleRate / 10), format: format) { buffer, _ in
      guard let data = buffer.floatChannelData, buffer.frameLength > 0 else { return }

      let pieces = (0..<channels).map { Array(UnsafeBufferPointer(start: data[$0], count: Int(buffer.frameLength))) }
      continuation.yield(Sound(channels: pieces, rate: format.sampleRate))
    }
  }
}
