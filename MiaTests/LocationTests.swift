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

  private final class Names: LocalityNames {
    var isDown = false
    var questions: [Coordinate] = []

    func name(at place: Coordinate) async -> Locality? {
      questions.append(place)

      return isDown ? nil : Locality(name: "Suburb \(questions.count)", full: "")
    }
  }

  private let first = Coordinate(latitude: -42.88, longitude: 147.33)
  private let second = Coordinate(latitude: -41.44, longitude: 147.14)

  @Test func measuresDistance() {
    #expect(first.distance(to: first) == 0)
    #expect(abs(first.distance(to: second) - 161) < 2)
    #expect(
      abs(Coordinate(latitude: 0, longitude: 179.5).distance(to: .init(latitude: 0, longitude: -179.5)) - 111) < 1)
  }

  @Test func remembersTheLastPlaceAfterARestart() async {
    let defaults = emptyDefaults()
    #expect(await LocationStore(source: Source(first), names: Names(), defaults: defaults).current() == first)

    let source = Source(nil)
    source.isAllowed = false
    #expect(await LocationStore(source: source, names: Names(), defaults: defaults).current() == first)
    #expect(source.searches == 0)
  }

  @Test func answersAtOnceAndLooksAgainOnlyWhenOld() async {
    var time = Date.now
    let source = Source(first)
    let store = LocationStore(source: source, names: Names(), defaults: emptyDefaults()) { time }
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

  @Test func namesTheSuburbOnceAndAgainAfterAMove() async {
    var time = Date.now
    let defaults = emptyDefaults()
    let source = Source(first)
    let names = Names()
    let store = LocationStore(source: source, names: names, defaults: defaults) { time }
    #expect(store.locality == nil)
    _ = await store.current()
    #expect(store.locality?.name == "Suburb 1")

    // A few steps further.
    time += 901
    source.answer = Coordinate(latitude: -42.881, longitude: 147.33)
    await store.refresh()?.value
    #expect(names.questions.count == 1)

    let again = LocationStore(source: source, names: names, defaults: defaults) { time }
    #expect(again.locality?.name == "Suburb 1")

    // The next suburb: the old name serves until the new one is there.
    time += 901
    source.answer = Coordinate(latitude: -42.89, longitude: 147.33)
    names.isDown = true
    await store.refresh()?.value
    #expect(store.locality?.name == "Suburb 1")
    names.isDown = false
    await store.refresh()?.value
    #expect(store.locality?.name == "Suburb 3")

    // Another town without a network has no name.
    time += 901
    source.answer = second
    names.isDown = true
    await store.refresh()?.value
    #expect(store.last == second && store.locality == nil)
  }

  @Test func appleGetsOnlyARoughPosition() {
    let exact = Coordinate(latitude: -42.881234, longitude: 147.336789)
    #expect(exact.rounded == Coordinate(latitude: -42.881, longitude: 147.337))
  }

  @Test func failedSearchKeepsTheOldPlace() async {
    var time = Date.now
    let source = Source(first)
    let store = LocationStore(source: source, names: Names(), defaults: emptyDefaults()) { time }
    _ = await store.current()
    time += 901
    source.answer = nil
    await store.refresh()?.value
    #expect(store.last == first)
  }

  @Test func callsShareOneSearch() async {
    let source = Source(first)
    let store = LocationStore(source: source, names: Names(), defaults: emptyDefaults())
    async let one = store.current()
    async let two = store.current()
    #expect(await [one, two] == [first, first])
    #expect(source.searches == 1)
  }

  @Test func withoutPermissionNothingIsKnown() async {
    let source = Source(first)
    source.isAllowed = false
    #expect(await LocationStore(source: source, names: Names(), defaults: emptyDefaults()).current() == nil)
    #expect(source.searches == 0)
  }
}
