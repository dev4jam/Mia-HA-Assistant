import Foundation

/// Writes down what was said to Mia.
protocol Writing: AnyObject {
  var isReady: Bool { get }
  /// `nil` when it does not work.
  func text(of samples: [Float]) async -> String?
}

/// The downloaded GigaAM. Without the download Apple's recognition does the writing as well.
final class Writer: Writing {
  private let folder: () -> URL?
  private var model: GigaModel?
  private var loading: Task<Void, Never>?

  var isReady: Bool { model != nil }

  /// `folder` is `nil` when the model is not on the phone.
  init(folder: @escaping () -> URL?) { self.folder = folder }

  /// Loads the model. The first time after the download takes about 15 seconds.
  func prepare() async {
    if let loading { return await loading.value }

    guard model == nil, let folder = folder() else { return }

    let task = Task { model = try? await GigaModel(folder: folder) }
    loading = task
    await task.value
    loading = nil
  }

  func unload() async {
    await loading?.value
    model = nil
  }

  func text(of samples: [Float]) async -> String? { try? await model?.text(of: samples) }
}

/// The latest minute of sound at 16 kHz. Stays in memory.
nonisolated struct RecentSound: Sendable {
  private static let limit = Int(60 * LogMel.rate)

  private var samples: [Float] = []
  private var dropped = 0
  private var session = 0

  /// Forgets everything. The number belongs to the listening that begins now.
  mutating func begin() -> Int {
    samples = []
    dropped = 0
    session += 1

    return session
  }

  /// The last piece of a listening that is over must not get into the next one.
  mutating func add(_ piece: [Float], of session: Int) {
    guard session == self.session else { return }

    samples += piece

    // Not every time, because everything behind moves up.
    if samples.count > Self.limit * 3 / 2 {
      let extra = samples.count - Self.limit
      samples.removeFirst(extra)
      dropped += extra
    }
  }

  /// In seconds since the first piece, also when that is forgotten.
  var end: Double { Double(dropped + samples.count) / LogMel.rate }

  /// `start` is in seconds since the first piece.
  func since(_ start: Double) -> [Float] {
    Array(samples.dropFirst(max(0, Int(max(0, start) * LogMel.rate) - dropped)))
  }
}

/// One phrase while it is being said. The model reads 30 seconds at most, so what is longer is put together.
final class PhraseWriter {
  /// A phrase that begins now is not older. The recognition may put a call into one piece with a minute of murmurs, and
  /// where the memory does not reach, all of it was read again each time.
  private static let reach = 10.0

  private let writer: Writing
  private let sound: (Double) -> [Float]
  private var start: Double
  private var settled: [String] = []

  /// `end`: how many seconds of sound there are at this moment.
  init(_ writer: Writing, from start: Double, end: Double, sound: @escaping (Double) -> [Float]) {
    self.writer = writer
    self.start = max(start, end - Self.reach)
    self.sound = sound
  }

  /// Everything said until now, `nil` when the model does not work.
  func text() async -> String? {
    var samples = sound(start)

    while let cut = Self.cut(samples) {
      guard let text = await writer.text(of: Array(samples[..<cut])) else { return nil }

      settled.append(text)
      start += Double(cut) / LogMel.rate
      samples = Array(samples[cut...])
    }

    guard let text = await writer.text(of: samples) else { return nil }

    return (settled + [text]).filter { !$0.isEmpty }.joined(separator: " ")
  }

  /// The quietest quarter of a second between the 12th and the 25th, so that no word is cut in two.
  nonisolated static func cut(_ samples: [Float]) -> Int? {
    let second = Int(LogMel.rate)

    guard samples.count > 26 * second else { return nil }

    let window = second / 4
    let quietest = stride(from: 12 * second, to: 25 * second, by: window)
      .min { loudness(samples[$0..<$0 + window]) < loudness(samples[$1..<$1 + window]) }

    return quietest.map { $0 + window / 2 }
  }

  private nonisolated static func loudness(_ samples: ArraySlice<Float>) -> Float {
    samples.reduce(0) { $0 + $1 * $1 }
  }
}
