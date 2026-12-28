import Foundation
import Testing

@testable import Mia

/// What every weather source has to do. A new source gets a line in `sources`, with sample answers of its server.
struct WeatherContractTests {
  private nonisolated static func answer(_ request: StubProtocol.Request) -> StubProtocol.Reply {
    if request.url.contains("IDT16710") { return .init(body: BureauSample.forecast) }

    if request.url.contains("IDT60920") { return .init(body: BureauSample.observations) }

    if request.url.hasSuffix("/api/states") { return .init(body: HomeWeatherSample.states) }

    if request.url.contains("get_forecasts") { return .init(body: HomeWeatherSample.forecast) }

    return .init(status: 404)
  }

  private nonisolated static let places = [
    "bom": WeatherPlace(id: "IDT16710/TAS_PT021", name: "Hobart", region: "Tasmania")
  ]

  private func context(_ source: WeatherSource, _ server: StubProtocol.Server) throws -> WeatherContext {
    let session = StubProtocol.session(for: server)
    let base = try #require(URL(string: "http://ha.local:8123"))

    return WeatherContext(
      session: session, place: Self.places[source.id],
      home: HomeConnection(base: base, request: HomeRequest(session: session, token: "t")),
      file: { try await session.data(from: $0).0 })
  }

  @Test(arguments: WeatherSource.all.map(\.id))
  func givesACompleteReport(id: String) async throws {
    let source = WeatherSource.source(id)
    let server = StubProtocol.Server { request, _ in Self.answer(request) }
    let report = try await source.makeProvider(context(source, server)).report()

    #expect(!report.place.isEmpty)
    #expect(report.now?.temperature != nil)
    #expect(report.days.count >= 2)
    #expect(report.days.map(\.start) == report.days.map(\.start).sorted())
    #expect(report.days.contains { $0.highest != nil && $0.lowest != nil && $0.summary != nil })
    #expect(report.days.allSatisfy { (-60...60).contains($0.highest ?? 0) })
  }

  @Test(arguments: WeatherSource.all.map(\.id))
  func throwsWhenTheServerIsDown(id: String) async throws {
    let source = WeatherSource.source(id)
    let server = StubProtocol.Server { _, _ in .init(error: URLError(.timedOut)) }
    let provider = try source.makeProvider(context(source, server))

    await #expect(throws: WeatherError.unreachable) { try await provider.report() }
  }

  @Test(arguments: WeatherSource.all.map(\.id))
  func throwsOnNonsense(id: String) async throws {
    let source = WeatherSource.source(id)
    let server = StubProtocol.Server { _, _ in .init(body: "nonsense") }
    let provider = try source.makeProvider(context(source, server))

    await #expect(throws: WeatherError.unreadable) { try await provider.report() }
  }

  @Test func sourcesAreDescribed() {
    #expect(Set(WeatherSource.all.map(\.id)).count == WeatherSource.all.count)
    #expect(WeatherSource.all.allSatisfy { !$0.title.isEmpty && !$0.credit.isEmpty })
    #expect(WeatherSource.source(nil).id == "bom")
    #expect(WeatherSource.source("gone").id == "bom")
  }
}

struct BureauOfMeteorologyTests {
  private let place = WeatherPlace(id: "IDT16710/TAS_PT021", name: "Hobart", region: "Tasmania")

  private func bureau(_ place: WeatherPlace?, _ answer: @escaping @Sendable (String) -> StubProtocol.Reply)
    -> BureauOfMeteorology
  {
    let server = StubProtocol.Server { request, _ in answer(request.url) }

    let session = StubProtocol.session(for: server)

    return BureauOfMeteorology(file: { try await session.data(from: $0).0 }, place: place)
  }

  @Test func readsTheForecastAndTheNearestStation() async throws {
    let report = try await bureau(place) {
      .init(body: $0.contains("60920") ? BureauSample.observations : BureauSample.forecast)
    }.report()

    #expect(report.place == "Hobart")
    #expect(report.now?.station == "Hobart (Ellerslie Road)")
    #expect(report.now?.temperature == 17.2)
    #expect(report.now?.humidity == 60)
    #expect(report.now?.rainSinceMorning == 0.2)
    #expect(report.days.count == 2)
    #expect(report.days[0].lowest == nil)
    #expect(report.days[1].highest == 22)
    #expect(report.days[1].rainChance == 70)
    #expect(report.days[1].rainAmount == "1 to 5 mm")
    #expect(report.days[1].summary == "Showers.")
    #expect(report.days[0].sky == .mostlyClear)
    #expect(report.days[1].sky == nil)
  }

