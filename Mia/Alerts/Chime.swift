import Foundation

/// The sounds of the app. Made here, so it carries no recordings.
nonisolated enum Chime {
  /// "I am listening": one low, round tone. Without the edge of a bell it does not cover what is being said.
  static func cue(rate: Double = PokkaVoice.sampleRate) -> [Float] {
    let length = 0.42

    return (0..<Int(length * rate)).map { index in
      let time = Double(index) / rate
      let phase = 2 * Double.pi * 587.33 * time
      let shape = min(time / 0.018, 1) * exp(-time * 9) * min((length - time) / 0.05, 1)

      return Float(shape * (sin(phase) + 0.25 * sin(phase * 1.5) + 0.12 * sin(phase * 2)) * 0.42)
    }
  }

  /// Before Mia says that a time is over: three soft bells going up.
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
