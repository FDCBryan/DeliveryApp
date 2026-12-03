import Foundation

/// A set of choices on a menu item, e.g. "Size" (choose 1) or "Add-ons" (up to 3).
/// Set in the web portal and stored on the item as `optionGroups`.
nonisolated struct OptionGroup: Identifiable, Codable, Hashable, Sendable {
    nonisolated struct Option: Identifiable, Codable, Hashable, Sendable {
        let id: String
        var name: String
        /// Added to the item's price, in centavos; 0 for no extra charge.
        var price: Int
    }

    let id: String
    var name: String
    /// 0 makes the group optional; 1 or more makes it required.
    var minChoices: Int
    /// At least 1 and at least `minChoices`.
    var maxChoices: Int
    var options: [Option]

    var isRequired: Bool { minChoices > 0 }
    /// One choice exactly, shown as a radio list.
    var isSingleChoice: Bool { maxChoices == 1 }

    /// e.g. "Required · Choose 1", "Optional · Up to 3", "Required · Choose 1–2".
    var ruleText: String {
        let rule: String
        if minChoices == maxChoices {
            rule = "Choose \(minChoices)"
        } else if minChoices == 0 {
            rule = maxChoices == 1 ? "Choose 1" : "Up to \(maxChoices)"
        } else {
            rule = "Choose \(minChoices)–\(maxChoices)"
        }
        return (isRequired ? "Required" : "Optional") + " · " + rule
    }
}

/// An option the customer picked, copied onto the order line so later menu edits don't change it.
nonisolated struct ChosenOption: Codable, Hashable, Sendable {
    /// The group's name, e.g. "Size".
    let group: String
    let name: String
    /// Extra charge per unit, in centavos.
    let price: Int
}

/// The customer's picks while choosing: option group id → chosen option ids.
typealias OptionSelection = [String: Set<String>]

nonisolated enum ItemChoiceError: Error, Equatable, LocalizedError {
    case tooFew(group: String, minimum: Int)
    case tooMany(group: String, maximum: Int)
    case unknownOption

    var errorDescription: String? {
        switch self {
        case let .tooFew(group, minimum): minimum == 1 ? "Choose a \(group.lowercased())." : "Choose at least \(minimum) for \(group)."
        case let .tooMany(group, maximum): "Choose at most \(maximum) for \(group)."
        case .unknownOption: "This option is no longer on the menu."
        }
    }
}

nonisolated extension MenuItem {
    /// The item's option groups; empty for items without choices.
    var groups: [OptionGroup] { optionGroups ?? [] }
    var hasOptions: Bool { !groups.isEmpty }

    /// Checks `selection` against every group's limits and returns the chosen options in menu
    /// order. Missing groups count as nothing chosen.
    func chosenOptions(_ selection: OptionSelection) throws(ItemChoiceError) -> [ChosenOption] {
        let groupIDs = Set(groups.map(\.id))
        for (groupID, optionIDs) in selection where !optionIDs.isEmpty {
            guard groupIDs.contains(groupID) else { throw .unknownOption }
        }
        var chosen: [ChosenOption] = []
        for group in groups {
            let picked = selection[group.id] ?? []
            let options = group.options.filter { picked.contains($0.id) }
            guard options.count == picked.count else { throw .unknownOption }
            if options.count < group.minChoices { throw .tooFew(group: group.name, minimum: group.minChoices) }
            if options.count > group.maxChoices { throw .tooMany(group: group.name, maximum: group.maxChoices) }
            chosen += options.map { ChosenOption(group: group.name, name: $0.name, price: $0.price) }
        }
        return chosen
    }

    /// The item's price plus the chosen options' extra charges, for one unit.
    func unitPrice(with options: [ChosenOption]) -> Int {
        price + options.reduce(0) { $0 + $1.price }
    }

    /// "from ₱99" when options add to the price, otherwise "₱99".
    var priceText: String {
        let required = groups.filter(\.isRequired)
        let cheapestRequiredExtra = required.reduce(0) { total, group in
            total + group.options.map(\.price).sorted().prefix(group.minChoices).reduce(0, +)
        }
        let canCostMore = groups.contains { group in group.options.contains { $0.price > 0 } }
        let text = Money.format(price + cheapestRequiredExtra)
        return canCostMore ? "from " + text : text
    }
}

/// Free-text notes: trimmed, empty becomes nil, and capped at `limit` characters.
nonisolated enum Note {
    static let itemLimit = 200
    static let orderLimit = 300

    static func clean(_ text: String, limit: Int) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : String(trimmed.prefix(limit))
    }
}