  @Test func aForecastIsEnough() async throws {
    let report = try await bureau(place) {
      $0.contains("60920") ? .init(error: URLError(.timedOut)) : .init(body: BureauSample.forecast)
    }.report()

    #expect(report.now == nil)
    #expect(report.days.count == 2)
  }

  @Test func usesAnotherStationOfTheDistrict() throws {
    let stations = try BureauObservations(data: Data(BureauSample.observations.utf8))

    #expect(stations.best(for: "Kingston", district: "TAS_PW001")?.station == "Hobart (Ellerslie Road)")
    #expect(stations.best(for: "Hobart", district: "TAS_PW009") == nil)
  }

  @Test func listsPlacesOfAllStates() async throws {
    let places = try await bureau(nil) { _ in .init(body: BureauSample.forecast) }.places()

    #expect(places.count == 7)
    #expect(Set(places.map(\.id)).count == 7)
    #expect(places.contains(place))
  }

  @Test func addsCoordinatesFromTheTable() async throws {
    let places = try await bureau(nil) {
      $0.hasSuffix("IDM00013.dbf") ? .init(data: BureauSample.table) : .init(body: BureauSample.forecast)
    }.places()

    #expect(places.allSatisfy { $0.coordinate == Coordinate(latitude: -42.8897, longitude: 147.3278) })
  }

  @Test func brokenTableGivesNoCoordinates() {
    #expect(BureauPlaces.coordinates(BureauSample.table).count == 1)
    #expect(BureauPlaces.coordinates(Data()).isEmpty)
    #expect(BureauPlaces.coordinates(Data("nonsense that is longer than the header of a table".utf8)).isEmpty)

    for size in stride(from: 0, to: BureauSample.table.count, by: 7) {
      #expect(BureauPlaces.coordinates(BureauSample.table.prefix(size)).isEmpty)
    }
  }

  @Test func needsAPlace() async {
    await #expect(throws: WeatherError.noPlace) { try await self.bureau(nil) { _ in .init() }.report() }
    let strange = WeatherPlace(id: "x", name: "", region: "")
    await #expect(throws: WeatherError.noPlace) { try await self.bureau(strange) { _ in .init() }.report() }
  }
}

struct WeatherServiceTests {
  private nonisolated struct Fake: WeatherProvider {
    let count: Counter

    func report() async throws -> WeatherReport {
      if count.isDown { throw WeatherError.unreachable }

      count.add()

      return WeatherReport(place: "Here", now: .init(temperature: 20), days: [.init(start: .now)], hours: [])
    }
  }

  private nonisolated final class Counter: @unchecked Sendable {
    private let lock = NSLock()
    private var number = 0
    private var isBroken = false

    var value: Int { lock.withLock { number } }

    var isDown: Bool {
      get { lock.withLock { isBroken } }
      set { lock.withLock { isBroken = newValue } }
    }

    func add() { lock.withLock { number += 1 } }
  }

  private let count = Counter()
  private let place = WeatherPlace(id: "1", name: "Here", region: "")

  private var sources: [WeatherSource] {
    let count = count
    let place = place
    nonisolated struct Places: WeatherPlaces {
      let place: WeatherPlace
      func places() async throws -> [WeatherPlace] { [place] }
    }

    return [
      WeatherSource(
        id: "a", title: "A", credit: "", makePlaces: { _ in Places(place: place) },
        makeProvider: { _ in Fake(count: count) }),
      WeatherSource(id: "b", title: "B", credit: "", makePlaces: nil, makeProvider: { _ in Fake(count: count) }),
    ]
  }

  private func service(_ defaults: UserDefaults = emptyDefaults(), now: @escaping () -> Date = { .now })
    -> WeatherService
  {
    WeatherService(
      defaults: defaults, session: WebSession { .shared }, sources: sources, now: now, home: { nil })
  }

