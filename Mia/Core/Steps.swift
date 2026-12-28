import Foundation

/// Where the time of one answer went, such as "token 0.0". Never what was said.
final class Steps {
  @TaskLocal static var current: Steps?

  private(set) var list: [String] = []

  /// The step is noted also when it fails, with a "!".
  static func measure<Value>(_ name: String, _ work: () async throws -> Value) async rethrows -> Value {
    let start = ContinuousClock.now

    do {
      let value = try await work()
      current?.note(name, start)

      return value
    } catch {
      current?.note(name + "!", start)

      throw error
    }
  }

  static func mark(_ text: String) { current?.list.append(text) }

  private func note(_ name: String, _ start: ContinuousClock.Instant) {
    let seconds = start.duration(to: .now) / .seconds(1)
    list.append(name + " " + seconds.formatted(.number.precision(.fractionLength(1)).locale(Locale(identifier: "en"))))
  }
}
