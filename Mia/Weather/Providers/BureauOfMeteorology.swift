import Foundation

nonisolated extension WeatherSource {
  static let bureauOfMeteorology = WeatherSource(
    id: "bom", title: Strings.Weather.bureau, credit: Strings.Weather.bureauCredit,
    makePlaces: { BureauOfMeteorology(file: $0.file, place: $0.place) },
    makeProvider: { BureauOfMeteorology(file: $0.file, place: $0.place) })
}

/// Reads the public files of the Australian weather bureau: http://www.bom.gov.au/catalogue/anon-ftp.shtml
/// One file per state is requested, so the bureau does not learn the place.
nonisolated struct BureauOfMeteorology: WeatherProvider, WeatherPlaces {
  struct State: Equatable, Sendable {
    let name: String
    let forecast: String
    let observations: String
  }

  static let states = [
    State(name: "New South Wales, ACT", forecast: "IDN11060", observations: "IDN60920"),
    State(name: "Victoria", forecast: "IDV10753", observations: "IDV60920"),
    State(name: "Queensland", forecast: "IDQ11295", observations: "IDQ60920"),
    State(name: "South Australia", forecast: "IDS10034", observations: "IDS60920"),
    State(name: "Western Australia", forecast: "IDW14199", observations: "IDW60920"),
    State(name: "Tasmania", forecast: "IDT16710", observations: "IDT60920"),
    State(name: "Northern Territory", forecast: "IDD10207", observations: "IDD60920"),
  ]

  let file: @Sendable (URL) async throws -> Data
  let place: WeatherPlace?

  // MARK: - Interface

  func places() async throws -> [WeatherPlace] {
    // The list is still useful without the coordinates.
    async let table = try? load("home/adfd/spatial/IDM00013.dbf")
    let places = try await listed()
    let coordinates = await table.map(BureauPlaces.coordinates) ?? [:]

    return places.map { place in
      var place = place
      place.coordinate = coordinates[String(place.id.drop { $0 != "/" }.dropFirst())]

      return place
    }
  }

  private func listed() async throws -> [WeatherPlace] {
    try await withThrowingTaskGroup(of: [WeatherPlace].self) { group in
      for state in Self.states {
        group.addTask {
          try BureauForecast(data: await loadProduct(state.forecast)).places.map {
            WeatherPlace(id: "\(state.forecast)/\($0.id)", name: $0.name, region: state.name)
          }
        }
      }

      return try await group.reduce(into: []) { $0 += $1 }.sorted { ($0.name, $0.region) < ($1.name, $1.region) }
    }
  }

  func report() async throws -> WeatherReport {
    guard let place else { throw WeatherError.noPlace }

    let parts = place.id.split(separator: "/").map(String.init)

    guard parts.count == 2, let state = Self.states.first(where: { $0.forecast == parts[0] }) else {
      throw WeatherError.noPlace
    }

    // The forecast is still useful when the measurements do not come.
    async let measured = try? loadProduct(state.observations)
    let forecast = try BureauForecast(data: await loadProduct(state.forecast))

    guard let area = forecast.places.first(where: { $0.id == parts[1] }) else { throw WeatherError.unreadable }

    let stations = await measured.flatMap { try? BureauObservations(data: $0) }

    return WeatherReport(
      place: area.name, now: stations?.best(for: area.name, district: area.district), days: area.days, hours: [])
  }

  // MARK: - Private

  private func loadProduct(_ product: String) async throws -> Data { try await load("gen/fwo/\(product).xml") }

  private func load(_ path: String) async throws -> Data {
    guard let url = URL(string: "ftp://ftp.bom.gov.au/anon/\(path)") else {
      throw WeatherError.unreadable
    }

    do {
      let data = try await file(url)
      Trace.note("weather", "\(path): \(data.count) bytes")

      return data
    } catch {
      Trace.note("weather", "\(path): \(error)")

      throw WeatherError.unreachable
    }
  }
}