  @Test func asksForAPlaceFirst() async throws {
    let service = service()

    await #expect(throws: WeatherError.noPlace) { try await service.report() }
    #expect(try await WeatherTool(service: service).run([:]).contains("Settings"))
    #expect(count.value == 0)

    service.use(try #require(try await service.places().first))
    #expect(try await service.report().place == "Here")
  }

  @Test func remembersTheChoice() {
    let defaults = emptyDefaults()
    let first = service(defaults)
    first.use(place)
    first.use(sources[1])
    #expect(first.place == nil)

    let second = service(defaults)
    #expect(second.source.id == "b")
    second.use(sources[0])
    #expect(second.place == place)
  }

  @Test func asksAgainOnlyAfterAWhileOrAChange() async throws {
    var time = Date.now
    let service = service { time }
    service.use(place)
    _ = try await service.report()
    _ = try await service.report()
    #expect(count.value == 1)

    time += 901
    _ = try await service.report()
    #expect(count.value == 2)

    service.use(sources[1])
    _ = try await service.report()
    #expect(count.value == 3)
  }

  /// The main screen loads the weather, and Mia answers from that without asking the source.
  @Test func anAnswerDoesNotWaitForTheSource() async throws {
    var time = Date.now
    let service = service { time }
    service.use(place)
    _ = try await service.report()

    time += 7_100
    #expect(try await service.known().report.place == "Here")
    #expect(count.value == 1)

    time += 200
    let known = try await service.known()
    #expect(count.value == 2 && known.date == time)
  }

  @Test func everyRoundOfTheScreenLoadsSomethingNew() async throws {
    var time = Date.now
    let service = service { time }
    service.use(place)
    _ = try await service.report()
    // A report takes a while itself, so it is a little younger than the pace.
    time += WeatherService.pace / .seconds(1) - 10
    _ = try await service.report()
    #expect(count.value == 2)
  }

  @Test func theReportOutlivesANewStart() async throws {
    let defaults = emptyDefaults()
    let first = service(defaults)
    first.use(place)
    _ = try await first.report()

    #expect(try await service(defaults).known().report.place == "Here")
    #expect(count.value == 1)

    // Not the one of another place.
    first.use(WeatherPlace(id: "2", name: "There", region: ""))
    _ = try await service(defaults).known()
    #expect(count.value == 2)
  }

  /// This is how it was on 29.12.2026: the forecast of an hour before was thrown away, and nothing was said about rain.
  @Test func withoutTheSourceTheLastForecastIsUsedForADay() async throws {
    var time = Date.now
    let service = service { time }
    service.use(place)
    _ = try await service.report()
    count.isDown = true

    time += 3_600
    #expect(try await service.report().now != nil)

    time += 10_800
    let old = try await service.known()
    #expect(old.report.days.count == 1 && old.report.now == nil)
    #expect(time.timeIntervalSince(old.date) == 14_400)

    time += 86_400
    await #expect(throws: WeatherError.unreachable) { try await service.known() }
  }

  @Test func theModelLearnsTheAgeOfAnOldReport() {
    let report = WeatherReport(place: "Here", days: [], hours: [])

    #expect(!WeatherText.json(report, loaded: .now.addingTimeInterval(-3_600)).contains("loaded"))
    #expect(WeatherText.json(report, loaded: .now.addingTimeInterval(-14_400)).contains(#""loaded_hours_ago":4"#))
  }

  @Test func writesShortTextForTheModel() throws {
    let start = Date(timeIntervalSince1970: 1_798_322_400)  // Saturday 22:00 UTC
    let zone = try #require(TimeZone(identifier: "Asia/Tokyo"))
    let report = WeatherReport(
      place: "Here", now: .init(temperature: 20.5), days: [.init(start: start, highest: 25)], hours: [])

    #expect(
      WeatherText.json(report, timeZone: zone)
        == #"{"days":[{"highest":25,"time":"Sunday 27 Dec"}],"now":{"temperature":20.5},"place":"Here"}"#)
  }
}

/// The place that follows the phone.
struct WeatherLocationTests {
  private nonisolated final class Bureau: WeatherPlaces, WeatherProvider, @unchecked Sendable {
    var places: [WeatherPlace] = []
    var isDown = false
    var lists = 0

    func places() async throws -> [WeatherPlace] {
      lists += 1

      if isDown { throw WeatherError.unreachable }

      return places
    }

    func report() async throws -> WeatherReport {
      WeatherReport(place: "South", now: .init(temperature: 20, station: "Airport"), days: [], hours: [])
    }
  }

  private final class Phone {
    var here: Coordinate?

    init(_ here: Coordinate) { self.here = here }
  }

  private let bureau = Bureau()
  private let north = WeatherPlace(id: "n", name: "North", region: "", coordinate: .init(latitude: -20, longitude: 145))
  private let south = WeatherPlace(id: "s", name: "South", region: "", coordinate: .init(latitude: -40, longitude: 145))

  init() { bureau.places = [north, south] }

