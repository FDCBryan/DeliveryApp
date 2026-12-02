import Foundation
import Testing
@testable import DeliveryApp

/// Orders at stores with owners: the store confirms (preparing), then marks the order ready,
/// and couriers fit around those steps. firestore.rules enforces the same table; see
/// firebase/rules-tests/owners.test.ts.
struct StoreOwnerFlowTests {
    static let ownedStore = Store(id: "store-owned", name: "Owned Grill",
                                  address: Fixture.store.address, isOpen: true, ownerIDs: ["owner-1"])

    private func placed(storeStatus: StoreStatus?) throws -> Order {
        var order = try Order.new(id: "o1", customer: Fixture.customer, store: Self.ownedStore, items: Fixture.items,
                                  deliveryAddress: Fixture.address, quote: Fixture.quote, now: Fixture.now)
        order.storeStatus = storeStatus
        return order
    }

    @Test func orderAtStoreWithOwnersStartsWaitingForTheStore() throws {
        let order = try Order.new(id: "o1", customer: Fixture.customer, store: Self.ownedStore, items: Fixture.items,
                                  deliveryAddress: Fixture.address, quote: Fixture.quote, now: Fixture.now)
        #expect(order.storeStatus == .new)
        #expect(!order.isOfferedToCouriers)
    }

    @Test func orderAtStoreWithoutOwnersSkipsTheStoreSteps() throws {
        let order = try Order.new(id: "o1", customer: Fixture.customer, store: Fixture.store, items: Fixture.items,
                                  deliveryAddress: Fixture.address, quote: Fixture.quote, now: Fixture.now)
        #expect(order.storeStatus == nil)
        #expect(order.isOfferedToCouriers)
        #expect(order.isReadyForPickup)
    }

    @Test func couriersWaitForTheStoreToConfirm() throws {
        #expect(throws: OrderError.waitingForStore) {
            try placed(storeStatus: .new).accepted(by: Fixture.courier, at: Fixture.now)
        }
        let accepted = try placed(storeStatus: .preparing).accepted(by: Fixture.courier, at: Fixture.now)
        #expect(accepted.status == .accepted)
        #expect(accepted.storeStatus == .preparing)
    }

    @Test func aRejectedOrderCannotBeAccepted() throws {
        var order = try placed(storeStatus: .rejected)
        order.status = .cancelled
        #expect(throws: OrderError.noLongerAvailable) {
            try order.accepted(by: Fixture.courier, at: Fixture.now)
        }
    }

    @Test func pickupWaitsUntilTheStoreMarksItReady() throws {
        let accepted = try placed(storeStatus: .preparing).accepted(by: Fixture.courier, at: Fixture.now)
        #expect(throws: OrderError.notReadyForPickup) {
            try accepted.moved(to: .pickedUp, by: Fixture.courier, at: Fixture.now)
        }
        var ready = accepted
        ready.storeStatus = .ready
        #expect(try ready.moved(to: .pickedUp, by: Fixture.courier, at: Fixture.now).status == .pickedUp)
    }

    @Test func customerCanCancelOnlyBeforeTheStoreStarts() throws {
        #expect(try placed(storeStatus: .new).moved(to: .cancelled, by: Fixture.customer, at: Fixture.now).status == .cancelled)
        #expect(throws: OrderError.storeAlreadyPreparing) {
            try placed(storeStatus: .preparing).moved(to: .cancelled, by: Fixture.customer, at: Fixture.now)
        }
    }

    @Test func availableListHidesOrdersTheStoreHasNotConfirmed() async throws {
        let waiting = try placed(storeStatus: .new)
        var confirmed = try Order.new(id: "o2", customer: Fixture.customer, store: Self.ownedStore, items: Fixture.items,
                                      deliveryAddress: Fixture.address, quote: Fixture.quote, now: Fixture.now)
        confirmed.storeStatus = .preparing
        let repo = InMemoryOrderRepository(seed: [waiting, confirmed], now: { Fixture.now })

        var stream = repo.availableOrders().makeAsyncIterator()
        let available = try await stream.next()
        #expect(available?.map(\.id) == ["o2"])
    }

    @Test func timelineAddsTheStoreSteps() throws {
        var order = try placed(storeStatus: .preparing)
        #expect(order.timeline.map(\.title) == ["Placed", "Preparing", "Courier assigned", "Ready for pickup", "Picked up", "Delivered"])
        #expect(order.timeline.map(\.isDone) == [true, true, false, false, false, false])

        order = try order.accepted(by: Fixture.courier, at: Fixture.now)
        order.storeStatus = .ready
        #expect(order.timeline.map(\.isDone) == [true, true, true, true, false, false])
    }

    @Test func timelineWithoutOwnersIsUnchanged() throws {
        let order = try Order.new(id: "o1", customer: Fixture.customer, store: Fixture.store, items: Fixture.items,
                                  deliveryAddress: Fixture.address, quote: Fixture.quote, now: Fixture.now)
        #expect(order.timeline.map(\.title) == ["Placed", "Courier assigned", "Picked up", "Delivered"])
    }
}

