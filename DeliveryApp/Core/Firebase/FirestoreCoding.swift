import FirebaseFirestore
import Foundation

/// Collection names, in one place so the app, rules and seed script agree.
nonisolated enum FirestorePath {
    static let users = "users"
    static let stores = "stores"
    static let menu = "menu"
    static let orders = "orders"
    /// storeLogos/{storeID}: { image: bytes (≤ 200 KB), contentType, version }
    static let storeLogos = "storeLogos"
    /// config/delivery: `DeliverySettings`, written by admins in the web portal.
    static let config = "config"
    static let deliverySettings = "delivery"
    /// Field on `users/{uid}` holding the courier's current delivery, written in the
    /// same transaction that accepts an order, so a courier can't hold two at once.
    static let activeOrderID = "activeOrderID"
    /// `users/{uid}.role` of accounts that run a store in the web portal (not a `UserRole`).
    static let storeOwnerRole = "storeOwner"
    /// Field on `users/{uid}`: the customer's favourite store IDs.
    static let favoriteStoreIDs = "favoriteStoreIDs"
    /// orders/{id}/tracking/courier: `CourierPosition`, written by the assigned courier.
    static let tracking = "tracking"
    static let courierTracking = "courier"
    /// orders/{id}/messages/{messageID}: `ChatMessage` between the customer and courier.
    static let messages = "messages"
    /// Field on `users/{uid}`: the courier is taking orders. `isApproved` is set by admins only.
    static let isOnline = "isOnline"
    /// reviews/{orderID}: `Review`, written once by the order's customer.
    static let reviews = "reviews"
}

/// Converts the app's Codable models to and from Firestore documents.
/// Every document also stores its own `id`; on read, the document ID wins.
nonisolated enum FirestoreCoding {
    static func encode<T: Encodable>(_ value: T) throws -> [String: Any] {
        try Firestore.Encoder().encode(value)
    }

    static func decode<T: Decodable>(_ type: T.Type, from data: [String: Any], id: String) throws -> T {
        var data = data
        data["id"] = id
        return try Firestore.Decoder().decode(T.self, from: data)
    }

    /// nil when the document doesn't exist.
    static func decode<T: Decodable>(_ type: T.Type, from snapshot: DocumentSnapshot) throws -> T? {
        guard let data = snapshot.data() else { return nil }
        return try decode(T.self, from: data, id: snapshot.documentID)
    }

    /// Decodes every document, skipping (and logging in Debug) any that don't match the model.
    static func decodeAll<T: Decodable>(_ type: T.Type, from documents: [QueryDocumentSnapshot]) -> [T] {
        documents.compactMap { document in
            do {
                return try decode(T.self, from: document.data(), id: document.documentID)
            } catch {
                #if DEBUG
                print("Firestore: skipped \(document.reference.path): \(error)")
                #endif
                return nil
            }
        }
    }
}

/// A Firestore failure in words a user can act on. The original message (which for a
/// missing index includes the link to create it) is printed to the Debug log by the caller.
nonisolated enum BackendError: Error, Equatable, LocalizedError {
    case missingIndex
    case permissionDenied
    case offline
    case other(String)

    /// Firestore error codes (FIRFirestoreErrorDomain), see FirestoreErrorCode.Code.
    private static let domain = "FIRFirestoreErrorDomain"
    private static let permissionDeniedCode = 7
    private static let failedPreconditionCode = 9
    private static let unavailableCode = 14

    init(_ error: Error) {
        let nsError = error as NSError
        guard nsError.domain == Self.domain else {
            self = .other(error.localizedDescription)
            return
        }
        switch nsError.code {
        case Self.failedPreconditionCode where nsError.localizedDescription.localizedCaseInsensitiveContains("index"):
            self = .missingIndex
        case Self.permissionDeniedCode:
            self = .permissionDenied
        case Self.unavailableCode:
            self = .offline
        default:
            self = .other(error.localizedDescription)
        }
    }

    var errorDescription: String? {
        switch self {
        case .missingIndex: "This list isn't ready on the server yet (a database index is still missing or building). Try again in a few minutes."
        case .permissionDenied: "You don't have access to these orders."
        case .offline: "Can't reach the server. Check your connection and try again."
        case let .other(message): message
        }
    }
}

/// Lets a Firestore listener be removed from AsyncStream's @Sendable termination handler.
nonisolated final class ListenerHandle: @unchecked Sendable {
    private let registration: ListenerRegistration

    init(_ registration: ListenerRegistration) {
        self.registration = registration
    }

    func remove() {
        registration.remove()
    }
}
