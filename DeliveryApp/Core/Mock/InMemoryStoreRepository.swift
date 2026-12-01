import Foundation

final class InMemoryStoreRepository: StoreRepository {
    private let stores: [Store]
    private let menus: [String: [MenuItem]]
    private let settings: DeliverySettings

    init(stores: [Store], menuItems: [MenuItem], deliverySettings: DeliverySettings = .standard) {
        self.stores = stores
        self.menus = Dictionary(grouping: menuItems, by: \.storeID)
        self.settings = deliverySettings
    }

    func openStores() async throws -> [Store] {
        stores.filter(\.isOpen).sorted { $0.name < $1.name }
    }

    func menu(storeID: String) async throws -> [MenuItem] {
        menus[storeID, default: []]
    }

    /// Sample stores have no logo images; they show their initials.
    func logo(storeID: String, version: Int) async throws -> Data? {
        nil
    }

    func deliverySettings() async throws -> DeliverySettings {
        settings
    }
}
