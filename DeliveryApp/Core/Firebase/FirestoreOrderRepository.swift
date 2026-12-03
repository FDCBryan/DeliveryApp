import FirebaseFirestore
import Foundation

/// Orders in `orders/{orderID}`, updated live with snapshot listeners.
///
/// Accepting and status changes run in Firestore transactions: the order is re-read
/// inside the transaction, so when two couriers accept at once exactly one wins
/// (the other gets `OrderError.alreadyTaken`). The checks are `Order.accepted(by:at:)` and
/// `Order.moved(to:by:at:)`, the same ones the in-memory backend uses; `firestore.rules`
/// enforces them on the server.
final class FirestoreOrderRepository: OrderRepository {
    private let db: Firestore
    private let orders: CollectionReference
    private let users: CollectionReference

    init(db: Firestore) {
        self.db = db
        self.orders = db.collection(FirestorePath.orders)
        self.users = db.collection(FirestorePath.users)
    }

    // MARK: Commands

    func placeOrder(customer: AppUser, store: Store, items: [OrderItem], deliveryAddress: Address, quote: DeliveryQuote,
                    storeNote: String?, fulfillment: Fulfillment, scheduledFor: Date?) async throws -> Order {
        let ref = orders.document()
        let order = try Order.new(
            id: ref.documentID, customer: customer, store: store, items: items,
            deliveryAddress: deliveryAddress, quote: quote, storeNote: storeNote,
            fulfillment: fulfillment, scheduledFor: scheduledFor, now: Date()
        )
        try await ref.setData(FirestoreCoding.encode(order))
        return order
    }

    func accept(orderID: String, courier: AppUser) async throws -> Order {
        guard courier.role == .courier else { throw OrderError.notAllowed }
        return try await runOrderTransaction(
            Self.acceptBlock(orderRef: orders.document(orderID), courierRef: users.document(courier.id), courier: courier)
        )
    }

    func updateStatus(orderID: String, to status: OrderStatus, by user: AppUser) async throws -> Order {
        try await runOrderTransaction(
            Self.statusBlock(orderRef: orders.document(orderID), usersRef: users, status: status, user: user)
        )
    }

    func shareCourierPosition(_ position: CourierPosition, orderID: String) async throws {
        try await trackingRef(orderID).setData(FirestoreCoding.encode(position))
    }

    func sendMessage(_ text: String, orderID: String, from sender: AppUser) async throws -> ChatMessage {
        let snapshot = try await orders.document(orderID).getDocument()
        guard let order = try FirestoreCoding.decode(Order.self, from: snapshot) else { throw OrderError.notFound }
        let ref = orders.document(orderID).collection(FirestorePath.messages).document()
        let message = try InMemoryOrderRepository.newMessage(text, in: order, from: sender, id: ref.documentID, at: Date())
        try await ref.setData(FirestoreCoding.encode(message))
        return message
    }

    /// `reviews/{orderID}`, created once. The rules refuse a second write, which is reported
    /// as `ReviewError.alreadyReviewed` when a review is already there.
    func submitReview(_ review: Review) async throws {
        let ref = db.collection(FirestorePath.reviews).document(review.orderID)
        do {
            try await ref.setData(FirestoreCoding.encode(review))
        } catch {
            if (try? await self.review(orderID: review.orderID)) != nil { throw ReviewError.alreadyReviewed }
            throw error
        }
    }

    func review(orderID: String) async throws -> Review? {
        let snapshot = try await db.collection(FirestorePath.reviews).document(orderID).getDocument()
        return try FirestoreCoding.decode(Review.self, from: snapshot)
    }

    private func trackingRef(_ orderID: String) -> DocumentReference {
        orders.document(orderID).collection(FirestorePath.tracking).document(FirestorePath.courierTracking)
    }

    // MARK: Streams

    func courierPosition(orderID: String) -> AsyncThrowingStream<CourierPosition?, Error> {
        AsyncThrowingStream(bufferingPolicy: .bufferingNewest(1)) { continuation in
            let registration = trackingRef(orderID).addSnapshotListener { snapshot, error in
                if let error {
                    Self.log(error, "tracking \(orderID)")
                    continuation.finish(throwing: BackendError(error))
                    return
                }
                guard let data = snapshot?.data() else {
                    continuation.yield(nil)
                    return
                }
                continuation.yield(try? Firestore.Decoder().decode(CourierPosition.self, from: data))
            }
            let handle = ListenerHandle(registration)
            continuation.onTermination = { _ in handle.remove() }
        }
    }

    func messages(orderID: String) -> AsyncThrowingStream<[ChatMessage], Error> {
        AsyncThrowingStream(bufferingPolicy: .bufferingNewest(1)) { continuation in
            let query = orders.document(orderID).collection(FirestorePath.messages).order(by: "sentAt")
            let registration = query.addSnapshotListener { snapshot, error in
                if let error {
                    Self.log(error, "messages \(orderID)")
                    continuation.finish(throwing: BackendError(error))
                    return
                }
                guard let snapshot else { return }
                continuation.yield(FirestoreCoding.decodeAll(ChatMessage.self, from: snapshot.documents))
            }
            let handle = ListenerHandle(registration)
            continuation.onTermination = { _ in handle.remove() }
        }
    }

    func customerOrders(customerID: String) -> AsyncThrowingStream<[Order], Error> {
        listen(orders.whereField("customerID", isEqualTo: customerID).order(by: "createdAt", descending: true))
    }

    /// Placed orders, minus those still waiting for their store to confirm. That last part is
    /// filtered here rather than in the query, so it needs no extra index (and the rules let
    /// couriers read every placed order anyway).
    func availableOrders() -> AsyncThrowingStream<[Order], Error> {
        listen(orders.whereField("status", isEqualTo: OrderStatus.placed.rawValue).order(by: "createdAt"),
               keeping: \.isOfferedToCouriers)
    }