/// Fixture.now is Friday 16:00 in Manila (ISO weekday 5, minute 960).
struct WeeklyHoursTests {
    private let friday = 5

    @Test func readsManilaWeekdayAndTime() {
        let parts = WeeklyHours.weekdayAndMinute(of: Fixture.now)
        #expect(parts.weekday == friday)
        #expect(parts.minute == 16 * 60)
    }

    @Test func openInsideARangeOnly() {
        let hours = WeeklyHours(days: [friday: [.init(open: 10 * 60, close: 21 * 60)]])
        #expect(hours.isOpen(at: Fixture.now))
        #expect(!hours.isOpen(at: Fixture.now.addingTimeInterval(6 * 3600))) // 22:00
        #expect(!WeeklyHours(days: [friday: [.init(open: 10 * 60, close: 16 * 60)]]).isOpen(at: Fixture.now)) // closes at 16:00
    }

    @Test func secondRangeCountsButNotAThird() {
        let lunchBreak = WeeklyHours(days: [friday: [.init(open: 600, close: 840), .init(open: 900, close: 1260)]])
        #expect(lunchBreak.isOpen(at: Fixture.now))
        let three = WeeklyHours(days: [friday: [.init(open: 0, close: 1), .init(open: 1, close: 2), .init(open: 900, close: 1260)]])
        #expect(!three.isOpen(at: Fixture.now))
    }

    @Test func missingDayIsClosed() {
        #expect(!WeeklyHours(days: [1: [.init(open: 0, close: 1440)]]).isOpen(at: Fixture.now))
    }

    @Test func nextOpeningLaterToday() {
        let hours = WeeklyHours(days: [friday: [.init(open: 17 * 60, close: 22 * 60)]])
        #expect(hours.nextOpening(after: Fixture.now) == Fixture.now.addingTimeInterval(3600))
        #expect(hours.nextOpeningText(after: Fixture.now) == "Opens at 17:00")
    }

    @Test func nextOpeningOnALaterDay() {
        let monday = WeeklyHours(days: [1: [.init(open: 9 * 60, close: 17 * 60)]])
        #expect(monday.nextOpeningText(after: Fixture.now) == "Opens Mon 09:00")
        #expect(WeeklyHours(days: [:]).nextOpening(after: Fixture.now) == nil)
    }

    @Test func storeClosedText() {
        var store = Fixture.store
        #expect(store.closedText(at: Fixture.now) == nil)
        store.hours = WeeklyHours(days: [friday: [.init(open: 17 * 60, close: 22 * 60)]])
        #expect(!store.isOpen(at: Fixture.now))
        #expect(store.closedText(at: Fixture.now) == "Closed · Opens at 17:00")
        store.isOpen = false
        #expect(store.closedText(at: Fixture.now) == "Closed")
    }

    @Test func ordersOutsideHoursAreRefused() {
        var store = Fixture.store
        store.hours = WeeklyHours(days: [friday: [.init(open: 17 * 60, close: 22 * 60)]])
        #expect(throws: OrderError.storeClosed) {
            try Order.new(id: "o", customer: Fixture.customer, store: store, items: Fixture.items,
                          deliveryAddress: Fixture.address, quote: Fixture.quote, now: Fixture.now)
        }
    }

    @Test func encodesWithStringDayKeysLikeTheRulesExpect() throws {
        let hours = WeeklyHours(days: [friday: [.init(open: 600, close: 1260)]])
        let data = try JSONEncoder().encode(hours)
        let json = try JSONSerialization.jsonObject(with: data) as? [String: [[String: Int]]]
        #expect(json == ["5": [["open": 600, "close": 1260]]])
        #expect(try JSONDecoder().decode(WeeklyHours.self, from: data) == hours)
    }
}
