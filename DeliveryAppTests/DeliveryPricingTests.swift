import Foundation
import Testing
@testable import DeliveryApp

struct DeliveryPricingTests {
    let settings = DeliverySettings.standard // ₱49 for 3 km, ₱10/km after, up to 10 km

    @Test(arguments: [
        (0.0, 4900),
        (2.5, 4900),
        (3.0, 4900),   // still inside the base distance
        (3.11, 5100),  // 49 + 1.10 → rounded up to the next whole peso
        (5.4, 7300),   // 49 + 2.4 × 10
        (10.0, 11900),
    ])
    func feeIsBasePlusPerKmRoundedUp(km: Double, fee: Int) {
        #expect(DeliveryPricing.fee(forKm: km, settings: settings) == fee)
    }

    @Test func distanceMatchesGreatCircleWithinHalfAPercent() {
        let a = Coordinate(latitude: 14.5547, longitude: 121.0244)
        let b = Coordinate(latitude: 14.5701, longitude: 121.0485)
        let km = DeliveryPricing.distanceKm(from: a, to: b)
        #expect(abs(km - haversineKm(a, b)) / haversineKm(a, b) < 0.005)
        #expect(abs(km - 3.11) < 0.01)
        #expect(DeliveryPricing.distanceKm(from: a, to: a) == 0)
    }

    @Test func cosineSeriesIsAccurateForAnyDeliveryLatitude() {
        for degrees in stride(from: -60.0, through: 60.0, by: 5) {
            let x = degrees * .pi / 180
            #expect(abs(DeliveryPricing.cosine(x) - cos(x)) < 0.00002)
        }
    }

    @Test func quoteNeedsBothLocationsAndRespectsMaxDistance() throws {
        let store = Fixture.store
        #expect(throws: DeliveryQuoteError.deliveryLocationMissing) {
            try DeliveryPricing.quote(from: store, to: Address(line: "9 Home Rd"), settings: settings)
        }
        var unpinned = store
        unpinned.address = Address(line: "1 Store St")
        #expect(throws: DeliveryQuoteError.storeLocationMissing) {
            try DeliveryPricing.quote(from: unpinned, to: Fixture.address, settings: settings)
        }
        let farAway = Address(line: "Far", latitude: 14.70, longitude: 121.02) // ~16 km north
        #expect(throws: DeliveryQuoteError.tooFar(maxKm: 10)) {
            try DeliveryPricing.quote(from: store, to: farAway, settings: settings)
        }
        let quote = try DeliveryPricing.quote(from: store, to: Fixture.address, settings: settings)
        #expect(quote.fee == 5100)
    }

    @Test func distanceText() {
        #expect(DeliveryPricing.distanceText(0.85) == "850 m")
        #expect(DeliveryPricing.distanceText(4.24) == "4.2 km")
    }

    @Test func checkoutRefusesAFeeTheCustomerDidNotSee() async {
        let session = AppSession.mock(signedInAs: MockData.customer)
        let store = MockData.stores.first { $0.id == "store-burger" }!
        session.cart.add(MockData.menuItems.first { $0.id == "burger-classic" }!, from: store)
        await #expect(throws: DeliveryQuoteError.feeChanged) {
            try await session.checkout(deliveryAddress: MockData.anaHome, shownFee: 100)
        }
        #expect(session.cart.itemCount == 1)
    }

    @Test func storeCardsShowStartingPriceUntilALocationIsPinned() {
        let session = AppSession.mock(signedInAs: MockData.customer)
        let store = MockData.stores.first { $0.id == "store-burger" }!
        #expect(session.deliveryFeeText(for: store) == "from " + Money.format(4900))
    }

    private func haversineKm(_ a: Coordinate, _ b: Coordinate) -> Double {
        let r = 6371.0088
        let dLat = (b.latitude - a.latitude) * .pi / 180
        let dLon = (b.longitude - a.longitude) * .pi / 180
        let h = sin(dLat / 2) * sin(dLat / 2)
            + cos(a.latitude * .pi / 180) * cos(b.latitude * .pi / 180) * sin(dLon / 2) * sin(dLon / 2)
        return 2 * r * asin(h.squareRoot())
    }
}
