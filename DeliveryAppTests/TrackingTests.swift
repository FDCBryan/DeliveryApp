import Foundation
import Testing
@testable import DeliveryApp

struct DeliveryETATests {
    let repo = Fixture.repository()
    let storePin = Coordinate(latitude: Fixture.store.address.latitude!, longitude: Fixture.store.address.longitude!)
    let homePin = Coordinate(latitude: Fixture.address.latitude!, longitude: Fixture.address.longitude!)

    private func order(_ status: OrderStatus) async throws -> Order {
        let placed = try await repo.placeOrder(customer: Fixture.customer, store: Fixture.store, items: Fixture.items,
                                               deliveryAddress: Fixture.address, quote: Fixture.quote, storeNote: nil)
        guard status != .placed else { return placed }
        let accepted = try await repo.accept(orderID: placed.id, courier: Fixture.courier)
        guard status != .accepted else { return accepted }
        return try await repo.updateStatus(orderID: placed.id, to: status, by: Fixture.courier)
    }

    @Test func beforePickupGoesViaTheStore() async throws {
        // ~3.1 km store → home at 18 km/h is 11 min, plus 3 min at the store.
        #expect(DeliveryETA.minutes(for: try await order(.accepted), courierAt: storePin) == 14)
    }

    @Test func afterPickupGoesStraightThere() async throws {
        let picked = try await order(.pickedUp)
        #expect(DeliveryETA.minutes(for: picked, courierAt: storePin) == 11)
        #expect(DeliveryETA.minutes(for: picked, courierAt: homePin) == 1)
    }

    @Test func noEstimateUnlessOnTheWay() async throws {
        #expect(DeliveryETA.minutes(for: try await order(.placed), courierAt: storePin) == nil)
    }

    @Test func text() {
        #expect(DeliveryETA.text(minutes: 12) == "Arriving in about 12 min")
    }
}

struct LocationThrottleTests {
    let throttle = LocationThrottle()
    let start = Coordinate(latitude: 14.5547, longitude: 121.0244)
    /// About 110 m north of `start`.
    let moved = Coordinate(latitude: 14.5557, longitude: 121.0244)

    @Test func firstPositionAlwaysSends() {
        #expect(throttle.shouldSend(start, at: Fixture.now, last: nil))
    }

    @Test func standingStillSendsEveryInterval() {
        let last = CourierPosition(start, at: Fixture.now)
        #expect(!throttle.shouldSend(start, at: Fixture.now + 14, last: last))
        #expect(throttle.shouldSend(start, at: Fixture.now + 15, last: last))
    }

    @Test func movingSendsSoonerButNotTooOften() {
        let last = CourierPosition(start, at: Fixture.now)
        #expect(!throttle.shouldSend(moved, at: Fixture.now + 3, last: last))
        #expect(throttle.shouldSend(moved, at: Fixture.now + 6, last: last))
        let nearby = Coordinate(latitude: 14.5549, longitude: 121.0244) // ~22 m
        #expect(!throttle.shouldSend(nearby, at: Fixture.now + 6, last: last))
    }

    @Test func positionGoesStale() {
        let position = CourierPosition(start, at: Fixture.now)
        #expect(!position.isStale(at: Fixture.now + 120))
        #expect(position.isStale(at: Fixture.now + 121))
    }
}

struct OrderChatTests {
    let repo = Fixture.repository()

    private func acceptedOrder() async throws -> Order {
        let placed = try await repo.placeOrder(customer: Fixture.customer, store: Fixture.store, items: Fixture.items,
                                               deliveryAddress: Fixture.address, quote: Fixture.quote, storeNote: nil)
        return try await repo.accept(orderID: placed.id, courier: Fixture.courier)
    }

    @Test func customerAndCourierChat() async throws {
        let order = try await acceptedOrder()
        var updates = repo.messages(orderID: order.id).makeAsyncIterator()
        #expect(try await updates.next()?.isEmpty == true)

        let sent = try await repo.sendMessage("  Gate is on the left  ", orderID: order.id, from: Fixture.customer)
        #expect(sent.text == "Gate is on the left")
        #expect(sent.senderName == Fixture.customer.name)
        #expect(try await updates.next()?.map(\.text) == ["Gate is on the left"])

        _ = try await repo.sendMessage("On my way", orderID: order.id, from: Fixture.courier)
        #expect(try await updates.next()?.map(\.senderID) == [Fixture.customer.id, Fixture.courier.id])
    }

    @Test func outsidersCannotSend() async throws {
        let order = try await acceptedOrder()
        await #expect(throws: ChatError.notAllowed) {
            try await repo.sendMessage("Hi", orderID: order.id, from: Fixture.otherCustomer)
        }
        await #expect(throws: ChatError.notAllowed) {
            try await repo.sendMessage("Hi", orderID: order.id, from: Fixture.otherCourier)
        }
    }

    @Test func closedBeforeAcceptAndAfterDelivery() async throws {
        let placed = try await repo.placeOrder(customer: Fixture.customer, store: Fixture.store, items: Fixture.items,
                                               deliveryAddress: Fixture.address, quote: Fixture.quote, storeNote: nil)
        #expect(!placed.chatIsOpen)
        await #expect(throws: ChatError.closed) {
            try await repo.sendMessage("Hi", orderID: placed.id, from: Fixture.customer)
        }

        let order = try await acceptedOrder()
        _ = try await repo.updateStatus(orderID: order.id, to: .pickedUp, by: Fixture.courier)
        let delivered = try await repo.updateStatus(orderID: order.id, to: .delivered, by: Fixture.courier)
        #expect(!delivered.chatIsOpen)
        await #expect(throws: ChatError.closed) {
            try await repo.sendMessage("Thanks", orderID: order.id, from: Fixture.customer)
        }
    }

    @Test func emptyAndLongMessages() async throws {
        let order = try await acceptedOrder()
        await #expect(throws: ChatError.empty) {
            try await repo.sendMessage("   \n ", orderID: order.id, from: Fixture.customer)
        }
        let long = try await repo.sendMessage(String(repeating: "x", count: 600), orderID: order.id, from: Fixture.customer)
        #expect(long.text.count == ChatMessage.maxLength)
    }

    @Test func courierPositionStreamsWhileOnTheWay() async throws {
        let order = try await acceptedOrder()
        var updates = repo.courierPosition(orderID: order.id).makeAsyncIterator()
        #expect(try await updates.next() == .some(nil))

        let position = CourierPosition(Coordinate(latitude: 14.56, longitude: 121.03), at: Fixture.now)
        try await repo.shareCourierPosition(position, orderID: order.id)
        #expect(try await updates.next() == position)

        _ = try await repo.updateStatus(orderID: order.id, to: .pickedUp, by: Fixture.courier)
        _ = try await updates.next()
        _ = try await repo.updateStatus(orderID: order.id, to: .delivered, by: Fixture.courier)
        await #expect(throws: ChatError.closed) {
            try await repo.shareCourierPosition(position, orderID: order.id)
        }
    }
}
