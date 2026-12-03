import Foundation

/// The app talks to the backend only through these protocols. M1 uses the in-memory
/// versions in Core/Mock; M4 adds Firebase versions with the same behaviour.

protocol AuthRepository: AnyObject {
    var currentUser: AppUser? { get }
    /// Called once at launch: returns the user still signed in from a previous run, if any.
    func restoreSession() async -> AppUser?
    func signIn(email: String, password: String) async throws -> AppUser
    func signUp(name: String, phone: String, email: String, password: String, role: UserRole) async throws -> AppUser
    func signOut() throws
    /// Saves the signed-in user's favourite stores (`AppUser.favoriteStoreIDs`).
    func setFavoriteStores(_ storeIDs: [String]) async throws
    /// Couriers: goes online or offline (`AppUser.isOnline`). Only approved couriers can go online.
    func setOnline(_ isOnline: Bool) async throws
    /// Re-reads the signed-in user's profile, e.g. to see whether an admin has approved them.
    func refreshProfile() async throws -> AppUser
}

protocol StoreRepository: AnyObject {
    func openStores() async throws -> [Store]
    func menu(storeID: String) async throws -> [MenuItem]
    /// Logo image bytes saved by the web portal, or nil if the store has none.
    func logo(storeID: String, version: Int) async throws -> Data?
    /// How delivery fees are priced by distance, set by an admin in the web portal.
    /// `DeliverySettings.standard` until one has been saved.
    func deliverySettings() async throws -> DeliverySettings
}

protocol OrderRepository: AnyObject {
    /// `fulfillment` pickup ignores the address and quote; `scheduledFor` nil means as soon as possible.
    func placeOrder(customer: AppUser, store: Store, items: [OrderItem], deliveryAddress: Address, quote: DeliveryQuote,
                    storeNote: String?, fulfillment: Fulfillment, scheduledFor: Date?) async throws -> Order

    /// Claims a placed order for a courier. Must be atomic: when two couriers accept
    /// the same order, exactly one succeeds and the other gets `OrderError.alreadyTaken`.
    /// A cancelled order throws `OrderError.noLongerAvailable`.
    func accept(orderID: String, courier: AppUser) async throws -> Order

    /// Moves an order along `OrderStatus`; acceptance must go through `accept` instead.
    func updateStatus(orderID: String, to status: OrderStatus, by user: AppUser) async throws -> Order

    /// Live streams: each emits the current value right away, then again on every change.
    /// A stream ends by throwing when it can't load (e.g. offline, missing index, no permission);
    /// screens show the error and offer Retry, which starts a new stream.
    func customerOrders(customerID: String) -> AsyncThrowingStream<[Order], Error>
    func availableOrders() -> AsyncThrowingStream<[Order], Error>
    func courierOrders(courierID: String) -> AsyncThrowingStream<[Order], Error>
    func order(id: String) -> AsyncThrowingStream<Order?, Error>

    // MARK: Live tracking and chat (roadmap Phase 3)

    /// Saves the courier's position on their order. Only the assigned courier, while the
    /// order is accepted or picked up.
    func shareCourierPosition(_ position: CourierPosition, orderID: String) async throws
    /// The courier's latest position, live; nil until they first share it.
    func courierPosition(orderID: String) -> AsyncThrowingStream<CourierPosition?, Error>
    /// The order's chat, oldest first, live.
    func messages(orderID: String) -> AsyncThrowingStream<[ChatMessage], Error>
    /// Sends a message as `sender`, who must be the order's customer or courier, while the chat is open.
    func sendMessage(_ text: String, orderID: String, from sender: AppUser) async throws -> ChatMessage

    // MARK: Reviews (roadmap Phase 4)

    /// Saves the customer's rating of a finished order. Once only: a second one throws `ReviewError.alreadyReviewed`.
    func submitReview(_ review: Review) async throws
    /// The rating left on this order, or nil if there isn't one yet.
    func review(orderID: String) async throws -> Review?
}

extension OrderRepository {
    /// An as-soon-as-possible delivery.
    func placeOrder(customer: AppUser, store: Store, items: [OrderItem], deliveryAddress: Address, quote: DeliveryQuote, storeNote: String?) async throws -> Order {
        try await placeOrder(customer: customer, store: store, items: items, deliveryAddress: deliveryAddress, quote: quote,
                             storeNote: storeNote, fulfillment: .delivery, scheduledFor: nil)
    }
}

/// Sign-up input after trimming and validation; shared by every `AuthRepository`.
nonisolated struct SignUpDetails: Equatable, Sendable {
    let name: String
    let phone: String
    /// Trimmed and lowercased.
    let email: String
    let password: String
    let role: UserRole

    static func validated(name: String, phone: String, email: String, password: String, role: UserRole) throws(AuthError) -> SignUpDetails {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let phone = phone.trimmingCharacters(in: .whitespacesAndNewlines)
        let email = normalizedEmail(email)
        guard !name.isEmpty else { throw .missingField("name") }
        guard !phone.isEmpty else { throw .missingField("phone number") }
        guard email.contains("@") else { throw .missingField("email") }
        guard password.count >= 8 else { throw .weakPassword }
        return SignUpDetails(name: name, phone: phone, email: email, password: password, role: role)
    }

    static func normalizedEmail(_ email: String) -> String {
        email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }
}

nonisolated enum AuthError: Error, Equatable, LocalizedError {
    case invalidCredentials
    case emailInUse
    case missingField(String)
    case weakPassword
    case profileMissing
    case storeAccount
    case network

    var errorDescription: String? {
        switch self {
        case .invalidCredentials: "Wrong email or password."
        case .emailInUse: "An account with this email already exists."
        case let .missingField(name): "Enter your \(name)."
        case .weakPassword: "Use a password of at least 8 characters."
        case .profileMissing: "This account isn't set up. Sign up again or contact support."
        case .storeAccount: "This is a store account. Manage your store and its orders in the DeliveryApp web portal."
        case .network: "Can't reach the server. Check your connection and try again."
        }
    }
}
