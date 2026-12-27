import Foundation
import Testing

@testable import Mia

struct TempoTests {
  /// A tone with an overtone, a little like a voice.
  private let voice = (0..<48_000).map { index in
    let phase = 2 * Float.pi * 210 * Float(index) / 24_000

    return 0.3 * sin(phase) + 0.1 * sin(2 * phase)
  }

  private func faster(_ samples: [Float], rate: Double = 1.1, piece: Int = 48_000) -> [Float] {
    var tempo = Tempo(rate: rate)
    let pieces = stride(from: 0, to: samples.count, by: piece).map {
      Array(samples[$0..<min($0 + piece, samples.count)])
    }

    return pieces.reduce(into: []) { $0 += tempo.add($1) } + tempo.finish()
  }

  @Test(arguments: [1.1, Speaker.tempo])
  func isShorterAndNotHigher(rate: Double) {
    let result = faster(voice, rate: rate)
    #expect(abs(Double(voice.count) / Double(result.count) - rate) < 0.01)

    func waves(_ samples: [Float]) -> Double {
      Double(zip(samples, samples.dropFirst()).count { $0 < 0 && $1 >= 0 }) / Double(samples.count) * 24_000
    }

    #expect(abs(waves(result) - waves(voice)) < 2)
  }

  @Test(arguments: [1.1, Speaker.tempo])
  func hasNoHolesAndNoClicks(rate: Double) {
    let result = faster(voice, rate: rate)

    for start in stride(from: 0, to: result.count - 480, by: 480) {
      let loudness = (result[start..<start + 480].reduce(0) { $0 + $1 * $1 } / 480).squareRoot()
      #expect((0.19...0.26).contains(loudness))
    }

    let jump = zip(voice, voice.dropFirst()).map { abs($0 - $1) }.max() ?? 0
    #expect(zip(result, result.dropFirst()).allSatisfy { abs($0 - $1) < jump * 1.3 })
  }

  @Test(arguments: [1, 100, 1_920, 7_001])
  func theSizeOfThePiecesDoesNotMatter(piece: Int) { #expect(faster(voice, piece: piece) == faster(voice)) }

  @Test(arguments: [0, 1, 359, 600, 1_000])
  func shortSoundsAreKept(count: Int) {
    let samples = Array(voice.prefix(count))
    let result = faster(samples)
    #expect(result.count <= count && result.count >= count * 8 / 10)
    #expect(result.last == samples.last)
  }

  @Test func silenceStaysSilence() { #expect(faster([Float](repeating: 0, count: 5_000)).allSatisfy { $0 == 0 }) }
}
