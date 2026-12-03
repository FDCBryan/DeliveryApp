import CoreLocation
import Foundation

/// Shares the courier's position on their current order while the app is open (roadmap
/// Phase 3). Runs as long as the calling task does: the Active tab starts it for an accepted or
/// picked-up order and cancelling the task (delivered, cancelled, signed out) stops the updates.
@Observable
final class CourierLocationSharer: NSObject, CLLocationManagerDelegate {
    enum State: Equatable {
        case idle
        case sharing
        /// Location is off for the app; the customer sees no map.
        case denied
    }

    private(set) var state: State = .idle
    private let manager = CLLocationManager()
    private var authorizationWaiter: CheckedContinuation<CLAuthorizationStatus, Never>?
    private var throttle = LocationThrottle()

    override init() {
        super.init()
        manager.delegate = self
    }

    /// Sends positions for `orderID` until the task is cancelled. Send failures are skipped;
    /// the next update tries again.
    func share(orderID: String, using orders: any OrderRepository) async {
        guard await authorize() else {
            state = .denied
            return
        }
        state = .sharing
        defer { state = .idle }
        var last: CourierPosition?
        do {
            for try await update in CLLocationUpdate.liveUpdates(.otherNavigation) {
                if Task.isCancelled { break }
                guard let location = update.location else { continue }
                let coordinate = Coordinate(latitude: location.coordinate.latitude, longitude: location.coordinate.longitude)
                let now = Date()
                guard throttle.shouldSend(coordinate, at: now, last: last) else { continue }
                let position = CourierPosition(coordinate, at: now)
                do {
                    try await orders.shareCourierPosition(position, orderID: orderID)
                    last = position
                } catch {
                    #if DEBUG
                    print("Couldn't share courier position: \(error.localizedDescription)")
                    #endif
                }
            }
        } catch {
            // The update stream ended (e.g. cancelled); nothing to clean up.
        }
    }

    private func authorize() async -> Bool {
        var status = manager.authorizationStatus
        if status == .notDetermined {
            status = await withCheckedContinuation { continuation in
                authorizationWaiter = continuation
                manager.requestWhenInUseAuthorization()
            }
        }
        return status == .authorizedWhenInUse || status == .authorizedAlways
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        guard status != .notDetermined else { return }
        MainActor.assumeIsolated {
            authorizationWaiter?.resume(returning: status)
            authorizationWaiter = nil
        }
    }
}
