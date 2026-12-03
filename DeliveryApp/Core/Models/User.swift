import Foundation

nonisolated enum UserRole: String, Codable, CaseIterable, Sendable {
    case customer
    case courier

    var title: String {
        switch self {
        case .customer: "Customer"
        case .courier: "Courier"
        }
    }
}

nonisolated struct AppUser: Identifiable, Codable, Hashable, Sendable {
    let id: String
    /// Fixed at sign-up; the backend rules must reject later changes.
    let role: UserRole
    var name: String
    var phone: String
    /// Stores the customer hearted, newest first. Stored on `users/{uid}`; nil until the first one.
    var favoriteStoreIDs: [String]? = nil
    /// Couriers: set by an admin in the web portal. Until then the courier can't go online.
    /// Only admins can change it (firestore.rules).
    var isApproved: Bool? = nil
    /// Couriers: taking orders right now. Only approved couriers can go online, and only
    /// online couriers see and accept waiting orders.
    var isOnline: Bool? = nil

    static let maxFavorites = 50

    /// An approved courier who has switched to online.
    var canTakeOrders: Bool { role == .courier && isApproved == true && isOnline == true }
}
