import Foundation

/// One line in the cart: an item with its chosen options and note. The same item with
/// different options or a different note is a separate line.
nonisolated struct CartLine: Identifiable, Hashable, Sendable {
    let item: MenuItem
    let options: [ChosenOption]
    let note: String?
    var quantity: Int

    /// Item, options and note together, so equal choices share a line.
    var id: String {
        let options = options.map { "\($0.group)=\($0.name)" }.joined(separator: ",")
        return [item.id, options, note ?? ""].joined(separator: "|")
    }

    var unitPrice: Int { item.unitPrice(with: options) }
    var lineTotal: Int { unitPrice * quantity }
    var optionsText: String? { options.isEmpty ? nil : options.map(\.name).joined(separator: ", ") }
}

/// The customer's cart. Holds items from one store only (docs/ARCHITECTURE.md, "Key decisions");
/// adding from another store asks the customer to start a new cart.
nonisolated struct Cart: Hashable, Sendable {
    static let maxQuantity = 20

    enum AddResult: Equatable, Sendable {
        case added
        /// The cart already has items from `current`; nothing was changed.
        case needsNewCart(current: Store)
        /// Sold out, or the item doesn't belong to the given store.
        case unavailable
        /// The chosen options don't fit the item's option groups (e.g. a required size is missing).
        case invalidChoice(ItemChoiceError)
    }

    private(set) var store: Store?
    private(set) var lines: [CartLine] = []
    /// The customer's note for the store, sent with the order.
    var storeNote = ""

    var isEmpty: Bool { lines.isEmpty }
    var itemCount: Int { lines.reduce(0) { $0 + $1.quantity } }
    /// Items only. The delivery fee depends on where the order goes (`DeliveryPricing`), so
    /// checkout adds it once the customer pins their location.
    var subtotal: Int { lines.reduce(0) { $0 + $1.lineTotal } }

    var orderItems: [OrderItem] {
        lines.map { OrderItem($0.item, quantity: $0.quantity, options: $0.options, note: $0.note) }
    }

    /// How many of this menu item are in the cart, across all its lines.
    func quantity(of itemID: String) -> Int {
        lines.filter { $0.item.id == itemID }.reduce(0) { $0 + $1.quantity }
    }

    /// Adds `quantity` of `item` with the options in `selection` and an optional note.
    @discardableResult
    mutating func add(
        _ item: MenuItem,
        selection: OptionSelection = [:],
        note: String? = nil,
        quantity: Int = 1,
        from store: Store
    ) -> AddResult {
        guard item.isAvailable, item.storeID == store.id, quantity > 0 else { return .unavailable }
        let options: [ChosenOption]
        do {
            options = try item.chosenOptions(selection)
        } catch {
            return .invalidChoice(error)
        }
        if let current = self.store, current.id != store.id, !lines.isEmpty {
            return .needsNewCart(current: current)
        }
        self.store = store
        let line = CartLine(item: item, options: options, note: note.flatMap { Note.clean($0, limit: Note.itemLimit) }, quantity: quantity)
        if let index = lines.firstIndex(where: { $0.id == line.id }) {
            lines[index].quantity = min(lines[index].quantity + quantity, Self.maxQuantity)
        } else {
            lines.append(CartLine(item: line.item, options: line.options, note: line.note, quantity: min(quantity, Self.maxQuantity)))
        }
        return .added
    }

    /// Empties the cart and adds `item` from `store`; used after the customer
    /// confirms replacing a cart from another store.
    @discardableResult
    mutating func startNew(
        with item: MenuItem,
        selection: OptionSelection = [:],
        note: String? = nil,
        quantity: Int = 1,
        from store: Store
    ) -> AddResult {
        clear()
        return add(item, selection: selection, note: note, quantity: quantity, from: store)
    }

    /// Sets a line's quantity; 0 or less removes the line.
    mutating func setQuantity(_ quantity: Int, for lineID: String) {
        guard let index = lines.firstIndex(where: { $0.id == lineID }) else { return }
        if quantity <= 0 {
            lines.remove(at: index)
            if lines.isEmpty { clear() }
        } else {
            lines[index].quantity = min(quantity, Self.maxQuantity)
        }
    }

    mutating func clear() {
        lines = []
        store = nil
        storeNote = ""
    }
}
