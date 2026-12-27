import AVFoundation
import Observation

/// Something that turns what is said in the room into text.
protocol Listening: AnyObject {
  /// Loudness from 0 to 1, for the animation.
  var level: Float { get }
  /// Listens until the reader stops reading. Ends with an error when the sound or the recognition is lost.
  func listen(_ language: ConversationLanguage, hints: [String]) -> AsyncThrowingStream<Heard, any Error>
}

/// The microphone and the recognition together.
@Observable
final class Ear: Listening {
  // MARK: - Properties

  private(set) var level: Float = 0

  @ObservationIgnored private let sound: SoundEngine
  @ObservationIgnored private var lastSound = ContinuousClock.now
  @ObservationIgnored private var running: Task<Void, Never>?

  /// The microphone counts as lost after this time without a single piece of sound.
  private static let patience = Duration.seconds(4)

  // MARK: - Initialization

  init(_ sound: SoundEngine) { self.sound = sound }

  // MARK: - Interface

  func listen(_ language: ConversationLanguage, hints: [String]) -> AsyncThrowingStream<Heard, any Error> {
    let (stream, continuation) = AsyncThrowingStream.makeStream(of: Heard.self)
    let previous = running
    previous?.cancel()
    let task = Task {
      await previous?.value

      do {
        try Task.checkCancellation()
        try await run(language, hints) { continuation.yield($0) }
        continuation.finish()
      } catch {
        continuation.finish(throwing: error)
      }
    }
    running = task
    continuation.onTermination = { _ in task.cancel() }

    return stream
  }

  // MARK: - Private

  private func run(
    _ language: ConversationLanguage, _ hints: [String], onHeard: @escaping @MainActor @Sendable (Heard) -> Void
  )
    async throws
  {
    guard await AVAudioApplication.requestRecordPermission() else { throw EarError.noMicrophone }

    // Mia may have been switched off while the phone was asking.
    try Task.checkCancellation()
    let sounds = try sound.listen()
    defer {
      sound.endListening()
      level = 0
    }
    let recognizer = try await Recognizer(language: language, hints: hints)
    lastSound = .now

    do {
      try await withTaskCancellationHandler {
        // The first part that ends takes the others with it.
        try await withThrowingTaskGroup(of: Void.self) { group in
          group.addTask { try await self.read(recognizer, onHeard) }
          group.addTask { try await self.feed(sounds, to: recognizer) }
          group.addTask { try await self.watch() }

          defer { group.cancelAll() }

          try await group.next()
        }
      } onCancel: {
        Task { await recognizer.cancel() }
      }
    } catch {
      await recognizer.cancel()

      if error as? EarError == .noSound { sound.close() }

      throw error
    }
  }

  private func read(_ recognizer: Recognizer, _ onHeard: @MainActor (Heard) -> Void) async throws {
    for try await heard in recognizer.results { onHeard(heard) }

    throw EarError.failed
  }

  private func feed(_ sounds: AsyncStream<Sound>, to recognizer: Recognizer) async throws {
    var converter: SoundConverter?

    for await sound in sounds {
      lastSound = .now
      level = AudioLevel.of(sound.samples)

      guard let buffer = SoundConverter.buffer(sound.samples, rate: sound.rate) else { continue }

      if converter == nil { converter = SoundConverter(from: buffer.format, to: recognizer.format) }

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