  private func service(
    _ defaults: UserDefaults = emptyDefaults(), locality: Locality? = nil,
    _ location: @escaping @MainActor () -> Coordinate?
  ) -> WeatherService {
    let bureau = bureau

    return WeatherService(
      defaults: defaults, session: WebSession { .shared },
      sources: [
        WeatherSource(id: "a", title: "A", credit: "", makePlaces: { _ in bureau }, makeProvider: { _ in bureau })
      ], location: { location() }, locality: { locality }, home: { nil })
  }

  @Test func findsTheNearestPlaceAndMovesWithThePhone() async throws {
    let phone = Phone(Coordinate(latitude: -39.5, longitude: 145))
    let service = service { phone.here }
    _ = try await service.report()
    #expect(service.place == south)

    phone.here = Coordinate(latitude: -39.51, longitude: 145)
    _ = try await service.report()
    #expect(bureau.lists == 1)

    phone.here = Coordinate(latitude: -20.5, longitude: 145)
    _ = try await service.report()
    #expect(service.place == north)
    #expect(bureau.lists == 2)
  }

  /// The owner lives in one suburb, and the weather named the neighbour that the bureau has a forecast for.
  @Test func theReportCarriesTheNameOfTheRealPlace() async throws {
    let here = Coordinate(latitude: -39.5, longitude: 145)
    let service = service(locality: Locality(name: "Sandy Bay", full: "Sandy Bay TAS, Australia")) { here }
    let report = try await service.report()
    #expect(service.place == south)
    #expect(report.place == "Sandy Bay" && report.now?.temperature == 20 && report.now?.station == nil)
    #expect(try await !WeatherTool(service: service).run([:]).contains("South"))

    // A place picked by hand may be anywhere, so it keeps its own name.
    service.use(south)
    #expect(try await service.report().place == "South")
  }

  @Test func withoutANameTheSourceNamesThePlace() async throws {
    let here = Coordinate(latitude: -39.5, longitude: 145)
    #expect(try await service { here }.report().place == "South")
  }

  @Test func aRestartDoesNotLoadTheListAgain() async throws {
    let defaults = emptyDefaults()
    let here = Coordinate(latitude: -39.5, longitude: 145)
    _ = try await service(defaults) { here }.report()
    let second = service(defaults) { here }
    #expect(second.followsLocation)
    _ = try await second.report()
    #expect(second.place == south)
    #expect(bureau.lists == 1)
  }

  @Test func pickingByHandStopsFollowing() async throws {
    let defaults = emptyDefaults()
    let here = Coordinate(latitude: -39.5, longitude: 145)
    let service = service(defaults) { here }
    #expect(service.followsLocation)

    service.use(north)
    _ = try await service.report()
    #expect(service.place == north)
    #expect(!self.service(defaults) { here }.followsLocation)

    service.followsLocation = true
    _ = try await service.report()
    #expect(service.place == south)
  }

  @Test func saysWhenNothingIsNear() async {
    let service = service { Coordinate(latitude: 40, longitude: 44) }

    await #expect(throws: WeatherError.tooFar) { try await service.report() }
    await #expect(throws: WeatherError.tooFar) { try await service.report() }
    #expect(service.place == nil)
    #expect(bureau.lists == 1)
  }

  @Test func keepsTheOldPlaceWithoutLocationOrList() async throws {
    let phone = Phone(Coordinate(latitude: -39.5, longitude: 145))
    let service = service { phone.here }
    _ = try await service.report()

    phone.here = nil
    _ = try await service.report()
    #expect(service.place == south)

    phone.here = Coordinate(latitude: -20.5, longitude: 145)
    bureau.isDown = true
    _ = try await service.report()
    #expect(service.place == south)
  }

