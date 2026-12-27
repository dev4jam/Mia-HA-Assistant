import Accelerate

/// Makes speech faster without making it higher. Takes the sound in pieces, as it is generated.
///
/// Every step goes a little further in the original than in the result. The next stretch is taken where its waves fit
/// best to what would have followed, and the two are faded into each other (WSOLA).
nonisolated struct Tempo {
  /// 15 ms at 24 kHz.
  private static let step = 360
  /// How far a better fit is looked for, 10 ms to both sides. Covers one wave of the lowest voice.
  private static let reach = 240

  private let rate: Double
  private let rise: [Float]
  /// The original from `start` on. What is not needed any more is dropped.
  private var input: [Float] = []
  private var start = 0
  /// Where the original goes on after the last stretch.
  private var next = 0
  private var count = 0

  init(rate: Double) {
    self.rate = rate
    rise = (0..<Self.step).map { 0.5 - 0.5 * cos(.pi * (Float($0) + 0.5) / Float(Self.step)) }
  }

  mutating func add(_ samples: [Float]) -> [Float] {
    input += samples
    var output: [Float] = []

    while true {
      let place = Int((Double(count) * Double(Self.step) * rate).rounded())
      let end = max(place + Self.reach, next) + Self.step

      guard start + input.count >= end else { break }

      output += count == 0 ? Array(input[..<Self.step]) : blend(around: place)

      if count == 0 { next = Self.step }

      count += 1
      drop()
    }

    return output
  }

  /// The rest, unchanged.
  mutating func finish() -> [Float] {
    defer { self = Tempo(rate: rate) }

    return Array(input.dropFirst(next - start))
  }

  // MARK: - Private

  private mutating func blend(around place: Int) -> [Float] {
    let old = Array(input[(next - start)..<(next - start + Self.step)])
    let best = bestFit(to: old, around: place)
    let new = input[(best - start)..<(best - start + Self.step)]
    next = best + Self.step

    return zip(zip(old, new), rise).map { $0.0 + ($0.1 - $0.0) * $1 }
  }

  private func bestFit(to old: [Float], around place: Int) -> Int {
    let length = vDSP_Length(Self.step)

    return input.withUnsafeBufferPointer { input in
      guard let base = input.baseAddress else { return place }

      var best = place
      var highest = -Float.infinity

      for candidate in max(start, place - Self.reach)...(place + Self.reach) {
        let samples = base + (candidate - start)
        var product: Float = 0
        var energy: Float = 0
        vDSP_dotpr(old, 1, samples, 1, &product, length)
        vDSP_svesq(samples, 1, &energy, length)
        let fit = product / (energy + 1e-6).squareRoot()

        if fit > highest { (highest, best) = (fit, candidate) }
      }

      return best
    }
  }

  private mutating func drop() {
    let place = Int((Double(count) * Double(Self.step) * rate).rounded())
    let unused = min(next, place - Self.reach) - start

    guard unused > 0 else { return }

    input.removeFirst(min(unused, input.count))
    start += unused
  }
}
