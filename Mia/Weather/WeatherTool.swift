import Foundation

/// Gives the model the weather, wherever it comes from.
nonisolated struct WeatherTool: MiaTool {
  let service: WeatherService

  let name = "get_weather"
  let summary = "Weather at home: measured now, the next hours when known, and the coming days. Celsius, mm, km/h. Only for weather."
  let parameters: JSONValue = ["type": "object", "properties": [:], "additionalProperties": false]

  func risk(of input: JSONValue) -> ToolRisk { .read }

  func run(_ input: JSONValue) async throws -> String {
    do {
      let known = try await service.known()

      return WeatherText.json(known.report, loaded: known.date)
    } catch WeatherError.noPlace {
      return "Error: no place is chosen. Ask user to pick one in Settings, Weather, or to allow the location."
    } catch WeatherError.tooFar {
      return "Error: this weather source knows no place near the phone. Another source or place is in Settings, Weather."
    } catch WeatherError.notConnected {
      return "Error: this weather source needs Home Assistant, and it is not connected."
    } catch {
      return "Error: the weather source does not answer right now."
    }
  }
}

/// The report as short JSON with local weekdays, so that "tomorrow" is easy to find.
nonisolated enum WeatherText {
  /// `loaded` tells the model how old a report is that was loaded long ago.
  static func json(_ report: WeatherReport, timeZone: TimeZone = .current, loaded: Date? = nil) -> String {
    var result: [String: JSONValue] = ["place": .string(report.place)]

    if let loaded, -loaded.timeIntervalSinceNow > 7_200 {
      result["loaded_hours_ago"] = .number((-loaded.timeIntervalSinceNow / 3_600).rounded())
    }

    if let now = report.now {
      result["now"] = object([
        "temperature": number(now.temperature), "feels_like": number(now.feelsLike),
        "humidity": number(now.humidity), "wind": number(now.wind), "rain_today_mm": number(now.rainSinceMorning),
        "summary": text(now.summary), "measured_at": text(now.station),
        "time": text(now.time.map { time($0, timeZone, hasHour: true) }),
      ])
    }

    result["days"] = .array(report.days.prefix(7).map { period($0, timeZone, hasHour: false) })

    if !report.hours.isEmpty {
      result["hours"] = .array(report.hours.prefix(12).map { period($0, timeZone, hasHour: true) })
    }

    let encoder = JSONEncoder()
    encoder.outputFormatting = .sortedKeys

    return (try? encoder.encode(JSONValue.object(result))).map { String(decoding: $0, as: UTF8.self) } ?? "{}"
  }

  // MARK: - Private

  private static func period(_ period: WeatherReport.Period, _ zone: TimeZone, hasHour: Bool) -> JSONValue {
    object([
      "time": text(time(period.start, zone, hasHour: hasHour)), "summary": text(period.summary),
      "lowest": number(period.lowest), "highest": number(period.highest), "rain_chance": number(period.rainChance),
      "rain_amount": text(period.rainAmount), "wind": number(period.wind),
    ])
  }

  private static func time(_ date: Date, _ zone: TimeZone, hasHour: Bool) -> String {
    let style = Date.FormatStyle(locale: Locale(identifier: "en_GB"), timeZone: zone)
      .weekday(.wide).day().month(.abbreviated)

    return date.formatted(hasHour ? style.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits) : style)
  }

  private static func number(_ value: Double?) -> JSONValue? { value.map(JSONValue.number) }

  private static func text(_ value: String?) -> JSONValue? { value.map(JSONValue.string) }

  private static func object(_ values: [String: JSONValue?]) -> JSONValue { .object(values.compactMapValues(\.self)) }
}
