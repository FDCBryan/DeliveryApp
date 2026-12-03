import Foundation

// Roadmap Phase 4: scheduled orders, courier earnings and reviews.

/// Time slots a customer can order for, within the store's opening hours.
/// firestore.rules (`scheduledOK`) checks the same window when the order is placed.
nonisolated enum OrderSchedule {
    /// Slots start on the hour and half hour.
    static let slotMinutes = 30
    /// The first slot offered is at least this far ahead, so the store has time to prepare.
    static let firstSlotLead: TimeInterval = 45 * 60
    /// A slot still counts as valid this close to it (the customer may take a few minutes to order).
    static let minimumLead: TimeInterval = 30 * 60
    /// How far ahead customers can order.
    static let maximumLead: TimeInterval = 48 * 3600

    /// Slots from `firstSlotLead` ahead up to `maximumLead`, when the store will be open.
    static func slots(for store: Store, from now: Date) -> [Date] {
        guard store.isOpen else { return [] }
        let step = TimeInterval(slotMinutes * 60)
        // Whole minutes, so 12:15:30 offers 13:00 rather than 13:30.
        let earliest = Date(timeIntervalSince1970: (now.addingTimeInterval(firstSlotLead).timeIntervalSince1970 / 60).rounded(.down) * 60)
        var slot = Date(timeIntervalSince1970: (earliest.timeIntervalSince1970 / step).rounded(.up) * step)
        let last = now.addingTimeInterval(maximumLead)
        var slots: [Date] = []
        while slot <= last {
            if store.isOpen(at: slot) { slots.append(slot) }
            slot = slot.addingTimeInterval(step)
        }
        return slots
    }

    static func isValidSlot(_ slot: Date, at store: Store, now: Date) -> Bool {
        let lead = slot.timeIntervalSince(now)
        return lead >= minimumLead && lead <= maximumLead && store.isOpen(at: slot)
    }

    /// e.g. "Today 18:30", "Tomorrow 12:00", "Fri 5 Dec 12:00" (24-hour, Manila time).
    static func text(for slot: Date, now: Date = .now) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = WeeklyHours.timeZone
        // Built by hand: the hour format style follows the device's 12/24-hour setting.
        let parts = calendar.dateComponents([.hour, .minute], from: slot)
        let time = String(format: "%02d:%02d", parts.hour ?? 0, parts.minute ?? 0)
        if calendar.isDate(slot, inSameDayAs: now) { return "Today \(time)" }
        if let tomorrow = calendar.date(byAdding: .day, value: 1, to: now), calendar.isDate(slot, inSameDayAs: tomorrow) {
            return "Tomorrow \(time)"
        }
        let day = slot.formatted(Date.FormatStyle(timeZone: WeeklyHours.timeZone).weekday(.abbreviated).day().month(.abbreviated))
        return "\(day) \(time)"
    }
}

/// What a courier earned from delivery fees, by day and week (Manila time). Tips join in Phase 7.
nonisolated struct CourierEarnings: Equatable, Sendable {
    nonisolated struct Day: Identifiable, Equatable, Sendable {
        /// Start of the day, Manila time.
        let date: Date
        let deliveries: Int
        let fees: Int
        var id: Date { date }
    }

    let today: Int
    let thisWeek: Int
    let deliveriesThisWeek: Int
    /// Days with at least one delivery, newest first.
    let days: [Day]

    /// Delivered orders count on the day they were delivered (`updatedAt`). Weeks start on Monday.
    init(orders: [Order], courierID: String, now: Date) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = WeeklyHours.timeZone
        calendar.firstWeekday = 2
        let delivered = orders.filter { $0.courierID == courierID && $0.status == .delivered }
        let byDay = Dictionary(grouping: delivered) { calendar.startOfDay(for: $0.updatedAt) }
        days = byDay.map { Day(date: $0.key, deliveries: $0.value.count, fees: $0.value.reduce(0) { $0 + $1.deliveryFee }) }
            .sorted { $0.date > $1.date }
        let startOfToday = calendar.startOfDay(for: now)
        let startOfWeek = calendar.dateInterval(of: .weekOfYear, for: now)?.start ?? startOfToday
        today = days.first { $0.date == startOfToday }?.fees ?? 0
        let week = days.filter { $0.date >= startOfWeek && $0.date <= now }
        thisWeek = week.reduce(0) { $0 + $1.fees }
        deliveriesThisWeek = week.reduce(0) { $0 + $1.deliveries }
    }
}

/// The customer's rating of a finished order: the store, and the courier if there was one.
/// Stored at `reviews/{orderID}`, written once and never changed.
nonisolated struct Review: Identifiable, Codable, Hashable, Sendable {
    /// The order's ID.
    let id: String
    let orderID: String
    let storeID: String
    let storeName: String
    let customerID: String
    let customerName: String
    var courierID: String? = nil
    var courierName: String? = nil
    /// 1–5.
    let storeStars: Int
    /// 1–5; nil when there was no courier (pickup).
    var courierStars: Int? = nil
    var comment: String? = nil
    let createdAt: Date

    static let stars = 1...5
    static let commentLimit = 500

    static func new(for order: Order, by customer: AppUser, storeStars: Int, courierStars: Int?, comment: String, now: Date) throws(ReviewError) -> Review {
        guard customer.id == order.customerID else { throw .notAllowed }
        guard order.status == .delivered else { throw .notFinished }
        guard stars.contains(storeStars) else { throw .missingStars }
        let hasCourier = order.courierID != nil
        if hasCourier {
            guard let courierStars, stars.contains(courierStars) else { throw .missingStars }
        }
        return Review(
            id: order.id, orderID: order.id, storeID: order.storeID, storeName: order.storeName,
            customerID: customer.id, customerName: customer.name,
            courierID: order.courierID, courierName: order.courierName,
            storeStars: storeStars, courierStars: hasCourier ? courierStars : nil,
            comment: Note.clean(comment, limit: commentLimit), createdAt: now
        )
    }
}

nonisolated enum ReviewError: Error, Equatable, LocalizedError {
    case notAllowed
    case notFinished
    case missingStars
    case alreadyReviewed

    var errorDescription: String? {
        switch self {
        case .notAllowed: "Only the customer who placed this order can rate it."
        case .notFinished: "You can rate an order once it's delivered or collected."
        case .missingStars: "Choose 1 to 5 stars."
        case .alreadyReviewed: "You've already rated this order."
        }
    }
}
