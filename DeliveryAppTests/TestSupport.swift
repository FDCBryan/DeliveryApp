import Foundation
@testable import DeliveryApp

enum Fixture {
    static let now = Date(timeIntervalSince1970: 1_800_000_000)

    static let customer = AppUser(id: "cust-1", role: .customer, name: "Test Customer", phone: "555-1000")
    static let otherCustomer = AppUser(id: "cust-2", role: .customer, name: "Other Customer", phone: "555-1001")
    static let courier = AppUser(id: "cour-1", role: .courier, name: "Test Courier", phone: "555-2000", isApproved: true, isOnline: true)
    static let otherCourier = AppUser(id: "cour-2", role: .courier, name: "Other Courier", phone: "555-2001", isApproved: true, isOnline: true)

    static let store = Store(id: "store-1", name: "Test Store",
                             address: Address(line: "1 Store St", latitude: 14.5547, longitude: 121.0244), isOpen: true)
    static let closedStore = Store(id: "store-2", name: "Closed Store",
                                   address: Address(line: "2 Store St", latitude: 14.5600, longitude: 121.0300), isOpen: false)

    static let items = [
        OrderItem(menuItemID: "a", name: "Item A", unitPrice: 1000, quantity: 2),
        OrderItem(menuItemID: "b", name: "Item B", unitPrice: 350, quantity: 1),
    ]

    /// About 3.1 km from `store`.
    static let address = Address(line: "9 Home Rd", latitude: 14.5701, longitude: 121.0485)
    static let quote = DeliveryQuote(distanceKm: 3.11, fee: 5100)

    static func repository() -> InMemoryOrderRepository {
        var next = 0
        return InMemoryOrderRepository(now: { now }, makeID: {
            next += 1
            return "order-\(next)"
        })
    }
}
