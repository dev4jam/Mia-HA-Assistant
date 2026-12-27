import Foundation
import Testing

@testable import Mia

struct LocationTests {
  private final class Source: LocationSource {
    var isAllowed = true
    var answer: Coordinate?
    var searches = 0

    init(_ answer: Coordinate?) { self.answer = answer }

    func find() async -> Coordinate? {
      searches += 1
      await Task.yield()

      return answer
    }
  }

  private let first = Coordinate(latitude: -42.88, longitude: 147.33)
  private let second = Coordinate(latitude: -41.44, longitude: 147.14)

  @Test func measuresDistance() {
    #expect(first.distance(to: first) == 0)
    #expect(abs(first.distance(to: second) - 161) < 2)
    #expect(abs(Coordinate(latitude: 0, longitude: 179.5).distance(to: .init(latitude: 0, longitude: -179.5)) - 111) < 1)
  }

  @Test func remembersTheLastPlaceAfterARestart() async {
    let defaults = emptyDefaults()
    #expect(await LocationStore(source: Source(first), defaults: defaults).current() == first)

    let source = Source(nil)
    source.isAllowed = false
    #expect(await LocationStore(source: source, defaults: defaults).current() == first)
    #expect(source.searches == 0)
  }

  @Test func answersAtOnceAndLooksAgainOnlyWhenOld() async {
    var time = Date.now
    let source = Source(first)
    let store = LocationStore(source: source, defaults: emptyDefaults()) { time }
    _ = await store.current()
    source.answer = second
    #expect(await store.current() == first)
    #expect(source.searches == 1)

    time += 901
    #expect(await store.current() == first)
    await store.refresh()?.value
    #expect(store.last == second)
    #expect(source.searches == 2)
  }

  @Test func failedSearchKeepsTheOldPlace() async {
    var time = Date.now
    let source = Source(first)
    let store = LocationStore(source: source, defaults: emptyDefaults()) { time }
    _ = await store.current()
    time += 901
    source.answer = nil
    await store.refresh()?.value
    #expect(store.last == first)
  }

  @Test func callsShareOneSearch() async {
    let source = Source(first)
    let store = LocationStore(source: source, defaults: emptyDefaults())
    async let one = store.current()
    async let two = store.current()
    #expect(await [one, two] == [first, first])
    #expect(source.searches == 1)
  }

  @Test func withoutPermissionNothingIsKnown() async {
    let source = Source(first)
    source.isAllowed = false
    #expect(await LocationStore(source: source, defaults: emptyDefaults()).current() == nil)
    #expect(source.searches == 0)
  }
}