  @Test func needsAPlaceWhenNothingIsKnown() async {
    let service = service { nil }
    await #expect(throws: WeatherError.noPlace) { try await service.report() }
  }
}

nonisolated enum BureauSample {
  /// A table with one row, in the layout of the real one.
  static let table: Data = {
    func little(_ value: Int, _ size: Int) -> [UInt8] { (0..<size).map { UInt8(value >> ($0 * 8) & 0xFF) } }

    let columns = [("OFFICE", 4), ("AAC", 12), ("LON", 19), ("LAT", 19)]
    var bytes = little(3, 4) + little(1, 4) + little(32 + columns.count * 32 + 1, 2) + little(55, 2)
    bytes += [UInt8](repeating: 0, count: 20)

    for (name, size) in columns {
      let title = Array(name.utf8)
      bytes += title + [UInt8](repeating: 0, count: 16 - title.count) + [UInt8(size)]
      bytes += [UInt8](repeating: 0, count: 15)
    }

    return Data(bytes + [0x0D] + Array(" TASRTAS_PT021     1.47327800000e+02 -4.28897000000e+01".utf8))
  }()

  static let forecast = """
    <?xml version="1.0" encoding="UTF-8"?>
    <product version="1.7"><forecast>
    <area aac="TAS_FA001" description="Tasmania" type="region"/>
    <area aac="TAS_PT021" description="Hobart" type="location" parent-aac="TAS_PW001">
    <forecast-period index="0" start-time-utc="2026-12-27T05:00:00Z">
    <element type="forecast_icon_code">3</element><text type="precis">Mostly clear.</text>
    <text type="probability_of_precipitation">5%</text></forecast-period>
    <forecast-period index="1" start-time-utc="2026-12-27T13:00:00Z">
    <element type="precipitation_range">1 to 5 mm</element>
    <element type="air_temperature_minimum" units="Celsius">12</element>
    <element type="air_temperature_maximum" units="Celsius">22</element>
    <text type="precis">Showers.</text>
    <text type="probability_of_precipitation">70%</text></forecast-period>
    </area></forecast></product>
    """

  static let observations = """
    <?xml version="1.0"?>
    <product version="v1.7.1"><observations>
    <station forecast-district-id="TAS_PW001" description="Broken" stn-name="BROKEN">
    <period index="0" time-utc="2026-12-27T07:20:00+00:00"><level type="surface"/></period></station>
    <station forecast-district-id="TAS_PW001" description="Hobart (Ellerslie Road)" stn-name="HOBART">
    <period index="0" time-utc="2026-12-27T07:20:00+00:00"><level index="0" type="surface">
    <element units="Celsius" type="apparent_temp">16.0</element>
    <element units="Celsius" type="air_temperature">17.2</element>
    <element units="%" type="rel-humidity">60</element>
    <element units="km/h" type="wind_spd_kmh">19</element>
    <element units="mm" type="rainfall">0.2</element></level></period></station>
    </observations></product>
    """
}

nonisolated enum HomeWeatherSample {
  static let states = """
    [{"entity_id":"light.a","state":"on"},{"entity_id":"weather.old","state":"unavailable"},
    {"entity_id":"weather.home","state":"sunny","attributes":{"temperature":77,"temperature_unit":"°F","humidity":50}}]
    """

  static let forecast = """
    {"service_response":{"weather.home":{"forecast":[
    {"datetime":"2026-12-27T01:00:00+00:00","condition":"sunny","temperature":77,"templow":59,"precipitation":0.0},
    {"datetime":"2026-12-28T01:00:00+00:00","condition":"rainy","temperature":86,"templow":68}]}}}
    """
}

struct WeatherSkyTests {
  /// Everything on the bureau's own list of icons.
  @Test func everyIconOfTheBureauHasAPicture() {
    let codes = [1, 2, 3, 4, 6, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19]
    #expect(codes.allSatisfy { WeatherSky(bureauIcon: $0, summary: nil) != nil })
    #expect(WeatherSky(bureauIcon: 5, summary: nil) == nil)
  }

  @Test func everyConditionOfHomeAssistantHasAPicture() {
    let conditions = [
      "clear-night", "cloudy", "fog", "hail", "lightning", "lightning-rainy", "partlycloudy", "pouring", "rainy",
      "snowy", "snowy-rainy", "sunny", "windy", "windy-variant",
    ]
    #expect(conditions.allSatisfy { WeatherSky(homeAssistant: $0) != nil })
    #expect(WeatherSky(homeAssistant: "exceptional") == nil)
  }

  @Test func wordsTellMostlySunnyFromPartlyCloudy() {
    #expect(WeatherSky(bureauIcon: 3, summary: "Mostly sunny.") == .mostlyClear)
    #expect(WeatherSky(bureauIcon: 3, summary: "Partly cloudy.") == .partlyCloudy)
  }

  @Test func thereIsNoSunAtNight() {
    for sky in WeatherSky.allCases {
      #expect(!["☀️", "🌤️", "⛅️", "🌦️"].contains(sky.emoji(isNight: true)))
      #expect(sky.emoji(isNight: false).count == 1)
    }
  }

  @Test func whatIsMeasuredNowComesBeforeTheForecast() {
    let day = WeatherReport.Period(start: .now, summary: "Sunny.", sky: .clear)
    var report = WeatherReport(place: "Hobart", now: nil, days: [day], hours: [])
    #expect(report.sky == .clear && report.summary == "Sunny.")
    report.now = WeatherReport.Now(summary: "fog", sky: .fog)
    #expect(report.sky == .fog && report.summary == "fog")
  }
}
