import Foundation

/// Finds dishes for the store search: menu items whose name, description or category
/// contains the search text, from the stores the customer can see.
nonisolated enum MenuSearch {
    nonisolated struct Match: Identifiable, Hashable, Sendable {
        let store: Store
        let item: MenuItem
        var id: String { "\(store.id)/\(item.id)" }
    }

    /// Searches shorter than this only match store names, so one letter doesn't list every dish.
    static let minimumLength = 2
    static let limit = 20

    /// Matches in store order then menu order; names that match come before descriptions.
    static func matches(for query: String, stores: [Store], menus: [String: [MenuItem]]) -> [Match] {
        let query = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard query.count >= minimumLength else { return [] }
        var byName: [Match] = []
        var byOther: [Match] = []
        for store in stores {
            for item in menus[store.id] ?? [] where item.isAvailable {
                if item.name.localizedCaseInsensitiveContains(query) {
                    byName.append(Match(store: store, item: item))
                } else if item.details.localizedCaseInsensitiveContains(query)
                            || item.category.localizedCaseInsensitiveContains(query) {
                    byOther.append(Match(store: store, item: item))
                }
            }
        }
        return Array((byName + byOther).prefix(limit))
    }

    /// IDs of stores with at least one matching dish.
    static func storeIDs(for query: String, stores: [Store], menus: [String: [MenuItem]]) -> Set<String> {
        let query = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard query.count >= minimumLength else { return [] }
        return Set(stores.filter { store in
            (menus[store.id] ?? []).contains { $0.isAvailable && $0.name.localizedCaseInsensitiveContains(query) }
        }.map(\.id))
    }
}
