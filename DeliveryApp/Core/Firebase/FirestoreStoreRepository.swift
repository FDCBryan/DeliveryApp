import FirebaseFirestore
import Foundation

/// Stores in `stores/{storeID}`, menus in `stores/{storeID}/menu/{itemID}`.
/// Read-only from the app; stores and menus are written by the seed script (later: store owners).
final class FirestoreStoreRepository: StoreRepository {
    private let stores: CollectionReference

    init(db: Firestore) {
        self.stores = db.collection(FirestorePath.stores)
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
}
