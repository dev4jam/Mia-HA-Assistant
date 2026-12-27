import CoreLocation
import Synchronization

/// Tells where the phone is.
protocol LocationSource {
  var isAllowed: Bool { get }
  /// `nil` when the phone does not find out in time.
  func find() async -> Coordinate?
}

struct PhoneLocation: LocationSource {
  /// Metres. Good enough to tell the suburb, so the search ends.
  private nonisolated static let good: CLLocationDistance = 150
  /// Metres. Still useful for the weather when the time is up.
  private nonisolated static let accuracy: CLLocationDistance = 3_000
  private nonisolated static let patience = Duration.seconds(15)

  var isAllowed: Bool { LocationQuestion.status == .granted }

  func find() async -> Coordinate? {
    let best = Mutex<(place: Coordinate, accuracy: CLLocationDistance)?>(nil)

    return await withTaskGroup(of: Coordinate?.self) { group in
      group.addTask {
        do {
          for try await update in CLLocationUpdate.liveUpdates() {
            guard let place = update.location, (0...Self.accuracy).contains(place.horizontalAccuracy) else { continue }

            let here = Coordinate(latitude: place.coordinate.latitude, longitude: place.coordinate.longitude)
            let accuracy = place.horizontalAccuracy

            if accuracy <= Self.good { return here }

            best.withLock { best in
              if best.map({ accuracy < $0.accuracy }) ?? true { best = (here, accuracy) }
            }
          }
        } catch {}

        return nil
      }
      group.addTask {
        try? await Task.sleep(for: Self.patience)

        return nil
      }

      defer { group.cancelAll() }

      return await group.next() ?? nil ?? best.withLock { $0?.place }
    }
  }
}

/// The system question about the location.
final class LocationQuestion: NSObject, CLLocationManagerDelegate {
  static var status: AppPermission.Status {
    switch CLLocationManager().authorizationStatus {
    case .notDetermined: .notAsked
    case .authorizedAlways, .authorizedWhenInUse: .granted
    default: .turnedOff
    }
  }

  private let manager = CLLocationManager()
  private var continuation: CheckedContinuation<Void, Never>?

  /// Returns once the user has answered.
  func ask() async {
    guard manager.authorizationStatus == .notDetermined else { return }

    await withCheckedContinuation { continuation in
      self.continuation = continuation
      manager.delegate = self
      manager.requestWhenInUseAuthorization()
    }
  }

  nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
    // Also called once right after the delegate is set, before there is an answer.
    guard manager.authorizationStatus != .notDetermined else { return }

    MainActor.assumeIsolated {
      continuation?.resume()
      continuation = nil
    }
  }
}
