import Foundation

/// A copy of the menu item taken when the order is placed, so later menu edits don't change past orders.
nonisolated struct OrderItem: Codable, Hashable, Sendable {
    let menuItemID: String
    let name: String
    /// Item price plus the chosen options, for one unit.
    let unitPrice: Int
    var quantity: Int
    /// Chosen options such as size or add-ons; nil when the item has none.
    var options: [ChosenOption]? = nil
    /// The customer's instructions for this item, e.g. "no onions".
    var note: String? = nil

    var lineTotal: Int { unitPrice * quantity }

    /// e.g. "Large, Extra cheese", or nil without options.
    var optionsText: String? {
        guard let options, !options.isEmpty else { return nil }
        return options.map(\.name).joined(separator: ", ")
    }

    init(menuItemID: String, name: String, unitPrice: Int, quantity: Int, options: [ChosenOption]? = nil, note: String? = nil) {
        self.menuItemID = menuItemID
        self.name = name
        self.unitPrice = unitPrice
        self.quantity = quantity
        self.options = options.flatMap { $0.isEmpty ? nil : $0 }
        self.note = note
    }

    init(_ item: MenuItem, quantity: Int, options: [ChosenOption] = [], note: String? = nil) {
        self.init(menuItemID: item.id, name: item.name, unitPrice: item.unitPrice(with: options),
                  quantity: quantity, options: options, note: note)
    }
}

/// The kitchen's side of an order, at stores that have owners (`Store.hasOwners`).
/// new → preparing → ready, or new → rejected (which also cancels the order).
/// Orders at stores without owners have no store status and skip these steps.
/// firestore.rules (`storeMoving`, `storeRejecting`) enforces the same table.
nonisolated enum StoreStatus: String, Codable, CaseIterable, Sendable {
    case new
    case preparing
    case ready
    case rejected

    var title: String {
        switch self {
        case .new: "Waiting for the store"
        case .preparing: "Preparing"
        case .ready: "Ready for pickup"
        case .rejected: "Declined by the store"
        }
    }
}

/// How the customer gets the order. Pickup orders have no courier or delivery fee; the store
/// marks them collected. Only stores with owners offer pickup, since someone there has to.
nonisolated enum Fulfillment: String, Codable, CaseIterable, Sendable {
    case delivery
    case pickup

    var title: String {
        switch self {
        case .delivery: "Delivery"
        case .pickup: "Pickup"
        }
    }
}

