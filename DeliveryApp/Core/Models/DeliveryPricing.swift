import Foundation

/// How the delivery fee is worked out from distance. One set of numbers for every store,
/// edited by an admin in the web portal (Firestore `config/delivery`).
///
/// fee = baseFee + max(0, km − includedKm) × perKmFee, rounded up to a whole currency unit.
/// Deliveries farther than `maxKm` aren't offered.
nonisolated struct DeliverySettings: Codable, Hashable, Sendable {
    /// Minor units (cents/centavos) charged for any delivery up to `includedKm`.
    var baseFee: Int
    /// Kilometres covered by the base fee.
    var includedKm: Double
    /// Minor units per kilometre after `includedKm`.
    var perKmFee: Int
    /// Farthest straight-line distance a store delivers.
    var maxKm: Double

    /// Used until an admin saves settings in the portal.
    static let standard = DeliverySettings(baseFee: 4900, includedKm: 3, perKmFee: 1000, maxKm: 10)
}

/// The fee and distance for one delivery, worked out at checkout and saved on the order.
nonisolated struct DeliveryQuote: Hashable, Sendable {
    let distanceKm: Double
    let fee: Int
}

nonisolated enum DeliveryQuoteError: Error, Equatable, LocalizedError {
    case storeLocationMissing
    case deliveryLocationMissing
    case tooFar(maxKm: Double)
    case feeChanged

    var errorDescription: String? {
        switch self {
        case .storeLocationMissing: "This store hasn't set its location yet, so it can't take delivery orders."
        case .deliveryLocationMissing: "Pin your delivery location on the map."
        case let .tooFar(maxKm): "This store only delivers within \(DeliveryPricing.distanceText(maxKm)). Choose a closer location."
        case .feeChanged: "Delivery rates were just updated. Check the new total, then place your order again."
        }
    }
}

nonisolated enum DeliveryPricing {
    /// Fees are rounded up to whole currency units (100 minor units), so prices read like "₱73", not "₱72.40".
    static let roundingStep = 100

    /// Quote for delivering from `store` to `destination`.
    static func quote(from store: Store, to destination: Address, settings: DeliverySettings) throws(DeliveryQuoteError) -> DeliveryQuote {
        guard let from = store.address.coordinate else { throw .storeLocationMissing }
        guard let to = destination.coordinate else { throw .deliveryLocationMissing }
        let km = distanceKm(from: from, to: to)
        guard km <= settings.maxKm else { throw .tooFar(maxKm: settings.maxKm) }
        return DeliveryQuote(distanceKm: km, fee: fee(forKm: km, settings: settings))
    }

    static func fee(forKm km: Double, settings: DeliverySettings) -> Int {
        let extraKm = max(0, km - settings.includedKm)
        // Round to whole minor units first: 2.4 km × 1000 is 2400.0000000000005 in floating point,
        // which would otherwise round up a whole extra step.
        let minorUnits = Int((Double(settings.baseFee) + extraKm * Double(settings.perKmFee)).rounded())
        return (minorUnits + roundingStep - 1) / roundingStep * roundingStep
    }

    /// Straight-line distance in km, using the equirectangular approximation (accurate to well
    /// under 1% at delivery distances). firestore.rules computes the same formula — with the
    /// same cosine series — to check the fee on new orders, so keep the two in step.
    static func distanceKm(from a: Coordinate, to b: Coordinate) -> Double {
        let kmPerDegree = 111.32
        let midLatitudeRadians = (a.latitude + b.latitude) / 2 * .pi / 180
        let dx = (b.longitude - a.longitude) * kmPerDegree * cosine(midLatitudeRadians)
        let dy = (b.latitude - a.latitude) * kmPerDegree
        return (dx * dx + dy * dy).squareRoot()
    }

    /// cos(x) from its Taylor series up to x⁸ — error under 0.002% for |x| ≤ 60°. Firestore rules have
    /// no trig functions, so the rules use this same series; using it here keeps both results identical.
    static func cosine(_ x: Double) -> Double {
        let x2 = x * x
        return 1 - x2 / 2 + x2 * x2 / 24 - x2 * x2 * x2 / 720 + x2 * x2 * x2 * x2 / 40320
    }

    /// e.g. "850 m", "4.2 km"
    static func distanceText(_ km: Double) -> String {
        km < 1 ? "\(Int((km * 1000).rounded())) m" : String(format: "%.1f km", km)
    }
}

nonisolated struct Coordinate: Hashable, Sendable {
    let latitude: Double
    let longitude: Double
}

extension Address {
    /// nil until the place has been pinned on a map.
    nonisolated var coordinate: Coordinate? {
        guard let latitude, let longitude else { return nil }
        return Coordinate(latitude: latitude, longitude: longitude)
    }
}
