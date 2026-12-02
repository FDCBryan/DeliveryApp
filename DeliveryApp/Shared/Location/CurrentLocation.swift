import CoreLocation
import Foundation

/// Reads the phone's location once, asking for permission the first time. Used by checkout's
/// "Use my current location".
@Observable
final class CurrentLocation: NSObject, CLLocationManagerDelegate {
    nonisolated enum Failure: Error, Equatable, LocalizedError {
        case denied
        case unavailable

        var errorDescription: String? {
            switch self {
            case .denied: "Location access is off for DeliveryApp. Turn it on in Settings, or choose your spot on the map."
            case .unavailable: "Couldn't find your location right now. Try again, or choose your spot on the map."
            }
        }
    }

    private let manager = CLLocationManager()
    private var authorizationWaiter: CheckedContinuation<CLAuthorizationStatus, Never>?
    private var locationWaiter: CheckedContinuation<Coordinate, Error>?

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyNearestTenMeters
    }

    /// The current spot. Asks for "while using the app" permission if it hasn't been asked yet.
    /// Gives up with `.unavailable` after `timeout`.
    func coordinate(timeout: Duration = .seconds(15)) async throws -> Coordinate {
        var status = manager.authorizationStatus
        if status == .notDetermined {
            status = await withCheckedContinuation { continuation in
                authorizationWaiter = continuation
                manager.requestWhenInUseAuthorization()
            }
        }
        guard status == .authorizedWhenInUse || status == .authorizedAlways else { throw Failure.denied }

        finishLocation(.failure(Failure.unavailable)) // a request still waiting from an earlier tap
        return try await withCheckedThrowingContinuation { continuation in
            locationWaiter = continuation
            manager.requestLocation()
            Task { [weak self] in
                try? await Task.sleep(for: timeout)
                self?.finishLocation(.failure(Failure.unavailable))
            }
        }
    }

    /// Resumes the waiting request exactly once: with the first fix, an error, or the timeout.
    private func finishLocation(_ result: Result<Coordinate, Error>) {
        guard let waiter = locationWaiter else { return }
        locationWaiter = nil
        waiter.resume(with: result)
    }

    // MARK: CLLocationManagerDelegate (called on the main thread, where the manager was made)

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        guard status != .notDetermined else { return }
        MainActor.assumeIsolated {
            authorizationWaiter?.resume(returning: status)
            authorizationWaiter = nil
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last else { return }
        let coordinate = Coordinate(latitude: location.coordinate.latitude, longitude: location.coordinate.longitude)
        MainActor.assumeIsolated { finishLocation(.success(coordinate)) }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        let denied = (error as? CLError)?.code == .denied
        MainActor.assumeIsolated { finishLocation(.failure(denied ? Failure.denied : Failure.unavailable)) }
    }
}
