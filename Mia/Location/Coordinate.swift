import Foundation

nonisolated struct Coordinate: Codable, Equatable, Hashable, Sendable {
  let latitude: Double
  let longitude: Double

  /// To about a hundred metres.
  var rounded: Coordinate {
    Coordinate(latitude: (latitude * 1_000).rounded() / 1_000, longitude: (longitude * 1_000).rounded() / 1_000)
  }

  /// Kilometres along the surface of the Earth.
  func distance(to other: Coordinate) -> Double {
    let radians = Double.pi / 180
    let north = (other.latitude - latitude) * radians
    let east = (other.longitude - longitude) * radians
    let part =
      pow(sin(north / 2), 2) + cos(latitude * radians) * cos(other.latitude * radians) * pow(sin(east / 2), 2)

    return 2 * 6_371 * asin(min(1, sqrt(part)))
  }
}
