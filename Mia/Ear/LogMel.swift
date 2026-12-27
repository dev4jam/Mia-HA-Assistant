import Accelerate

/// The picture of the sound that GigaAM reads: 64 mel bands every 10 ms, from 16 kHz mono.
nonisolated struct LogMel: Sendable {
  static let rate = 16_000.0
  static let bands = 64
  static let hop = 160
  private static let size = 320
  private static let bins = size / 2 + 1

  private let window: [Float]
  /// `bins` × `bands`.
  private let bank: [Float]

  init() {
    window = (0..<Self.size).map { Float(0.5 - 0.5 * cos(2 * Double.pi * Double($0) / Double(Self.size))) }
    let mel = { (frequency: Double) in 2_595 * log10(1 + frequency / 700) }
    let top = mel(Self.rate / 2)
    let edges = (0..<Self.bands + 2).map { 700 * (pow(10, top * Double($0) / Double(Self.bands + 1) / 2_595) - 1) }
    bank = (0..<Self.bins).flatMap { bin in
      let frequency = Double(bin) * Self.rate / Double(Self.size)

      return (0..<Self.bands).map { band in
        let up = (frequency - edges[band]) / (edges[band + 1] - edges[band])
        let down = (edges[band + 2] - frequency) / (edges[band + 2] - edges[band + 1])

        return Float(max(0, min(up, down)))
      }
    }
  }

  static func frames(of count: Int) -> Int { count < size ? 0 : (count - size) / hop + 1 }

  /// One row of `bands` values for every frame.
  func rows(of samples: [Float]) -> [Float] {
    let count = Self.frames(of: samples.count)

    guard count > 0,
      let transform = try? vDSP.DiscreteFourierTransform(
        count: Self.size, direction: .forward, transformType: .complexComplex, ofType: Float.self)
    else { return [] }

    let still = [Float](repeating: 0, count: Self.size)
    var power: [Float] = []
    power.reserveCapacity(count * Self.bins)

    for frame in 0..<count {
      let start = frame * Self.hop
      let piece = vDSP.multiply(samples[start..<start + Self.size], window)
      let (real, imaginary) = transform.transform(real: piece, imaginary: still)
      power += vDSP.add(
        vDSP.multiply(real[0..<Self.bins], real[0..<Self.bins]),
        vDSP.multiply(imaginary[0..<Self.bins], imaginary[0..<Self.bins]))
    }

    var rows = [Float](repeating: 0, count: count * Self.bands)
    vDSP_mmul(
      power, 1, bank, 1, &rows, 1, vDSP_Length(count), vDSP_Length(Self.bands), vDSP_Length(Self.bins))

    return vForce.log(vDSP.clip(rows, to: 1e-9...1e9))
  }
}
