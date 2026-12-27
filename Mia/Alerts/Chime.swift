import Foundation

/// The sound before Mia says that a time is over: three soft bells going up. Made here, so the app carries no recording.
nonisolated enum Chime {
  static func samples(rate: Double = PokkaVoice.sampleRate) -> [Float] {
    let notes = [659.25, 783.99, 987.77]
    let step = 0.18
    let count = Int((step * Double(notes.count - 1) + 0.9) * rate)

    return (0..<count).map { index in
      let time = Double(index) / rate
      let sum = notes.enumerated().reduce(0.0) { sum, note in
        let age = time - Double(note.offset) * step

        guard age >= 0 else { return sum }

        // A short rise keeps the start free of a click. The second tone makes it a bell and not a whistle.
        let shape = min(age / 0.005, 1) * exp(-age * 5)
        let phase = 2 * Double.pi * note.element * age

        return sum + shape * (sin(phase) + 0.35 * sin(phase * 2.76) * exp(-age * 8))
      }

      return Float(sum * 0.3)
    }
  }
}
