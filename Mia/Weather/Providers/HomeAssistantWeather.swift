import Foundation

nonisolated extension WeatherSource {
  static let homeAssistant = WeatherSource(
    id: "home-assistant", title: "Home Assistant",
    credit: "The first working weather entity of your Home Assistant.",
    makePlaces: nil,
    makeProvider: { (context: WeatherContext) throws(WeatherError) in
      guard let home = context.home else { throw .notConnected }

      return HomeAssistantWeather(home: home)
    })
}

/// The weather that Home Assistant already has.
nonisolated struct HomeAssistantWeather: WeatherProvider {
  let home: HomeConnection

  func report() async throws -> WeatherReport {
    let states = try await load(URLRequest(url: home.base.appending(path: "api/states"), timeoutInterval: 15))

    guard
      let current = states.array?.first(where: {
        $0["entity_id"]?.string?.hasPrefix("weather.") == true
          && !["unavailable", "unknown"].contains($0["state"]?.string)
      }), let entity = current["entity_id"]?.string
    else { throw WeatherError.unreadable }

    async let days = forecast(for: entity, type: "daily")
    // Not every weather integration has hours.
    async let hours = try? forecast(for: entity, type: "hourly")
    let details = current["attributes"]
    let isFahrenheit = details?["temperature_unit"]?.string == "°F"
    let now = WeatherReport.Now(
      temperature: details?["temperature"]?.number, feelsLike: details?["apparent_temperature"]?.number,
      humidity: details?["humidity"]?.number, wind: details?["wind_speed"]?.number, summary: current["state"]?.string,
      sky: current["state"]?.string.flatMap(WeatherSky.init(homeAssistant:)))
    let report = WeatherReport(place: "home", now: now, days: try await days, hours: await hours ?? [])

    return isFahrenheit ? report.fromFahrenheit : report
  }

  // MARK: - Private

  private func forecast(for entity: String, type: String) async throws -> [WeatherReport.Period] {
    let url = home.base.appending(path: "api/services/weather/get_forecasts")
      .appending(queryItems: [URLQueryItem(name: "return_response", value: nil)])
    var request = URLRequest(url: url, timeoutInterval: 15)
    request.httpMethod = "POST"
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    request.httpBody = try JSONEncoder().encode(["entity_id": entity, "type": type])
    let items = try await load(request)["service_response"]?[entity]?["forecast"]?.array ?? []

    return items.compactMap(Self.period)
  }

  private func load(_ request: URLRequest) async throws -> JSONValue {
    do {
      return try JSONDecoder().decode(JSONValue.self, from: await home.request.send(request).0)
    } catch is DecodingError {
      throw WeatherError.unreadable
    } catch {
      throw WeatherError.unreachable
    }
  }

  private static func period(_ item: JSONValue) -> WeatherReport.Period? {
    guard let start = item["datetime"]?.string.flatMap({ try? Date($0, strategy: .iso8601) }) else { return nil }

    return WeatherReport.Period(
      start: start, summary: item["condition"]?.string,
      sky: item["condition"]?.string.flatMap(WeatherSky.init(homeAssistant:)), lowest: item["templow"]?.number,
      highest: item["temperature"]?.number, rainChance: item["precipitation_probability"]?.number,
      rainAmount: item["precipitation"]?.number.map { "\($0) mm" }, wind: item["wind_speed"]?.number)
  }
}

nonisolated extension WeatherReport {
  fileprivate var fromFahrenheit: WeatherReport {
    let celsius: (Double?) -> Double? = { $0.map { (($0 - 32) / 1.8 * 10).rounded() / 10 } }
    let convert: (Period) -> Period = {
      var period = $0
      period.lowest = celsius(period.lowest)
      period.highest = celsius(period.highest)

      return period
    }
    var report = self
    report.now?.temperature = celsius(now?.temperature)
    report.now?.feelsLike = celsius(now?.feelsLike)
    report.days = days.map(convert)
    report.hours = hours.map(convert)

    return report
  }
}
