import Foundation

/// Where the courier is during a delivery. Stored at `orders/{id}/tracking/courier`, written
/// by the assigned courier's phone while the order is accepted or picked up, and readable only
/// by that order's customer and courier (firestore.rules).
nonisolated struct CourierPosition: Codable, Hashable, Sendable {
    var latitude: Double
    var longitude: Double
    var updatedAt: Date

    var coordinate: Coordinate { Coordinate(latitude: latitude, longitude: longitude) }

    init(_ coordinate: Coordinate, at date: Date) {
        latitude = coordinate.latitude
        longitude = coordinate.longitude
        updatedAt = date
    }

    /// No update for this long means the courier's phone stopped sharing (signal, app closed).
    static let staleAfter: TimeInterval = 2 * 60

    func isStale(at now: Date) -> Bool { now.timeIntervalSince(updatedAt) > Self.staleAfter }
}

/// A rough arrival time from straight-line distance, like the delivery fee
/// (docs/ARCHITECTURE.md, "Delivery pricing"). Roads are longer than straight lines, so the
/// speed is a city average that already allows for that.
nonisolated enum DeliveryETA {
    /// Straight-line km per hour for a motorbike courier in city traffic.
    static let averageSpeedKmh = 18.0
    /// Time at the store to collect the food, added while the courier is still on the way there.
    static let pickupMinutes = 3

    /// Minutes until the courier reaches the customer: via the store before pickup, straight
    /// there after. nil when a pin is missing or the order isn't on its way.
    static func minutes(for order: Order, courierAt position: Coordinate) -> Int? {
        guard let destination = order.deliveryAddress.coordinate else { return nil }
        let km: Double
        var extra = 0
        switch order.status {
        case .accepted:
            guard let store = order.storeAddress.coordinate else { return nil }
            km = DeliveryPricing.distanceKm(from: position, to: store) + DeliveryPricing.distanceKm(from: store, to: destination)
            extra = pickupMinutes
        case .pickedUp:
            km = DeliveryPricing.distanceKm(from: position, to: destination)
        default:
            return nil
        }
        return max(1, Int((km / averageSpeedKmh * 60).rounded(.up)) + extra)
    }

    /// e.g. "Arriving in about 12 min", "Arriving in about 1 min".
    static func text(minutes: Int) -> String {
        "Arriving in about \(minutes) min"
    }
}

/// Decides when the courier's phone sends its position: every `interval`, or sooner once it
/// has moved `distanceMeters`, but never more often than `minimumGap`. Keeps Firestore writes
/// (and battery) down while the map still moves smoothly.
nonisolated struct LocationThrottle: Sendable {
    var interval: TimeInterval = 15
    var distanceMeters: Double = 50
    var minimumGap: TimeInterval = 5

    func shouldSend(_ coordinate: Coordinate, at now: Date, last: CourierPosition?) -> Bool {
        guard let last else { return true }
        let elapsed = now.timeIntervalSince(last.updatedAt)
        if elapsed >= interval { return true }
        guard elapsed >= minimumGap else { return false }
        return DeliveryPricing.distanceKm(from: last.coordinate, to: coordinate) * 1000 >= distanceMeters
    }
}

/// One chat message on an order, between its customer and courier.
/// Stored at `orders/{id}/messages/{messageID}`; never edited or deleted.
nonisolated struct ChatMessage: Identifiable, Codable, Hashable, Sendable {
    let id: String
    let senderID: String
    let senderName: String
    let text: String
    let sentAt: Date

    static let maxLength = 500

    /// Trimmed text that fits, or nil for an empty message.
    static func clean(_ text: String) -> String? {
        Note.clean(text, limit: maxLength)
    }
}

extension Order {
    /// Customer and courier can message each other once a courier has accepted, until the
    /// order is delivered or cancelled. Earlier messages stay readable afterwards.
    nonisolated var chatIsOpen: Bool {
        courierID != nil && (status == .accepted || status == .pickedUp)
    }

    /// The courier shares their position while the order is on its way.
    nonisolated var isBeingTracked: Bool { chatIsOpen }

    /// The customer or the assigned courier.
    nonisolated func isParticipant(_ userID: String) -> Bool {
        userID == customerID || userID == courierID
    }
}

nonisolated enum ChatError: Error, Equatable, LocalizedError {
    case empty
    case closed
    case notAllowed

    var errorDescription: String? {
        switch self {
        case .empty: "Type a message first."
        case .closed: "This chat closed when the order finished."
        case .notAllowed: "Only the customer and the courier on this order can chat."
        }
    }
}
