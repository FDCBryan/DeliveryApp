import FirebaseFirestore
import Foundation

/// Stores in `stores/{storeID}`, menus in `stores/{storeID}/menu/{itemID}`, logos in
/// `storeLogos/{storeID}`. Read-only from the app; written by the web admin portal
/// (admin-portal/) or the seed script.
final class FirestoreStoreRepository: StoreRepository {
    private let stores: CollectionReference
    private let logos: CollectionReference
    private let deliverySettingsRef: DocumentReference
    /// Logos already downloaded this session, keyed by "storeID#version".
    private var logoCache: [String: Data] = [:]

    init(db: Firestore) {
        self.stores = db.collection(FirestorePath.stores)
        self.logos = db.collection(FirestorePath.storeLogos)
        self.deliverySettingsRef = db.collection(FirestorePath.config).document(FirestorePath.deliverySettings)
    }

    func openStores() async throws -> [Store] {
        let snapshot = try await stores.whereField("isOpen", isEqualTo: true).getDocuments()
        return FirestoreCoding.decodeAll(Store.self, from: snapshot.documents).sorted { $0.name < $1.name }
    }

    func menu(storeID: String) async throws -> [MenuItem] {
        let snapshot = try await stores.document(storeID).collection(FirestorePath.menu)
            .order(by: "sortOrder")
            .getDocuments()
        return FirestoreCoding.decodeAll(MenuItem.self, from: snapshot.documents)
    }

    func logo(storeID: String, version: Int) async throws -> Data? {
        let key = "\(storeID)#\(version)"
        if let cached = logoCache[key] { return cached }
        let snapshot = try await logos.document(storeID).getDocument()
        guard let data = snapshot.get("image") as? Data else { return nil }
        logoCache[key] = data
        return data
    }

    func deliverySettings() async throws -> DeliverySettings {
        let snapshot = try await deliverySettingsRef.getDocument()
        guard let data = snapshot.data() else { return .standard }
        return try Firestore.Decoder().decode(DeliverySettings.self, from: data)
    }
}
