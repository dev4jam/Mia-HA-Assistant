import CoreLocation
import MapKit

/// The suburb or town where the phone is.
nonisolated struct Locality: Codable, Equatable, Sendable {
  /// As people say it, such as "Sandy Bay".
  let name: String
  /// With the state and the country, for the model.
  let full: String
}

/// Turns coordinates into the name of a suburb.
protocol LocalityNames {
  func name(at place: Coordinate) async -> Locality?
}

/// Apple's maps. They get the position to about a hundred metres, which is enough for a suburb.
struct MapNames: LocalityNames {
  func name(at place: Coordinate) async -> Locality? {
    let rough = place.rounded
    let location = CLLocation(latitude: rough.latitude, longitude: rough.longitude)

    guard let request = MKReverseGeocodingRequest(location: location),
      let found = try? await request.mapItems.first?.addressRepresentations, let name = found.cityName, !name.isEmpty
    else { return nil }

    let full = [found.cityWithContext ?? name, found.regionName].compactMap(\.self).joined(separator: ", ")

    return Locality(name: name, full: full)
  }
}
