import Foundation

nonisolated struct Store: Identifiable, Codable, Hashable, Sendable {
    let id: String
    var name: String
    var address: Address
    /// Cover photo shown as the banner.
    var imageURL: URL?
    /// The store's logo. Required when a store is created (see `StoreDraft`);
    /// sample stores have none and fall back to `monogram`.
    var logoURL: URL?
    /// Set when a logo is saved in Firestore's storeLogos/{id} (the web portal's free-plan
    /// alternative to Cloud Storage). Bumped on every change so cached copies refresh.
    var logoVersion: Int?
    var isOpen: Bool
    var cuisine: String = ""
    /// Typical delivery time in minutes, shown as a range on the store card.
    var deliveryMinutes: Int = 30
    var tagline: String = ""
    /// Shown in the "Popular near you" row.
    var isFeatured: Bool = false
    /// Accounts that run this store in the web portal; set by admins. A store with owners
    /// confirms each order and marks it ready (`Order.storeStatus`); one without skips that.
    var ownerIDs: [String]? = nil
    /// Opening hours; nil means open whenever `isOpen` is on.
    var hours: WeeklyHours? = nil

    var hasOwners: Bool { !(ownerIDs ?? []).isEmpty }

    /// Taking orders right now: switched on in the portal and, if it has hours, within them.
    func isOpen(at date: Date) -> Bool {
        isOpen && (hours?.isOpen(at: date) ?? true)
    }

    /// "Closed" with when it next opens, e.g. "Closed · Opens at 10:00", or nil while open.
    func closedText(at date: Date) -> String? {
        guard !isOpen(at: date) else { return nil }
        guard isOpen, let opening = hours?.nextOpeningText(after: date) else { return "Closed" }
        return "Closed · \(opening)"
    }

    /// Up to two initials from the store name, e.g. "Burger Barn" → "BB".
    /// Shown as the logo placeholder when there's no logo image.
    var monogram: String {
        let skipped: Set<String> = ["co", "co.", "inc", "inc.", "the", "&", "and", "of"]
        let words = name.split(whereSeparator: { $0.isWhitespace || $0 == "-" })
            .map(String.init)
            .filter { !skipped.contains($0.lowercased()) }
        let letters = words.compactMap { $0.first(where: \.isLetter) }.prefix(2)
        return letters.isEmpty ? "?" : String(letters).uppercased()
    }

    /// e.g. "20–30 min"
    var deliveryTimeText: String {
        "\(max(deliveryMinutes - 5, 5))–\(deliveryMinutes + 5) min"
    }
}

nonisolated struct MenuItem: Identifiable, Codable, Hashable, Sendable {
    let id: String
    let storeID: String
    var name: String
    var price: Int
    var imageURL: URL?
    var isAvailable: Bool
    var category: String = "Menu"
    var details: String = ""
    var isPopular: Bool = false
    /// Position within the store's menu; Firestore returns items in this order.
    var sortOrder: Int = 0
    /// Choices such as size or add-ons (`MenuOptions.swift`); nil or empty for none.
    var optionGroups: [OptionGroup]? = nil
}

/// One titled group of menu items, e.g. "Burgers" or "Drinks".
nonisolated struct MenuSection: Identifiable, Hashable, Sendable {
    let title: String
    let items: [MenuItem]

    var id: String { title }

    /// Groups items by category, keeping categories in the order they first appear.
    /// Popular items are also repeated in a leading "Popular" section.
    static func group(_ items: [MenuItem]) -> [MenuSection] {
        var order: [String] = []
        var byCategory: [String: [MenuItem]] = [:]
        for item in items {
            if byCategory[item.category] == nil { order.append(item.category) }
            byCategory[item.category, default: []].append(item)
        }
        let sections = order.map { MenuSection(title: $0, items: byCategory[$0, default: []]) }
        let popular = items.filter { $0.isPopular && $0.isAvailable }
        return popular.isEmpty ? sections : [MenuSection(title: "Popular", items: popular)] + sections
    }
}
