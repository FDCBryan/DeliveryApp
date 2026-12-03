import Foundation
import Observation

/// Holds the repositories and the signed-in user. Injected into the view tree with `.environment`.
@Observable
final class AppSession {
    let auth: any AuthRepository
    let stores: any StoreRepository
    let orders: any OrderRepository
    /// True when the demo accounts exist (sample data, or the seeded local emulator).
    /// The real Firebase project has no demo accounts, so their buttons are hidden there.
    let hasDemoAccounts: Bool
    private(set) var user: AppUser?
    /// True until `restore()` has checked for a sign-in from a previous launch.
    private(set) var isRestoring = true
    /// The customer's cart; kept for the session, cleared on sign-out and after checkout.
    var cart = Cart()
    /// Pre-fills the next checkout.
    private(set) var lastDeliveryAddress: Address?
    /// How delivery fees are priced by distance. Loaded from the backend by
    /// `refreshDeliverySettings()`; the standard rates until then.
    private(set) var deliverySettings = DeliverySettings.standard

    init(auth: any AuthRepository, stores: any StoreRepository, orders: any OrderRepository, hasDemoAccounts: Bool = false) {
        self.auth = auth
        self.stores = stores
        self.orders = orders
        self.hasDemoAccounts = hasDemoAccounts
        self.user = auth.currentUser
    }

    /// Picks up a sign-in that survived the last launch (Firebase keeps it on the device).
    func restore() async {
        guard isRestoring else { return }
        if user == nil { user = await auth.restoreSession() }
        isRestoring = false
    }

    func signIn(email: String, password: String) async throws {
        user = try await auth.signIn(email: email, password: password)
    }

    func signUp(name: String, phone: String, email: String, password: String, role: UserRole) async throws {
        user = try await auth.signUp(name: name, phone: phone, email: email, password: password, role: role)
    }

    func signOut() {
        try? auth.signOut()
        user = nil
        cart.clear()
        lastDeliveryAddress = nil
    }

    /// Fetches the current delivery rates. Keeps the last known rates if that fails.
    func refreshDeliverySettings() async {
        if let settings = try? await stores.deliverySettings() {
            deliverySettings = settings
        }
    }

    /// Delivery fee and distance for the cart's store to `address` at the current rates.
    func deliveryQuote(to address: Address) throws(DeliveryQuoteError) -> DeliveryQuote? {
        guard let store = cart.store else { return nil }
        return try DeliveryPricing.quote(from: store, to: address, settings: deliverySettings)
    }

    enum FeeEstimate: Equatable {
        /// The fee to the customer's last pinned location.
        case exact(Int)
        /// No pinned location yet: the lowest possible fee.
        case startingAt(Int)
        case tooFar
    }

    /// What store screens show before checkout: the real fee to the customer's last pinned
    /// location when there is one, otherwise the starting price.
    func deliveryFeeEstimate(for store: Store) -> FeeEstimate {
        if let address = lastDeliveryAddress, address.coordinate != nil {
            switch Result(catching: { () throws(DeliveryQuoteError) in
                try DeliveryPricing.quote(from: store, to: address, settings: deliverySettings)
            }) {
            case let .success(quote): return .exact(quote.fee)
            case .failure(.tooFar): return .tooFar
            case .failure: break
            }
        }
        return .startingAt(deliverySettings.baseFee)
    }

    /// One-line form for store cards, e.g. "₱73", "from ₱49", "Too far".
    func deliveryFeeText(for store: Store) -> String {
        switch deliveryFeeEstimate(for: store) {
        case let .exact(fee): fee == 0 ? "Free" : Money.format(fee)
        case let .startingAt(fee): "from " + Money.format(fee)
        case .tooFar: "Too far"
        }
    }

    /// Places the cart as an order. The cart is cleared only if the order went through.
    /// Rates are re-read first; if the fee is no longer `shownFee` the order isn't placed,
    /// so the customer never pays a fee they didn't see.
    func checkout(deliveryAddress: Address, shownFee: Int) async throws -> Order {
        guard let user, user.role == .customer else { throw OrderError.notAllowed }
        guard let store = cart.store, !cart.isEmpty else { throw OrderError.emptyOrder }
        await refreshDeliverySettings()
        let quote = try DeliveryPricing.quote(from: store, to: deliveryAddress, settings: deliverySettings)
        guard quote.fee == shownFee else { throw DeliveryQuoteError.feeChanged }
        let order = try await orders.placeOrder(
            customer: user, store: store, items: cart.orderItems, deliveryAddress: deliveryAddress, quote: quote,
            storeNote: cart.storeNote
        )
        cart.clear()
        lastDeliveryAddress = deliveryAddress
        return order
    }

    func isFavorite(_ store: Store) -> Bool {
        user?.favoriteStoreIDs?.contains(store.id) ?? false
    }

    /// Hearts or un-hearts a store. Updates right away and puts it back if saving fails.
    func toggleFavorite(_ store: Store) async throws {
        guard var user, user.role == .customer else { throw OrderError.notAllowed }
        let previous = user
        var ids = user.favoriteStoreIDs ?? []
        if let index = ids.firstIndex(of: store.id) {
            ids.remove(at: index)
        } else {
            ids = Array(([store.id] + ids).prefix(AppUser.maxFavorites))
        }
        user.favoriteStoreIDs = ids
        self.user = user
        do {
            try await auth.setFavoriteStores(ids)
        } catch {
            if self.user?.id == previous.id { self.user = previous }
            throw error
        }
    }

    /// Courier claims a placed order. Throws `OrderError.alreadyTaken` if another courier got it first.
    func acceptOrder(id: String) async throws -> Order {
        guard let user, user.role == .courier else { throw OrderError.notAllowed }
        return try await orders.accept(orderID: id, courier: user)
    }

    /// Courier moves their order to picked up or delivered.
    func advanceDelivery(id: String, to status: OrderStatus) async throws -> Order {
        guard let user, user.role == .courier else { throw OrderError.notAllowed }
        return try await orders.updateStatus(orderID: id, to: status, by: user)
    }

    /// Customer cancels their own order; only allowed while it's still `placed`.
    func cancelOrder(id: String) async throws {
        guard let user else { throw OrderError.notAllowed }
        _ = try await orders.updateStatus(orderID: id, to: .cancelled, by: user)
    }

    /// In-memory backend with sample stores, menus, accounts and orders.
    static func mock(signedInAs user: AppUser? = nil) -> AppSession {
        let auth = InMemoryAuthRepository(seed: MockData.accounts, signedIn: user)
        let session = AppSession(
            auth: auth,
            stores: InMemoryStoreRepository(stores: MockData.stores, menuItems: MockData.menuItems),
            orders: InMemoryOrderRepository(seed: MockData.orders()),
            hasDemoAccounts: true
        )
        session.user = user
        session.isRestoring = false
        return session
    }
}
