import Foundation
import SwiftUI
import Testing

@testable import Mia

struct DaylightTests {
  /// Published times of sunrise and sunset, in UTC.
  @Test(arguments: [
    (-42.8806, 147.325, "2026-12-26T18:31:31Z", "2026-12-27T09:51:32Z"),
    (51.5074, -0.1278, "2026-06-21T03:43:04Z", "2026-06-21T20:21:36Z"),
  ])
  func matchesPublishedTimes(latitude: Double, longitude: Double, sunrise: String, sunset: String) throws {
    let place = Coordinate(latitude: latitude, longitude: longitude)
    let sunrise = try Date(sunrise, strategy: .iso8601)
    let sunset = try Date(sunset, strategy: .iso8601)

    #expect(!Daylight.isDay(sunrise.addingTimeInterval(-180), at: place))
    #expect(Daylight.isDay(sunrise.addingTimeInterval(180), at: place))
    #expect(Daylight.isDay(sunset.addingTimeInterval(-180), at: place))
    #expect(!Daylight.isDay(sunset.addingTimeInterval(180), at: place))
  }

  @Test func theFarNorthHasDaysWithoutNight() throws {
    let place = Coordinate(latitude: 69.65, longitude: 18.96)
    let june = try Date("2026-06-21T00:00:00Z", strategy: .iso8601)
    let december = try Date("2026-12-21T00:00:00Z", strategy: .iso8601)

    for hour in 0..<24 {
      #expect(Daylight.isDay(june.addingTimeInterval(Double(hour) * 3_600), at: place))
      #expect(!Daylight.isDay(december.addingTimeInterval(Double(hour) * 3_600), at: place))
    }
  }

  private func model(_ place: Coordinate?) -> AppModel {
    let model = AppModel(
      store: MemoryStore(), defaults: emptyDefaults(), persona: Persona(folder: .temporaryDirectory),
      container: Database.open(isStored: false), sorter: StubSorter(), gate: OpenGate())

    if let place { model.weather.use(WeatherPlace(id: "x", name: "Hobart", region: "Tasmania", coordinate: place)) }

    return model
  }

  @Test func theThemeFollowsTheSunUnlessSwitchedOff() throws {
    let model = model(Coordinate(latitude: -42.8806, longitude: 147.325))
    let noon = try Date("2026-12-27T02:00:00Z", strategy: .iso8601)
    let midnight = try Date("2026-12-27T14:00:00Z", strategy: .iso8601)

    #expect(model.theme(at: noon) == .light && model.theme(at: midnight) == .dark)
    #expect(!model.isNight(noon) && model.isNight(midnight))

    model.settings.followsDaylight = false
    #expect(model.theme(at: noon) == nil && model.theme(at: midnight) == nil)
  }

  @Test(arguments: [(5, true), (6, false), (19, false), (20, true), (0, true)])
  func withoutAPlaceItGoesByTheClock(hour: Int, isNight: Bool) throws {
    let model = model(nil)
    let date = try #require(Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 27, hour: hour)))

    #expect(model.theme(at: date) == nil)
    #expect(model.isNight(date) == isNight)
  }
}
