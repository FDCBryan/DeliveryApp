import Foundation

/// Mock order backend for M1–M3. Runs on the main actor, and no method suspends
/// between checking and writing, so `accept` is atomic the way a Firestore
/// transaction will be in M4.
final class InMemoryOrderRepository: OrderRepository {
    private var orders: [String: Order]
    private var positions: [String: CourierPosition] = [:]
    private var chats: [String: [ChatMessage]] = [:]
    private var reviews: [String: Review] = [:]
    private var observers: [UUID: () -> Void] = [:]
    private let now: () -> Date
    private let makeID: () -> String

    init(
        seed: [Order] = [],
        now: @escaping () -> Date = { Date() },
        makeID: @escaping () -> String = { UUID().uuidString }
    ) {
        self.orders = Dictionary(uniqueKeysWithValues: seed.map { ($0.id, $0) })
        self.now = now
        self.makeID = makeID
    }

    // MARK: Commands

    func placeOrder(customer: AppUser, store: Store, items: [OrderItem], deliveryAddress: Address, quote: DeliveryQuote,
                    storeNote: String?, fulfillment: Fulfillment, scheduledFor: Date?) async throws -> Order {
        let order = try Order.new(
            id: makeID(), customer: customer, store: store, items: items,
            deliveryAddress: deliveryAddress, quote: quote, storeNote: storeNote,
            fulfillment: fulfillment, scheduledFor: scheduledFor, now: now()
        )
        save(order)
        return order
    }

    func accept(orderID: String, courier: AppUser) async throws -> Order {
        guard courier.role == .courier else { throw OrderError.notAllowed }
        guard let order = orders[orderID] else { throw OrderError.notFound }
        let accepted = try order.accepted(by: courier, at: now())
        let hasActiveDelivery = orders.values.contains { $0.courierID == courier.id && $0.status.isActive }
        guard !hasActiveDelivery else { throw OrderError.courierBusy }
        save(accepted)
        return accepted
    }

    func updateStatus(orderID: String, to status: OrderStatus, by user: AppUser) async throws -> Order {
        guard let order = orders[orderID] else { throw OrderError.notFound }
        let moved = try order.moved(to: status, by: user, at: now())
        save(moved)
        return moved
    }

    func shareCourierPosition(_ position: CourierPosition, orderID: String) async throws {
        guard let order = orders[orderID] else { throw OrderError.notFound }
        guard order.isBeingTracked else { throw ChatError.closed }
        positions[orderID] = position
        notifyAll()
    }

    func sendMessage(_ text: String, orderID: String, from sender: AppUser) async throws -> ChatMessage {
        guard let order = orders[orderID] else { throw OrderError.notFound }
        let message = try Self.newMessage(text, in: order, from: sender, id: makeID(), at: now())
        chats[orderID, default: []].append(message)
        notifyAll()
        return message
    }

    /// Checks who may send and when, shared with the Firestore backend.
    nonisolated static func newMessage(_ text: String, in order: Order, from sender: AppUser, id: String, at now: Date) throws(ChatError) -> ChatMessage {
        guard order.isParticipant(sender.id) else { throw .notAllowed }
        guard order.chatIsOpen else { throw .closed }
        guard let text = ChatMessage.clean(text) else { throw .empty }
        return ChatMessage(id: id, senderID: sender.id, senderName: sender.name, text: text, sentAt: now)
    }

    func submitReview(_ review: Review) async throws {
        guard let order = orders[review.orderID] else { throw OrderError.notFound }
        guard order.customerID == review.customerID else { throw ReviewError.notAllowed }
        guard order.status == .delivered else { throw ReviewError.notFinished }
        guard reviews[review.orderID] == nil else { throw ReviewError.alreadyReviewed }
        reviews[review.orderID] = review
    }

    func review(orderID: String) async throws -> Review? {
        reviews[orderID]
    }

    // MARK: Streams

    func courierPosition(orderID: String) -> AsyncThrowingStream<CourierPosition?, Error> {
        stream { repo in repo.positions[orderID] }
    }

    func messages(orderID: String) -> AsyncThrowingStream<[ChatMessage], Error> {
        stream { repo in repo.chats[orderID] ?? [] }
    }

    func customerOrders(customerID: String) -> AsyncThrowingStream<[Order], Error> {
        stream { repo in
            repo.orders.values.filter { $0.customerID == customerID }.sorted { $0.createdAt > $1.createdAt }
        }
    }

    /// Scheduled orders are filtered by time on screen (`Order.isDueForCouriers`), since
    /// that changes without the order changing.
    func availableOrders() -> AsyncThrowingStream<[Order], Error> {
        stream { repo in
            repo.orders.values.filter(\.isOfferedToCouriers).sorted { $0.createdAt < $1.createdAt }
        }
    }

    func courierOrders(courierID: String) -> AsyncThrowingStream<[Order], Error> {
        stream { repo in
            repo.orders.values.filter { $0.courierID == courierID }.sorted { $0.updatedAt > $1.updatedAt }
        }
    }

    func order(id: String) -> AsyncThrowingStream<Order?, Error> {
        stream { repo in repo.orders[id] }
    }

    // MARK: Private

    private func save(_ order: Order) {
        orders[order.id] = order
        notifyAll()
    }

    private func notifyAll() {
        for notify in observers.values { notify() }
    }

    /// Never throws: in-memory data can't fail to load.
    private func stream<Value: Sendable>(_ select: @escaping (InMemoryOrderRepository) -> Value) -> AsyncThrowingStream<Value, Error> {
        AsyncThrowingStream(bufferingPolicy: .bufferingNewest(1)) { continuation in
            let id = UUID()
            observers[id] = { [weak self] in
                guard let self else { return }
                continuation.yield(select(self))
            }
            continuation.yield(select(self))
            continuation.onTermination = { [weak self] _ in
                guard let self else { return }
                Task { @MainActor in self.observers[id] = nil }
            }
        }
    }
}
