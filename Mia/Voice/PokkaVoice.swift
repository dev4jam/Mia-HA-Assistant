import Dispatch
import Foundation
import MiaVoiceC
import Synchronization

/// The loaded Pokka model. Its calls block for a while, so they run on a queue of their own.
actor PokkaVoice {
  nonisolated struct Stats: Equatable, Sendable {
    /// Seconds until the first sound was ready.
    let first: Double
    let total: Double
    /// Seconds of speech.
    let audio: Double
    /// Phrases that were generated again because of extra speech.
    let repeats: Int
  }

  /// Tells the running generation to stop. Can be used from any thread.
  nonisolated final class StopSignal: Sendable {
    private let isRaised = Atomic(false)

    func raise() { isRaised.store(true, ordering: .relaxed) }

    var isOn: Bool { isRaised.load(ordering: .relaxed) }
  }

  private nonisolated final class Receiver {
    let stop: StopSignal
    let onAudio: @Sendable ([Float]) -> Void

    init(stop: StopSignal, onAudio: @escaping @Sendable ([Float]) -> Void) {
      self.stop = stop
      self.onAudio = onAudio
    }
  }

  nonisolated static let sampleRate = 24_000.0
  private static let preset = "ru-f"

  private let queue = DispatchSerialQueue(label: "voice", qos: .userInitiated)
  private let handle: Handle

  nonisolated var unownedExecutor: UnownedSerialExecutor { queue.asUnownedSerialExecutor() }

  /// Owns the C object and closes it when the last reference goes away.
  private nonisolated final class Handle: @unchecked Sendable {
    var pointer: OpaquePointer?

    deinit { mia_voice_close(pointer) }
  }

  init() { handle = Handle() }

  /// Loads the model. Takes a while. The graphics chip is a little faster, but a program in the background may not use it.
  func open(_ directory: URL, usesGraphics: Bool = false) throws(VoiceError) {
    guard handle.pointer == nil else { return }

    handle.pointer = mia_voice_open(directory.path(percentEncoded: false), usesGraphics)

    if handle.pointer == nil { throw .cannotLoad }
  }

  var usesGraphics: Bool { mia_voice_uses_graphics(handle.pointer) }

  /// Calls `onAudio` with 24 kHz mono samples as soon as they are ready.
  @discardableResult
  func speak(
    _ text: String, language: ConversationLanguage, seed: UInt64 = 0, stop: StopSignal = StopSignal(),
    onAudio: @escaping @Sendable ([Float]) -> Void
  ) throws(VoiceError) -> Stats {
    guard let pointer = handle.pointer else { throw .cannotLoad }

    let receiver = Receiver(stop: stop, onAudio: onAudio)
    var stats = MiaVoiceStats()
    let isDone = withExtendedLifetime(receiver) {
      mia_voice_speak(
        pointer, text, language.code, Self.preset, seed, Unmanaged.passUnretained(receiver).toOpaque(),
        { context, samples, count in
          guard let context else { return false }

          let receiver = Unmanaged<Receiver>.fromOpaque(context).takeUnretainedValue()

          guard !receiver.stop.isOn else { return false }

          receiver.onAudio(Array(UnsafeBufferPointer(start: samples, count: count)))

          return !receiver.stop.isOn
        }, &stats)
    }

    guard isDone else { throw .cannotLoad }

    return Stats(first: stats.first, total: stats.total, audio: stats.audio, repeats: Int(stats.repeats))
  }
}

nonisolated extension ConversationLanguage {
  /// Two-letter code for the voice.
  var code: String {
    switch self {
    case .russian: "ru"
    case .english: "en"
    }
  }

  /// Locale for recognition and for the system voice.
  var locale: Locale {
    switch self {
    case .russian: Locale(identifier: "ru_RU")
    case .english: Locale(identifier: "en_US")
    }
  }
}
