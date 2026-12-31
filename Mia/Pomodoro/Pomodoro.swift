import Foundation

/// One cycle: four rounds of work with a break after each, the last one long. It goes from part to part by itself.
///
/// Only the start is kept, everything else follows from the time. So nothing gets lost while the app is closed.
nonisolated struct Pomodoro: Codable, Equatable, Sendable {
  enum Kind: Equatable, Sendable { case work, rest, longRest }

  struct Part: Equatable, Sendable {
    let kind: Kind
    let length: TimeInterval
  }

  /// What begins when a part is over.
  enum Event: Equatable, Sendable {
    case part(Int)
    case over(worked: Int)
  }

  // MARK: - Properties

  static let parts: [Part] = {
    let work = Part(kind: .work, length: 1_500)
    let rest = Part(kind: .rest, length: 300)

    return [work, rest, work, rest, work, rest, work, Part(kind: .longRest, length: 900)]
  }()

  /// What the user works on. May be empty.
  let text: String
  /// The calls of the phone, one for the end of each part.
  let calls: [UUID]
  /// Moves when there was a pause or a part was skipped.
  private(set) var start: Date
  private(set) var pause: Date?
  private(set) var skipped: Set<Int> = []

  // MARK: - Initialization

  init(text: String, start: Date) {
    self.text = text
    self.start = Self.whole(start)
    calls = Self.parts.map { _ in UUID() }
  }

  // MARK: - Interface

  /// `nil` when all is over.
  func index(at now: Date) -> Int? {
    let time = elapsed(at: now)

    return Self.parts.indices.first { time < Self.end(of: $0) }
  }

  /// When a part is over, if there is no pause any more.
  func end(of index: Int) -> Date { start.addingTimeInterval(Self.end(of: index)) }

  /// The rest of the running part.
  func left(at now: Date) -> TimeInterval {
    index(at: now).map { Self.end(of: $0) - elapsed(at: now) } ?? 0
  }

  /// How much of a part is over, from 0 to 1.
  func share(of index: Int, at now: Date) -> Double {
    let length = Self.parts[index].length

    return min(max((elapsed(at: now) - Self.end(of: index) + length) / length, 0), 1)
  }

  /// Rounds of work that were done to the end.
  func worked(at now: Date) -> Int {
    let time = elapsed(at: now)

    return Self.parts.indices.count { index in
      Self.parts[index].kind == .work && !skipped.contains(index) && Self.end(of: index) <= time
    }
  }

  func event(after index: Int) -> Event {
    index + 1 < Self.parts.count ? .part(index + 1) : .over(worked: worked(at: end(of: index)))
  }

  /// The number of a round, from 1. A break has the one of the work before it.
  static func round(_ index: Int) -> Int { parts[...index].count { $0.kind == .work } }

  mutating func hold(at now: Date) { pause = pause ?? now }

  mutating func goOn(at now: Date) {
    start = Self.whole(now.addingTimeInterval(-elapsed(at: now)))
    pause = nil
  }

  /// To the end of the running part. After a pause it goes on.
  mutating func skip(at now: Date) {
    guard let index = index(at: now) else { return }

    skipped.insert(index)
    start = Self.whole(now).addingTimeInterval(-Self.end(of: index))
    pause = nil
  }

  // MARK: - Private

  private func elapsed(at now: Date) -> TimeInterval { max(0, (pause ?? now).timeIntervalSince(start)) }

  private static func end(of index: Int) -> TimeInterval { parts[...index].reduce(0) { $0 + $1.length } }

  /// On a whole second, so that the figures move together with the dot on the dial.
  private static func whole(_ date: Date) -> Date {
    Date(timeIntervalSince1970: date.timeIntervalSince1970.rounded(.down))
  }
}
