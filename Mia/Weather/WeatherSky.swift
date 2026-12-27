import Foundation

/// The state of the sky in one form for every source, for the picture next to the temperature.
nonisolated enum WeatherSky: String, Codable, CaseIterable, Sendable {
  case clear, mostlyClear, partlyCloudy, cloudy, fog, dust, wind
  case lightRain, rain, heavyRain, storm, hail, snow, sleet, frost, cyclone

  // MARK: - Sources

  /// The icon numbers of the Bureau of Meteorology: reg.bom.gov.au/info/forecast_icons.shtml.
  /// Number 3 is both "mostly sunny" and "partly cloudy", the words tell them apart.
  init?(bureauIcon: Int, summary: String?) {
    switch bureauIcon {
    case 1, 2: self = .clear
    case 3: self = summary?.localizedCaseInsensitiveContains("mostly") == true ? .mostlyClear : .partlyCloudy
    case 4: self = .cloudy
    case 6, 10: self = .fog
    case 8, 11, 17: self = .lightRain
    case 9: self = .wind
    case 12: self = .rain
    case 13: self = .dust
    case 14: self = .frost
    case 15: self = .snow
    case 16: self = .storm
    case 18: self = .heavyRain
    case 19: self = .cyclone
    default: return nil
    }
  }

  /// The fixed list of conditions of Home Assistant. "exceptional" says nothing about the sky, so it stays a word.
  init?(homeAssistant condition: String) {
    switch condition {
    case "sunny", "clear-night": self = .clear
    case "partlycloudy": self = .partlyCloudy
    case "cloudy": self = .cloudy
    case "fog": self = .fog
    case "windy", "windy-variant": self = .wind
    case "rainy": self = .rain
    case "pouring": self = .heavyRain
    case "lightning", "lightning-rainy": self = .storm
    case "hail": self = .hail
    case "snowy": self = .snow
    case "snowy-rainy": self = .sleet
    default: return nil
    }
  }

  // MARK: - Interface

  func emoji(isNight: Bool) -> String {
    switch self {
    case .clear: isNight ? "🌙" : "☀️"
    case .mostlyClear: isNight ? "🌙" : "🌤️"
    case .partlyCloudy: isNight ? "☁️" : "⛅️"
    case .cloudy: "☁️"
    case .fog, .dust: "🌫️"
    case .wind: "💨"
    case .lightRain: isNight ? "🌧️" : "🌦️"
    case .rain, .heavyRain: "🌧️"
    case .storm: "⛈️"
    case .hail, .snow, .sleet: "🌨️"
    case .frost: "❄️"
    case .cyclone: "🌀"
    }
  }

  /// By the clock of the phone. Sunset is not worth a calculation here.
  static func isNight(_ date: Date, calendar: Calendar = .current) -> Bool {
    !(6..<20).contains(calendar.component(.hour, from: date))
  }
}

nonisolated extension WeatherReport {
  /// The sky now when the source measures it, else the sky of the current forecast.
  var sky: WeatherSky? { now?.sky ?? days.first?.sky }
  /// The same in the words of the source.
  var summary: String? { now?.summary ?? days.first?.summary }
}
