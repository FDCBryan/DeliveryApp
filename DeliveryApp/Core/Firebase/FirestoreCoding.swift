import FirebaseFirestore
import Foundation

/// Collection names, in one place so the app, rules and seed script agree.
nonisolated enum FirestorePath {
    static let users = "users"
    static let stores = "stores"
    static let menu = "menu"
    static let orders = "orders"
    /// Field on `users/{uid}` holding the courier's current delivery, written in the
    /// same transaction that accepts an order, so a courier can't hold two at once.
    static let activeOrderID = "activeOrderID"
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
