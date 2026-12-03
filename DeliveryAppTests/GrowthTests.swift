import Foundation
import Testing
@testable import DeliveryApp

// Roadmap Phase 4: scheduled and pickup orders, courier approval and the online switch,
// earnings and reviews. Fixture.now is Friday 16:00 in Manila.

private let hour: TimeInterval = 3600

private var ownedStore: Store {
    var store = Fixture.store
    store.ownerIDs = ["owner-1"]
    return store
}

/// Open 10:00–21:00 every day.
private var storeWithHours: Store {
    var store = Fixture.store
    store.hours = WeeklyHours(days: Dictionary(uniqueKeysWithValues: (1...7).map { ($0, [WeeklyHours.Range(open: 600, close: 1260)]) }))
    return store
}

private func newOrder(store: Store = Fixture.store, fulfillment: Fulfillment = .delivery,
                      scheduledFor: Date? = nil, quote: DeliveryQuote = Fixture.quote) throws -> Order {
    try Order.new(id: "o", customer: Fixture.customer, store: store, items: Fixture.items,
                  deliveryAddress: Fixture.address, quote: quote, fulfillment: fulfillment,
                  scheduledFor: scheduledFor, now: Fixture.now)
}

struct OrderScheduleTests {
    @Test func slotsStartOnTheHalfHourAtLeast45MinutesAhead() throws {
        let slots = OrderSchedule.slots(for: Fixture.store, from: Fixture.now)
        let first = try #require(slots.first)
        #expect(first == Fixture.now.addingTimeInterval(hour)) // 17:00
        #expect(slots.last! <= Fixture.now.addingTimeInterval(OrderSchedule.maximumLead))
        #expect(zip(slots, slots.dropFirst()).allSatisfy { $1.timeIntervalSince($0) == 30 * 60 })
    }

    @Test func slotsFollowOpeningHours() {
        let store = storeWithHours
        let slots = OrderSchedule.slots(for: store, from: Fixture.now)
        #expect(!slots.isEmpty)
        #expect(slots.allSatisfy { store.isOpen(at: $0) })
        // Friday 21:00 to Saturday 10:00 is closed: 13 hours with no slots.
        #expect(!slots.contains(Fixture.now.addingTimeInterval(5 * hour)))
        #expect(slots.contains(Fixture.now.addingTimeInterval(18 * hour)))
    }

    @Test func aSwitchedOffStoreHasNoSlots() {
        #expect(OrderSchedule.slots(for: Fixture.closedStore, from: Fixture.now).isEmpty)
    }

    @Test func validSlots() {
        let store = storeWithHours
        #expect(OrderSchedule.isValidSlot(Fixture.now.addingTimeInterval(2 * hour), at: store, now: Fixture.now))
        #expect(!OrderSchedule.isValidSlot(Fixture.now.addingTimeInterval(10 * 60), at: store, now: Fixture.now))
        #expect(!OrderSchedule.isValidSlot(Fixture.now.addingTimeInterval(72 * hour), at: store, now: Fixture.now))
        #expect(!OrderSchedule.isValidSlot(Fixture.now.addingTimeInterval(8 * hour), at: store, now: Fixture.now)) // 00:00
    }

    @Test func slotText() {
        #expect(OrderSchedule.text(for: Fixture.now.addingTimeInterval(2.5 * hour), now: Fixture.now) == "Today 18:30")
        #expect(OrderSchedule.text(for: Fixture.now.addingTimeInterval(20 * hour), now: Fixture.now) == "Tomorrow 12:00")
        #expect(OrderSchedule.text(for: Fixture.now.addingTimeInterval(44 * hour), now: Fixture.now).hasSuffix("12:00"))
        #expect(OrderSchedule.text(for: Fixture.now.addingTimeInterval(44 * hour), now: Fixture.now).hasPrefix("Sun"))
    }
}

struct ScheduledOrderTests {
    @Test func aClosedStoreTakesOrdersForLater() throws {
        var store = storeWithHours
        store.hours!.days[5] = [WeeklyHours.Range(open: 1080, close: 1260)] // Friday opens at 18:00
        #expect(throws: OrderError.storeClosed) { try newOrder(store: store) }
        let order = try newOrder(store: store, scheduledFor: Fixture.now.addingTimeInterval(3 * hour))
        #expect(order.scheduledFor == Fixture.now.addingTimeInterval(3 * hour))
    }

