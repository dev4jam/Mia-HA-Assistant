import AVFoundation
import Observation

/// Something that turns what is said in the room into text.
protocol Listening: AnyObject {
  /// Loudness from 0 to 1, for the animation.
  var level: Float { get }
  /// Listens until the reader stops reading. Ends with an error when the sound or the recognition is lost.
  func listen(_ language: ConversationLanguage, hints: [String]) -> AsyncThrowingStream<Heard, any Error>
  /// The sound itself at 16 kHz, from this many seconds after the start of listening.
  func sound(since start: Double) -> [Float]
  /// How many seconds of sound there are since the start of listening.
  var soundEnd: Double { get }
}

/// Where the sound comes from: the microphone, or a recording in a lab.
protocol SoundSource: AnyObject {
  func listen() throws -> AsyncStream<Sound>
  func endListening()
  func close()
}

extension SoundEngine: SoundSource {}

/// One session of speech to text: the recognition of the phone, or a made-up one in the tests.
nonisolated protocol Recognizing: Sendable {
  var format: AVAudioFormat { get }
  var results: any AsyncSequence<Heard, any Error> { get }
  func add(_ buffer: sending AVAudioPCMBuffer)
  func cancel() async
}

/// The microphone and the recognition together.
@Observable
final class Ear: Listening {
  // MARK: - Properties

  private(set) var level: Float = 0

  @ObservationIgnored private let sound: SoundSource
  @ObservationIgnored private let isAllowed: () async -> Bool
  @ObservationIgnored private let recognizer: (ConversationLanguage, [String]) async throws -> any Recognizing
  @ObservationIgnored private var recent = RecentSound()
  @ObservationIgnored private var lastSound = ContinuousClock.now
  @ObservationIgnored private var running: Task<Void, Never>?

  /// The microphone counts as lost after this time without a single piece of sound.
  private static let patience = Duration.seconds(4)

  // MARK: - Initialization

  init(
    _ sound: SoundSource,
    isAllowed: @escaping () async -> Bool = { await AVAudioApplication.requestRecordPermission() },
    recognizer: @escaping (ConversationLanguage, [String]) async throws -> any Recognizing = {
      try await Recognizer(language: $0, hints: $1)
    }
  ) {
    self.sound = sound
    self.isAllowed = isAllowed
    self.recognizer = recognizer
  }

  // MARK: - Interface

  func listen(_ language: ConversationLanguage, hints: [String]) -> AsyncThrowingStream<Heard, any Error> {
    let (stream, continuation) = AsyncThrowingStream.makeStream(of: Heard.self)
    let previous = running
    previous?.cancel()
    // What was said before is over. Otherwise the first seconds would still be read from the old sound.
    let session = recent.begin()
    let task = Task {
      await previous?.value

      do {
        try Task.checkCancellation()
        try await run(language, hints, session) { continuation.yield($0) }
        continuation.finish()
      } catch {
        continuation.finish(throwing: error)
      }
    }
    running = task
    continuation.onTermination = { _ in task.cancel() }

    return stream
  }

  func sound(since start: Double) -> [Float] { recent.since(start) }

  var soundEnd: Double { recent.end }

  // MARK: - Private

  private func run(
    _ language: ConversationLanguage, _ hints: [String], _ session: Int,
    onHeard: @escaping @MainActor @Sendable (Heard) -> Void
  )
    async throws
  {
    guard await isAllowed() else { throw EarError.noMicrophone }

    // Mia may have been switched off while the phone was asking.
    try Task.checkCancellation()
    let sounds = try sound.listen()
    defer {
      sound.endListening()
      level = 0
    }
    let recognizer = try await recognizer(language, hints)
    lastSound = .now

    do {
      try await withTaskCancellationHandler {
        // The first part that ends takes the others with it.
        try await withThrowingTaskGroup(of: Void.self) { group in
          group.addTask { try await self.read(recognizer, onHeard) }
          group.addTask { try await self.feed(sounds, to: recognizer, session) }
          group.addTask { try await self.watch() }

          defer { group.cancelAll() }

          try await group.next()
        }
      } onCancel: {
        Task { await recognizer.cancel() }
      }
    } catch {
      await recognizer.cancel()

      // At the end of a listening the sound ends as well. It is not lost, and Mia may already speak through it.
      if error as? EarError == .noSound, !Task.isCancelled { sound.close() }

      throw error
    }
  }

  private func read(_ recognizer: any Recognizing, _ onHeard: @MainActor (Heard) -> Void) async throws {
    for try await heard in recognizer.results { onHeard(heard) }

    throw EarError.failed
  }

  private func feed(_ sounds: AsyncStream<Sound>, to recognizer: any Recognizing, _ session: Int) async throws {
    var converter: SoundConverter?
    var plain: SoundConverter?
    let format = AVAudioFormat(standardFormatWithSampleRate: LogMel.rate, channels: 1)

    for await sound in sounds {
      lastSound = .now
      level = AudioLevel.of(sound.samples)

      guard let buffer = SoundConverter.buffer(sound.samples, rate: sound.rate) else { continue }

      if converter == nil { converter = SoundConverter(from: buffer.format, to: recognizer.format) }

      if plain == nil, let format { plain = SoundConverter(from: buffer.format, to: format) }

      if let piece = plain?.convert(buffer), let data = piece.floatChannelData?[0] {
        recent.add(Array(UnsafeBufferPointer(start: data, count: Int(piece.frameLength))), of: session)
      }

      if let converted = converter?.convert(buffer) {
        // A new buffer every time, and nothing here keeps it.
        nonisolated(unsafe) let piece = converted
        recognizer.add(piece)
      }
    }

    throw EarError.noSound
  }

  private func watch() async throws {
    while lastSound.duration(to: .now) < Self.patience { try await Task.sleep(for: .seconds(1)) }

    throw EarError.noSound
  }
}