/// The seven-day forecast of one state.
nonisolated struct BureauForecast {
  struct Area: Equatable {
    let id: String
    let name: String
    let district: String
    var days: [WeatherReport.Period]
  }

  let places: [Area]

  init(data: Data) throws(WeatherError) {
    let root = try XMLNode.parse(data)
    places = root.all("area").filter { $0.attributes["type"] == "location" }.compactMap { area in
      guard let id = area.attributes["aac"], let name = area.attributes["description"] else { return nil }

      return Area(
        id: id, name: name, district: area.attributes["parent-aac"] ?? "",
        days: area.all("forecast-period").compactMap(Self.day))
    }

    if places.isEmpty { throw .unreadable }
  }

  private static func day(_ node: XMLNode) -> WeatherReport.Period? {
    guard let start = node.attributes["start-time-utc"].flatMap(BureauDate.parse) else { return nil }

    let summary = node.value("precis")
    let sky = node.value("forecast_icon_code").flatMap { Int($0) }
      .flatMap { WeatherSky(bureauIcon: $0, summary: summary) }

    return WeatherReport.Period(
      start: start, summary: summary, sky: sky, lowest: node.value("air_temperature_minimum").flatMap(Double.init),
      highest: node.value("air_temperature_maximum").flatMap(Double.init),
      rainChance: node.value("probability_of_precipitation").flatMap { Double($0.filter(\.isNumber)) },
      rainAmount: node.value("precipitation_range"))
  }
}

/// The latest measurements of all stations of one state.
nonisolated struct BureauObservations {
  private let stations: [XMLNode]

  init(data: Data) throws(WeatherError) { stations = try XMLNode.parse(data).all("station") }

  /// The station with the name of the place, or any other in its district.
  func best(for name: String, district: String) -> WeatherReport.Now? {
    let near = stations.filter { $0.attributes["forecast-district-id"] == district }
    let named = near.filter { title($0).localizedCaseInsensitiveContains(name) }

    return (named + near).lazy.compactMap(conditions).first
  }

  private func title(_ station: XMLNode) -> String {
    station.attributes["description"] ?? station.attributes["stn-name"] ?? ""
  }

  private func conditions(_ station: XMLNode) -> WeatherReport.Now? {
    guard let period = station.all("period").first,
      let temperature = period.value("air_temperature").flatMap(Double.init)
    else { return nil }

    return WeatherReport.Now(
      temperature: temperature, feelsLike: period.value("apparent_temp").flatMap(Double.init),
      humidity: period.value("rel-humidity").flatMap(Double.init),
      wind: period.value("wind_spd_kmh").flatMap(Double.init),
      rainSinceMorning: period.value("rainfall").flatMap(Double.init), station: title(station),
      time: period.attributes["time-utc"].flatMap(BureauDate.parse))
  }
}

nonisolated enum BureauDate {
  /// "2026-12-27T13:00:00Z" and "2026-12-27T07:20:00+00:00".
  static func parse(_ text: String) -> Date? { try? Date(text, strategy: .iso8601) }
}

/// A small tree of an XML document.
nonisolated final class XMLNode {
  let name: String
  let attributes: [String: String]
  fileprivate(set) var children: [XMLNode] = []
  fileprivate(set) var text = ""

  fileprivate init(name: String, attributes: [String: String]) {
    self.name = name
    self.attributes = attributes
  }

  static func parse(_ data: Data) throws(WeatherError) -> XMLNode {
    let builder = Builder()
    let parser = XMLParser(data: data)
    parser.delegate = builder

    guard parser.parse(), let root = builder.root else { throw .unreadable }

    return root
  }

  func all(_ name: String) -> [XMLNode] {
    children.flatMap { ($0.name == name ? [$0] : []) + $0.all(name) }
  }

  /// The text of the first element whose `type` is `type`.
  func value(_ type: String) -> String? {
    for child in children {
      if child.attributes["type"] == type, child.children.isEmpty {
        return child.text.trimmingCharacters(in: .whitespacesAndNewlines)
      }

      if let value = child.value(type) { return value }
    }

    return nil
  }

  private final class Builder: NSObject, XMLParserDelegate {
    var root: XMLNode?
    private var path: [XMLNode] = []

    func parser(
      _ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?,
      attributes: [String: String]
    ) {
      let node = XMLNode(name: name, attributes: attributes)

      if let parent = path.last { parent.children.append(node) } else { root = node }

      path.append(node)
    }

    func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
      path.removeLast()
    }

    func parser(_ parser: XMLParser, foundCharacters text: String) { path.last?.text += text }
  }
}