    @Test func slotMustBeValid() {
        #expect(throws: OrderError.slotUnavailable) {
            try newOrder(scheduledFor: Fixture.now.addingTimeInterval(10 * 60))
        }
        #expect(throws: OrderError.slotUnavailable) {
            try newOrder(store: storeWithHours, scheduledFor: Fixture.now.addingTimeInterval(8 * hour))
        }
    }

    @Test func couriersTakeItFromHalfAnHourBefore() throws {
        let slot = Fixture.now.addingTimeInterval(2 * hour)
        let order = try newOrder(scheduledFor: slot)
        #expect(!order.isDueForCouriers(at: Fixture.now))
        #expect(throws: OrderError.scheduledForLater) { try order.accepted(by: Fixture.courier, at: Fixture.now) }
        let due = slot.addingTimeInterval(-Order.courierLeadTime)
        #expect(order.isDueForCouriers(at: due))
        #expect(try order.accepted(by: Fixture.courier, at: due).courierID == Fixture.courier.id)
    }
}

struct PickupOrderTests {
    @Test func onlyAtStoresWithOwners() {
        #expect(throws: OrderError.pickupUnavailable) { try newOrder(fulfillment: .pickup) }
    }

    @Test func noFeeAndTheStoreIsTheAddress() throws {
        let order = try newOrder(store: ownedStore, fulfillment: .pickup)
        #expect(order.isPickup)
        #expect(order.deliveryFee == 0)
        #expect(order.total == order.subtotal)
        #expect(order.deliveryAddress == ownedStore.address)
        #expect(order.storeStatus == .new)
    }

    @Test func deliveryOrdersLeaveFulfillmentEmpty() throws {
        #expect(try newOrder(store: ownedStore).fulfillment == nil)
    }

    @Test func couriersNeverSeeOrTakeIt() throws {
        let order = try newOrder(store: ownedStore, fulfillment: .pickup)
        #expect(!order.isOfferedToCouriers)
        #expect(order.nextCourierStep(for: Fixture.courier.id) == nil)
        #expect(throws: OrderError.noLongerAvailable) { try order.accepted(by: Fixture.courier, at: Fixture.now) }
    }

    @Test func timelineEndsWithCollected() throws {
        var order = try newOrder(store: ownedStore, fulfillment: .pickup)
        #expect(order.timeline.map(\.title).last == "Collected")
        #expect(!order.timeline.contains { $0.title.contains("courier") || $0.title == OrderStatus.pickedUp.title })
        order.status = .delivered
        #expect(order.statusTitle == "Collected")
        let allDone = order.timeline.allSatisfy { $0.isDone }
        #expect(allDone)
    }
}

struct CourierApprovalTests {
    @Test func unapprovedOrOfflineCouriersCantAccept() throws {
        let order = try newOrder()
        var courier = Fixture.courier
        courier.isApproved = nil
        #expect(throws: OrderError.courierNotApproved) { try order.accepted(by: courier, at: Fixture.now) }
        courier.isApproved = true
        courier.isOnline = false
        #expect(throws: OrderError.courierOffline) { try order.accepted(by: courier, at: Fixture.now) }
        #expect(!courier.canTakeOrders)
        #expect(Fixture.courier.canTakeOrders)
    }

    @Test func goingOnlineAndOffline() async throws {
        let session = AppSession.mock(signedInAs: MockData.courier)
        try await session.setOnline(false)
        #expect(session.user?.isOnline == false)
        #expect(try await session.auth.refreshProfile().isOnline == false)
        try await session.setOnline(true)
        #expect(session.user?.canTakeOrders == true)
    }

    @Test func aNewCourierWaitsForApproval() async throws {
        let auth = InMemoryAuthRepository(seed: MockData.accounts, signedIn: MockData.newCourier)
        let session = AppSession(auth: auth, stores: InMemoryStoreRepository(stores: [], menuItems: []),
                                 orders: InMemoryOrderRepository(seed: []))
        try await session.signIn(email: "newcourier@demo.test", password: MockData.demoPassword)
        await #expect(throws: OrderError.courierNotApproved) { try await session.setOnline(true) }
        #expect(session.user?.isOnline != true)

        auth.setApproved(true, userID: MockData.newCourier.id)
        try await session.refreshProfile()
        #expect(session.user?.isApproved == true)
        try await session.setOnline(true)
        #expect(session.user?.canTakeOrders == true)
    }

    @Test func customersHaveNoOnlineSwitch() async {
        let session = AppSession.mock(signedInAs: MockData.customer)
        await #expect(throws: OrderError.notAllowed) { try await session.setOnline(true) }
    }
}

struct CourierEarningsTests {
    private func delivered(fee: Int, daysAgo: Double, courier: String = Fixture.courier.id,
                           status: OrderStatus = .delivered) throws -> Order {
        var order = try newOrder(quote: DeliveryQuote(distanceKm: 3, fee: fee))
        order.courierID = courier
        order.status = status
        order.updatedAt = Fixture.now.addingTimeInterval(-daysAgo * 24 * hour)
        return order
    }

