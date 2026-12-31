import Foundation

/// The sounds of the app. Made here, so it carries no recordings.
nonisolated enum Chime {
  /// "I am listening": two short, soft notes going up.
  static func cue(rate: Double = PokkaVoice.sampleRate) -> [Float] {
    let notes = [(tone: 523.25, start: 0.0), (tone: 783.99, start: 0.085)]
    let length = 0.44

    return (0..<Int(length * rate)).map { index in
      let time = Double(index) / rate
      let sum = notes.reduce(0.0) { $0 + softNote($1.tone, time - $1.start) }

      // The end fades out, so that nothing is cut off.
      return Float(sum * 0.34 * min((length - time) / 0.12, 1))
    }
  }

  /// Nearly a pure tone. Overtones between the notes are what makes a sound ring like metal.
  private static func softNote(_ tone: Double, _ age: Double) -> Double {
    guard age > 0 else { return 0 }

    let rise = age < 0.02 ? 0.5 - 0.5 * cos(.pi * age / 0.02) : 1
    let phase = 2 * Double.pi * tone * age

    return rise * exp(-age * 9) * (sin(phase) + 0.1 * exp(-age * 20) * sin(2 * phase))
  }

  /// Before Mia says that a time is over: three soft bells going up.
  static func samples(rate: Double = PokkaVoice.sampleRate) -> [Float] { bells([659.25, 783.99, 987.77], rate) }

  /// Two bells going down for a break, two going up for work, so it is clear without the words. All three at the end.
  static func signal(_ event: Pomodoro.Event, rate: Double = PokkaVoice.sampleRate) -> [Float] {
    guard case .part(let index) = event else { return samples(rate: rate) }

    return bells(Pomodoro.parts[index].kind == .work ? [587.33, 880] : [880, 587.33], rate)
  }

  private static func bells(_ notes: [Double], _ rate: Double) -> [Float] {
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
