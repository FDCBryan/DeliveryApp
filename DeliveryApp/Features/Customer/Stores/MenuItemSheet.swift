import SwiftUI

/// What the customer chose in `MenuItemSheet`, ready for `Cart.add`.
struct ItemChoice: Equatable {
    let item: MenuItem
    var selection: OptionSelection = [:]
    var note: String? = nil
    var quantity: Int = 1
}

/// An item's page: pick options (size, add-ons), add a note for the store, choose how many,
/// and add to the cart. The add button stays disabled until every required group is filled.
struct MenuItemSheet: View {
    let item: MenuItem
    let onAdd: (ItemChoice) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var selection: OptionSelection = [:]
    @State private var note = ""
    @State private var quantity = 1

    private var chosen: Result<[ChosenOption], ItemChoiceError> {
        Result(catching: { () throws(ItemChoiceError) in try item.chosenOptions(selection) })
    }

    private var lineTotal: Int {
        let options = (try? chosen.get()) ?? []
        return item.unitPrice(with: options) * quantity
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        FoodArtwork(imageURL: item.imageURL, symbol: item.symbolName, seed: item.id, symbolSize: 44)
                            .frame(height: 160)
                            .frame(maxWidth: .infinity)
                            .clipShape(RoundedRectangle(cornerRadius: 14))
                        Text(item.name).font(.title2.bold())
                        if !item.details.isEmpty {
                            Text(item.details).foregroundStyle(.secondary)
                        }
                        Text(Money.format(item.price))
                            .font(.headline)
                            .foregroundStyle(Brand.red)
                            .monospacedDigit()
                    }
                    .listRowInsets(EdgeInsets(top: 12, leading: 16, bottom: 12, trailing: 16))
                }

                ForEach(item.groups) { group in
                    Section {
                        ForEach(group.options) { option in
                            OptionRow(group: group, option: option, isOn: isChosen(option, in: group)) {
                                toggle(option, in: group)
                            }
                            .disabled(!canChoose(option, in: group))
                        }
                    } header: {
                        HStack {
                            Text(group.name)
                            Spacer()
                            Text(group.ruleText)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(group.isRequired && !isFilled(group) ? Brand.red : .secondary)
                        }
                    }
                }

                Section {
                    TextField("e.g. no onions, sauce on the side", text: $note, axis: .vertical)
                        .lineLimit(1...4)
                        .onChange(of: note) { _, text in
                            if text.count > Note.itemLimit { note = String(text.prefix(Note.itemLimit)) }
                        }
                } header: {
                    Text("Special instructions")
                } footer: {
                    Text("The store sees this with your order. Extra charges can't be added here.")
                }

                Section {
                    Stepper(value: $quantity, in: 1...Cart.maxQuantity) {
                        Text("Quantity: \(quantity)").monospacedDigit()
                    }
                }
            }
            .navigationTitle(item.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
            .safeAreaInset(edge: .bottom) { addButton }
        }
    }

    private var addButton: some View {
        let isValid = (try? chosen.get()) != nil
        return VStack(spacing: 6) {
            if case let .failure(error) = chosen, !selection.isEmpty || item.groups.contains(where: \.isRequired) {
                Text(error.localizedDescription)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            Button {
                onAdd(ItemChoice(item: item, selection: selection, note: Note.clean(note, limit: Note.itemLimit), quantity: quantity))
                dismiss()
            } label: {
                HStack {
                    Text("Add \(quantity) to cart")
                    Spacer()
                    Text(Money.format(lineTotal)).monospacedDigit()
                }
                .font(.headline)
                .foregroundStyle(.white)
                .padding(.horizontal, 20)
                .padding(.vertical, 14)
                .background(Brand.red.opacity(isValid ? 1 : 0.4), in: Capsule())
            }
            .buttonStyle(.plain)
            .disabled(!isValid)
        }
        .padding(.horizontal)
        .padding(.vertical, 10)
        .background(.bar)
    }

    private func isChosen(_ option: OptionGroup.Option, in group: OptionGroup) -> Bool {
        selection[group.id]?.contains(option.id) ?? false
    }

    private func isFilled(_ group: OptionGroup) -> Bool {
        (selection[group.id]?.count ?? 0) >= group.minChoices
    }

    /// Single-choice groups always allow switching; multi-choice groups stop at their maximum.
    private func canChoose(_ option: OptionGroup.Option, in group: OptionGroup) -> Bool {
        group.isSingleChoice || isChosen(option, in: group) || (selection[group.id]?.count ?? 0) < group.maxChoices
    }

    private func toggle(_ option: OptionGroup.Option, in group: OptionGroup) {
        var picked = selection[group.id] ?? []
        if picked.contains(option.id) {
            picked.remove(option.id)
        } else if group.isSingleChoice {
            picked = [option.id]
        } else if picked.count < group.maxChoices {
            picked.insert(option.id)
        }
        selection[group.id] = picked.isEmpty ? nil : picked
    }
}

private struct OptionRow: View {
    let group: OptionGroup
    let option: OptionGroup.Option
    let isOn: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack {
                Image(systemName: symbol)
                    .foregroundStyle(isOn ? Brand.red : .secondary)
                    .font(.title3)
                Text(option.name)
                    .foregroundStyle(.primary)
                Spacer()
                if option.price > 0 {
                    Text("+" + Money.format(option.price))
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    private var symbol: String {
        if group.isSingleChoice { return isOn ? "largecircle.fill.circle" : "circle" }
        return isOn ? "checkmark.square.fill" : "square"
    }
}

#Preview {
    MenuItemSheet(item: MockData.menuItems.first { $0.id == "pizza-margherita" }!) { _ in }
}