    @Test func todayAndThisWeek() throws {
        // Friday 16:00; the week started on Monday.
        let orders = [
            try delivered(fee: 5000, daysAgo: 0),
            try delivered(fee: 5000, daysAgo: 0.25),        // Friday 10:00
            try delivered(fee: 4000, daysAgo: 4),           // Monday
            try delivered(fee: 3000, daysAgo: 5),           // last Sunday
            try delivered(fee: 9900, daysAgo: 0, courier: Fixture.otherCourier.id),
            try delivered(fee: 9900, daysAgo: 0, status: .pickedUp),
        ]
        let earnings = CourierEarnings(orders: orders, courierID: Fixture.courier.id, now: Fixture.now)
        #expect(earnings.today == 10_000)
        #expect(earnings.thisWeek == 14_000)
        #expect(earnings.deliveriesThisWeek == 3)
        #expect(earnings.days.map(\.deliveries) == [2, 1, 1])
        #expect(earnings.days.map(\.fees) == [10_000, 4000, 3000])
    }

    @Test func noDeliveries() {
        let earnings = CourierEarnings(orders: [], courierID: Fixture.courier.id, now: Fixture.now)
        #expect(earnings.today == 0 && earnings.thisWeek == 0 && earnings.days.isEmpty)
    }
}

struct ReviewTests {
    private func finished(courier: Bool = true) throws -> Order {
        var order = courier ? try newOrder() : try newOrder(store: ownedStore, fulfillment: .pickup)
        if courier {
            order.courierID = Fixture.courier.id
            order.courierName = Fixture.courier.name
        }
        order.status = .delivered
        return order
    }

    @Test func rateADelivery() throws {
        let review = try Review.new(for: finished(), by: Fixture.customer, storeStars: 5, courierStars: 4,
                                    comment: "  Still hot  ", now: Fixture.now)
        #expect(review.id == "o")
        #expect(review.courierStars == 4)
        #expect(review.courierName == Fixture.courier.name)
        #expect(review.comment == "Still hot")
    }

    @Test func pickupHasNoCourierRating() throws {
        let review = try Review.new(for: finished(courier: false), by: Fixture.customer, storeStars: 3, courierStars: 5,
                                    comment: "", now: Fixture.now)
        #expect(review.courierStars == nil)
        #expect(review.courierID == nil)
        #expect(review.comment == nil)
    }

    @Test func refusals() throws {
        let order = try finished()
        #expect(throws: ReviewError.notAllowed) {
            try Review.new(for: order, by: Fixture.otherCustomer, storeStars: 5, courierStars: 5, comment: "", now: Fixture.now)
        }
        #expect(throws: ReviewError.missingStars) {
            try Review.new(for: order, by: Fixture.customer, storeStars: 0, courierStars: 5, comment: "", now: Fixture.now)
        }
        #expect(throws: ReviewError.missingStars) {
            try Review.new(for: order, by: Fixture.customer, storeStars: 5, courierStars: nil, comment: "", now: Fixture.now)
        }
        var open = order
        open.status = .pickedUp
        #expect(throws: ReviewError.notFinished) {
            try Review.new(for: open, by: Fixture.customer, storeStars: 5, courierStars: 5, comment: "", now: Fixture.now)
        }
    }

    @Test func aCustomerRatesADeliveredOrderOnce() async throws {
        let session = AppSession.mock(signedInAs: MockData.customer)
        let order = try #require(MockData.orders().first { $0.customerID == MockData.customer.id && $0.status == .delivered })
        #expect(try await session.orders.review(orderID: order.id) == nil)
        let review = try await session.rate(order, storeStars: 4, courierStars: order.courierID == nil ? nil : 5, comment: "Good")
        #expect(try await session.orders.review(orderID: order.id) == review)
        await #expect(throws: ReviewError.alreadyReviewed) {
            try await session.rate(order, storeStars: 1, courierStars: order.courierID == nil ? nil : 1, comment: "")
        }
    }
}

struct PickupCheckoutTests {
    @Test func pickupCheckoutSkipsTheAddressAndFee() async throws {
        let auth = InMemoryAuthRepository(seed: MockData.accounts, signedIn: MockData.customer)
        var store = try #require(MockData.stores.first { $0.id == "store-chicken" })
        store.ownerIDs = ["owner-1"]
        let session = AppSession(auth: auth, stores: InMemoryStoreRepository(stores: [store], menuItems: []),
                                 orders: InMemoryOrderRepository(seed: []))
        try await session.signIn(email: "customer@demo.test", password: MockData.demoPassword)
        let item = try #require(MockData.menuItems.first { $0.id == "chicken-wings" })
        session.cart.add(item, from: store)
        let previousAddress = session.lastDeliveryAddress
        let order = try await session.checkout(.pickup, deliveryAddress: nil, shownFee: 999)
        #expect(order.isPickup)
        #expect(order.deliveryFee == 0)
        #expect(session.cart.isEmpty)
        #expect(session.lastDeliveryAddress == previousAddress)
    }
}