nonisolated struct Order: Identifiable, Codable, Hashable, Sendable {
    let id: String
    let customerID: String
    let customerName: String
    let customerPhone: String
    let storeID: String
    let storeName: String
    let storeAddress: Address
    var courierID: String?
    var courierName: String?
    var courierPhone: String?
    let items: [OrderItem]
    let subtotal: Int
    let deliveryFee: Int
    let total: Int
    /// Straight-line km from store to customer the fee was based on. nil on orders placed
    /// before fees depended on distance.
    var distanceKm: Double? = nil
    let deliveryAddress: Address
    var status: OrderStatus
    /// nil at stores without owners; see `StoreStatus`.
    var storeStatus: StoreStatus? = nil
    /// The customer's note for the store, e.g. "please add extra napkins".
    var storeNote: String? = nil
    /// nil on delivery orders, including every order from before pickup existed.
    var fulfillment: Fulfillment? = nil
    /// A time slot the customer chose for later; nil means as soon as possible.
    var scheduledFor: Date? = nil
    let createdAt: Date
    var updatedAt: Date

    var itemCount: Int { items.reduce(0) { $0 + $1.quantity } }

    var isPickup: Bool { fulfillment == .pickup }

    /// Couriers see and can accept it: a delivery, still placed, unassigned, and confirmed by
    /// the store if it has owners. Scheduled orders also wait for `isDueForCouriers(at:)`.
    var isOfferedToCouriers: Bool {
        !isPickup && status == .placed && courierID == nil && storeStatus != .new && storeStatus != .rejected
    }

    /// How long before a scheduled slot couriers can take the order.
    static let courierLeadTime: TimeInterval = 30 * 60

    /// As-soon-as-possible orders are due at once; scheduled ones from `courierLeadTime` before the slot.
    func isDueForCouriers(at now: Date) -> Bool {
        guard let scheduledFor else { return true }
        return now >= scheduledFor.addingTimeInterval(-Self.courierLeadTime)
    }

    /// "Collected" for a finished pickup, otherwise the status's own title.
    var statusTitle: String {
        isPickup && status == .delivered ? "Collected" : status.title
    }

    /// The courier may pick it up: the store has no owners, or has marked it ready.
    var isReadyForPickup: Bool { storeStatus == nil || storeStatus == .ready }

    /// The customer may still cancel: placed, and the store hasn't started on it.
    var customerCanCancel: Bool {
        status == .placed && (storeStatus == nil || storeStatus == .new)
    }

    /// The steps shown in the order's status timeline, each ticked once it has happened.
    /// Stores with owners add "Preparing" and "Ready for pickup"; a courier may be assigned
    /// before or after the food is ready, so each step is ticked on its own.
    var timeline: [(title: String, isDone: Bool)] {
        if isPickup {
            let collected = status == .delivered
            return [
                (OrderStatus.placed.title, true),
                (StoreStatus.preparing.title, storeStatus == .preparing || storeStatus == .ready || collected),
                (StoreStatus.ready.title, storeStatus == .ready || collected),
                ("Collected", collected),
            ]
        }
        let pickedUp = status == .pickedUp || status == .delivered
        var steps: [(String, Bool)] = [(OrderStatus.placed.title, true)]
        if let storeStatus {
            steps.append((StoreStatus.preparing.title, storeStatus == .preparing || storeStatus == .ready || pickedUp))
        }
        steps.append((OrderStatus.accepted.title, courierID != nil))
        if storeStatus != nil {
            steps.append((StoreStatus.ready.title, storeStatus == .ready || pickedUp))
        }
        steps.append((OrderStatus.pickedUp.title, pickedUp))
        steps.append((OrderStatus.delivered.title, status == .delivered))
        return steps
    }

    /// The order after `courier` claims it. Checks the same rules the backend enforces;
    /// whether the courier already has a delivery is checked by the repository.
    func accepted(by courier: AppUser, at now: Date) throws(OrderError) -> Order {
        guard courier.role == .courier else { throw .notAllowed }
        guard courier.isApproved == true else { throw .courierNotApproved }
        guard courier.isOnline == true else { throw .courierOffline }
        guard courierID == nil else { throw .alreadyTaken }
        guard !isPickup, status == .placed, storeStatus != .rejected else { throw .noLongerAvailable }
        guard storeStatus != .new else { throw .waitingForStore }
        guard isDueForCouriers(at: now) else { throw .scheduledForLater }
        var order = self
        order.courierID = courier.id
        order.courierName = courier.name
        order.courierPhone = courier.phone
        order.status = .accepted
        order.updatedAt = now
        return order
    }

    /// The order after `user` moves it to `next` (picked up, delivered, or cancelled).
    /// Acceptance goes through `accepted(by:at:)` instead.
    func moved(to next: OrderStatus, by user: AppUser, at now: Date) throws(OrderError) -> Order {
        switch user.role {
        case .customer: guard customerID == user.id else { throw .notAllowed }
        case .courier: guard courierID == user.id else { throw .notAllowed }
        }
        guard next != .accepted, status.canTransition(to: next, by: user.role) else {
            throw .invalidTransition(from: status, to: next)
        }
        if next == .pickedUp, !isReadyForPickup { throw .notReadyForPickup }
        if next == .cancelled, !customerCanCancel { throw .storeAlreadyPreparing }
        var order = self
        order.status = next
        order.updatedAt = now
        return order
    }

    /// The next status this courier can move the order to, or nil if there's nothing for them to do:
    /// accept an unassigned placed order, then picked up, then delivered (their own orders only).
    func nextCourierStep(for courierID: String) -> OrderStatus? {
        if isPickup { return nil }
        return switch status {
        case .placed where self.courierID == nil: .accepted
        case .accepted where self.courierID == courierID: .pickedUp
        case .pickedUp where self.courierID == courierID: .delivered
        default: nil
        }
    }

    /// Builds a new order, validating the input and computing the totals.
    static func new(
        id: String,
        customer: AppUser,
        store: Store,
        items: [OrderItem],
        deliveryAddress: Address,
        quote: DeliveryQuote,
        storeNote: String? = nil,
        fulfillment: Fulfillment = .delivery,
        scheduledFor: Date? = nil,
        now: Date
    ) throws(OrderError) -> Order {
        guard customer.role == .customer else { throw .notAllowed }
        if let scheduledFor {
            guard OrderSchedule.isValidSlot(scheduledFor, at: store, now: now) else { throw .slotUnavailable }
        } else {
            guard store.isOpen(at: now) else { throw .storeClosed }
        }
        guard !items.isEmpty, items.allSatisfy({ $0.quantity > 0 }) else { throw .emptyOrder }
        let isPickup = fulfillment == .pickup
        if isPickup {
            guard store.hasOwners else { throw .pickupUnavailable }
        } else {
            guard !deliveryAddress.line.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw .missingAddress
            }
        }
        // Pickup: no fee, and the "delivery address" is the store itself.
        let quote = isPickup ? DeliveryQuote(distanceKm: 0, fee: 0) : quote
        let deliveryAddress = isPickup ? store.address : deliveryAddress
        let subtotal = items.reduce(0) { $0 + $1.lineTotal }
        return Order(
            id: id,
            customerID: customer.id,
            customerName: customer.name,
            customerPhone: customer.phone,
            storeID: store.id,
            storeName: store.name,
            storeAddress: store.address,
            courierID: nil,
            courierName: nil,
            courierPhone: nil,
            items: items,
            subtotal: subtotal,
            deliveryFee: quote.fee,
            total: subtotal + quote.fee,
            distanceKm: quote.distanceKm,
            deliveryAddress: deliveryAddress,
            status: .placed,
            storeStatus: store.hasOwners ? .new : nil,
            storeNote: storeNote.flatMap { Note.clean($0, limit: Note.orderLimit) },
            fulfillment: isPickup ? .pickup : nil,
            scheduledFor: scheduledFor,
            createdAt: now,
            updatedAt: now
        )
    }
}