    func courierOrders(courierID: String) -> AsyncThrowingStream<[Order], Error> {
        listen(orders.whereField("courierID", isEqualTo: courierID).order(by: "updatedAt", descending: true))
    }

    func order(id: String) -> AsyncThrowingStream<Order?, Error> {
        AsyncThrowingStream(bufferingPolicy: .bufferingNewest(1)) { continuation in
            let registration = orders.document(id).addSnapshotListener { snapshot, error in
                if let error {
                    Self.log(error, "order \(id)")
                    continuation.finish(throwing: BackendError(error))
                    return
                }
                guard let snapshot else { return }
                continuation.yield(try? FirestoreCoding.decode(Order.self, from: snapshot))
            }
            let handle = ListenerHandle(registration)
            continuation.onTermination = { _ in handle.remove() }
        }
    }

    // MARK: Private

    private func listen(_ query: Query, keeping isIncluded: @escaping @Sendable (Order) -> Bool = { _ in true }) -> AsyncThrowingStream<[Order], Error> {
        AsyncThrowingStream(bufferingPolicy: .bufferingNewest(1)) { continuation in
            let registration = query.addSnapshotListener { snapshot, error in
                // Firestore stops a listener after an error, so end the stream and let the
                // screen offer Retry. A missing index's "create it here" link goes to the log.
                if let error {
                    Self.log(error, "order query")
                    continuation.finish(throwing: BackendError(error))
                    return
                }
                guard let snapshot else { return }
                continuation.yield(FirestoreCoding.decodeAll(Order.self, from: snapshot.documents).filter(isIncluded))
            }
            let handle = ListenerHandle(registration)
            continuation.onTermination = { _ in handle.remove() }
        }
    }

    /// Runs a transaction block and rethrows the app's own error (e.g. `OrderError.alreadyTaken`)
    /// rather than the NSError Firestore wraps it in.
    private func runOrderTransaction(_ block: TransactionBlock) async throws -> Order {
        do {
            let result = try await db.runTransaction(block.body)
            guard let order = result as? Order else { throw OrderError.notFound }
            return order
        } catch {
            throw block.failure.error ?? error
        }
    }

    nonisolated private static func log(_ error: Error, _ context: String) {
        #if DEBUG
        print("Firestore listener (\(context)) failed: \(error.localizedDescription)")
        #endif
    }
}

// MARK: - Transaction bodies

/// Built outside the main actor: Firestore runs transaction bodies on its own queue.
private extension FirestoreOrderRepository {
    struct TransactionBlock {
        let body: (Transaction, NSErrorPointer) -> sending Any?
        let failure: FailureBox
    }

    nonisolated final class FailureBox: @unchecked Sendable {
        var error: Error?
    }

    /// The only order fields each step may change. firestore.rules enforces the same lists
    /// (`accepting()` and `advancing()` / `cancelling()`), so keep them in step.
    nonisolated static let acceptFields = ["status", "courierID", "courierName", "courierPhone", "updatedAt"]
    nonisolated static let statusFields = ["status", "updatedAt"]

    /// Just `keys` from the encoded order, for `updateData`. Re-saving the whole order
    /// isn't safe: `createdAt` comes back from `Date` a microsecond off, and the rules
    /// reject any write that touches a field outside the step's list.
    nonisolated static func changedFields(_ keys: [String], of order: Order) throws -> [String: Any] {
        try FirestoreCoding.encode(order).filter { keys.contains($0.key) }
    }

    nonisolated static func acceptBlock(orderRef: DocumentReference, courierRef: DocumentReference, courier: AppUser) -> TransactionBlock {
        let failure = FailureBox()
        let body: (Transaction, NSErrorPointer) -> sending Any? = { transaction, errorPointer in
            failure.error = nil
            do {
                guard let order = try FirestoreCoding.decode(Order.self, from: transaction.getDocument(orderRef)) else {
                    throw OrderError.notFound
                }
                let accepted = try order.accepted(by: courier, at: Date())
                let active = try transaction.getDocument(courierRef).get(FirestorePath.activeOrderID) as? String
                if let active, !active.isEmpty, active != order.id { throw OrderError.courierBusy }

                transaction.updateData(try Self.changedFields(Self.acceptFields, of: accepted), forDocument: orderRef)
                transaction.setData([FirestorePath.activeOrderID: order.id], forDocument: courierRef, merge: true)
                return accepted
            } catch {
                failure.error = error
                errorPointer?.pointee = error as NSError
                return nil
            }
        }
        return TransactionBlock(body: body, failure: failure)
    }

    nonisolated static func statusBlock(orderRef: DocumentReference, usersRef: CollectionReference, status: OrderStatus, user: AppUser) -> TransactionBlock {
        let failure = FailureBox()
        let body: (Transaction, NSErrorPointer) -> sending Any? = { transaction, errorPointer in
            failure.error = nil
            do {
                guard let order = try FirestoreCoding.decode(Order.self, from: transaction.getDocument(orderRef)) else {
                    throw OrderError.notFound
                }
                let moved = try order.moved(to: status, by: user, at: Date())
                transaction.updateData(try Self.changedFields(Self.statusFields, of: moved), forDocument: orderRef)
                // A finished delivery frees the courier for the next order.
                if user.role == .courier, !moved.status.isActive {
                    transaction.setData([FirestorePath.activeOrderID: FieldValue.delete()],
                                        forDocument: usersRef.document(user.id), merge: true)
                }
                return moved
            } catch {
                failure.error = error
                errorPointer?.pointee = error as NSError
                return nil
            }
        }
        return TransactionBlock(body: body, failure: failure)
    }
}
