import Observation

/// Courier-side navigation shared across tabs.
@Observable
final class CourierRouter {
    enum Tab: Hashable {
        case available, active, history, profile
    }

    var tab = Tab.available
    var availablePath: [String] = []
    /// Bumped by "Try again" on any courier screen; every courier order stream restarts.
    var reloadToken = 0

    /// After accepting: leave the Available list and show the delivery.
    func showActiveDelivery() {
        availablePath = []
        tab = .active
    }
}