nonisolated enum OrderError: Error, Equatable, LocalizedError {
    case notFound
    case notAllowed
    case storeClosed
    case emptyOrder
    case missingAddress
    case alreadyTaken
    case noLongerAvailable
    case courierBusy
    case waitingForStore
    case notReadyForPickup
    case storeAlreadyPreparing
    case courierNotApproved
    case courierOffline
    case scheduledForLater
    case slotUnavailable
    case pickupUnavailable
    case invalidTransition(from: OrderStatus, to: OrderStatus)

    var errorDescription: String? {
        switch self {
        case .notFound: "This order no longer exists."
        case .notAllowed: "You can't change this order."
        case .storeClosed: "This store is closed right now."
        case .emptyOrder: "Add at least one item."
        case .missingAddress: "Enter a delivery address."
        case .alreadyTaken: "Another courier already took this order."
        case .noLongerAvailable: "This order is no longer available."
        case .courierBusy: "Finish your current delivery first."
        case .waitingForStore: "The store hasn't confirmed this order yet."
        case .notReadyForPickup: "The store hasn't marked this order ready yet."
        case .storeAlreadyPreparing: "The store has started preparing this order, so it can't be cancelled."
        case .courierNotApproved: "Your courier account is waiting for approval."
        case .courierOffline: "Go online to accept orders."
        case .scheduledForLater: "This order is scheduled for later. It opens to couriers 30 minutes before."
        case .slotUnavailable: "That time is no longer available. Choose another."
        case .pickupUnavailable: "This store doesn't offer pickup."
        case let .invalidTransition(from, to): "An order can't go from \(from.title) to \(to.title)."
        }
    }
}
