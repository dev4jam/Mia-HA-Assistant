import AVFoundation
import Testing

@testable import Mia

/// An engine that renders by hand: nothing is heard, no microphone is used.
private final class SilentOutput: SoundOutput {
  private var engine: AVAudioEngine?
  private var node: AVAudioPlayerNode?
  private(set) var built = 0

  func player() throws -> (node: AVAudioPlayerNode, mixer: AVAudioMixerNode) {
    if let engine, let node { return (node, engine.mainMixerNode) }

    let engine = AVAudioEngine()
    let node = AVAudioPlayerNode()
    let format = try #require(AVAudioFormat(standardFormatWithSampleRate: PokkaVoice.sampleRate, channels: 1))
    try engine.enableManualRenderingMode(.realtime, format: format, maximumFrameCount: 1_024)
    engine.attach(node)
    engine.connect(node, to: engine.mainMixerNode, format: format)
    try engine.start()
    (self.engine, self.node) = (engine, node)
    built += 1

    return (node, engine.mainMixerNode)
  }

  func endPlaying() {}

  /// As `SoundEngine.close`: the last one who holds the engine lets go of it.
  func close() {
    node?.stop()
    engine?.stop()
    (engine, node) = (nil, nil)
  }
}

/// The sound of a room in which nobody speaks. It stays open until it is closed.
private final class SilentRoom: SoundSource {
  private var sounds: AsyncStream<Sound>.Continuation?
  private(set) var listens = 0
  private(set) var closes = 0

  func listen() -> AsyncStream<Sound> {
    let (stream, continuation) = AsyncStream.makeStream(of: Sound.self)
    sounds = continuation
    listens += 1

    return stream
  }

  func endListening() { sounds?.finish() }
  func close() { closes += 1 }
}

private nonisolated final class DeafRecognizer: Recognizing {
  let format: AVAudioFormat
  private let heard = AsyncThrowingStream.makeStream(of: Heard.self)

  init() throws {
    format = try #require(AVAudioFormat(standardFormatWithSampleRate: 16_000, channels: 1))
  }

  var results: any AsyncSequence<Heard, any Error> { heard.stream }
  func add(_ buffer: sending AVAudioPCMBuffer) {}
  func cancel() async { heard.continuation.finish() }
}

/// On 31.12.2026 the app crashed in a conversation: the end of a listening closed the engine while Mia already spoke,
/// and the next sentence took the meter of the loudness off a mixer whose engine was gone.
struct SoundTests {
  private let samples = [Float](repeating: 0.1, count: 2_400)

  @Test func speaksOnWhenTheEngineWasReplaced() throws {
    let output = SilentOutput()
    let player = AudioPlayer(output)
    try player.start()
    player.play(samples)
    output.close()
    try player.start()
    player.play(samples)
    #expect(output.built == 2)
  }

  @Test func stopsWhenTheEngineIsGone() throws {
    let output = SilentOutput()
    let player = AudioPlayer(output)
    try player.start()
    output.close()
    player.stop()
    #expect(player.level == 0)
  }

  /// Nobody plays the old pieces any more, so waiting for them has to end.
  @Test(.timeLimit(.minutes(1))) func doesNotWaitForTheOldEngine() async throws {
    let output = SilentOutput()
    let player = AudioPlayer(output)
    try player.start()
    player.play(samples)
    let waiting = Task { await player.finish() }
    await Task.yield()
    output.close()
    try player.start()
    await waiting.value
  }

  /// Which part of a listening ends first is chance, so it is tried often.
  @Test(.timeLimit(.minutes(1))) func endOfListeningKeepsTheEngine() async throws {
    let room = SilentRoom()
    let ear = Ear(room, isAllowed: { true }, recognizer: { _, _ in try DeafRecognizer() })

    for round in 1...300 {
      let heard = ear.listen(.russian, hints: [])
      let reading = Task { for try await _ in heard {} }

      while room.listens < round { await Task.yield() }

      try await Task.sleep(for: .milliseconds(1))
      reading.cancel()
      _ = await reading.result
    }

    // Waits for the last round.
    let last = ear.listen(.russian, hints: [])
    while room.listens <= 300 { await Task.yield() }
    #expect(room.closes == 0)
    withExtendedLifetime(last) {}
  }

  @Test(.timeLimit(.minutes(1))) func lostSoundClosesTheEngine() async throws {
    let room = SilentRoom()
    let ear = Ear(room, isAllowed: { true }, recognizer: { _, _ in try DeafRecognizer() })
    let heard = ear.listen(.russian, hints: [])
    let reading = Task { for try await _ in heard {} }

    while room.listens == 0 { await Task.yield() }

    room.endListening()
    await #expect(throws: EarError.noSound) { try await reading.value }
    #expect(room.closes == 1)
  }
}
