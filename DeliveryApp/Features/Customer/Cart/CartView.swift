import MapKit
import SwiftUI

/// Cart and checkout in one sheet: adjust quantities, choose delivery or pickup and now or a
/// time slot, pin and describe the delivery location, review the total (delivery fee by
/// distance), and place the order (cash on delivery or pickup in v1).
struct CartView: View {
    @Environment(AppSession.self) private var session
    @Environment(CustomerRouter.self) private var router
    @Environment(\.dismiss) private var dismiss

    @State private var addressLine = ""
    @State private var note = ""
    @State private var pinned: Coordinate?
    @State private var isPickingLocation = false
    @State private var currentLocation = CurrentLocation()
    @State private var isLocating = false
    @State private var locationError: String?
    @State private var locationDenied = false
    @State private var isPlacing = false
    @State private var errorMessage: String?
    @State private var isConfirmingClear = false
    @State private var fulfillment = Fulfillment.delivery
    /// nil means as soon as possible.
    @State private var scheduledFor: Date?
    @FocusState private var focusedField: Field?

    private enum Field { case address, note, storeNote }

    private var trimmedAddress: String {
        addressLine.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var deliveryAddress: Address {
        let trimmedNote = note.trimmingCharacters(in: .whitespacesAndNewlines)
        return Address(line: trimmedAddress, note: trimmedNote.isEmpty ? nil : trimmedNote,
                       latitude: pinned?.latitude, longitude: pinned?.longitude)
    }

    /// Fee and distance for the pinned spot, or why there isn't one yet.
    private var quote: Result<DeliveryQuote, DeliveryQuoteError>? {
        do {
            return try session.deliveryQuote(to: deliveryAddress).map { .success($0) }
        } catch {
            return .failure(error)
        }
    }

    private var fee: Int? {
        if isPickup { return 0 }
        if case let .success(quote) = quote { return quote.fee } else { return nil }
    }

    private var isPickup: Bool { fulfillment == .pickup }

    /// Pickup needs someone at the store to hand the order over, so only stores with owners offer it.
    private var offersPickup: Bool { session.cart.store?.hasOwners == true }

    private var slots: [Date] {
        session.cart.store.map { OrderSchedule.slots(for: $0, from: .now) } ?? []
    }

    var body: some View {
        NavigationStack {
            Group {
                if session.cart.isEmpty {
                    ContentUnavailableView(
                        "Your cart is empty",
                        systemImage: "cart",
                        description: Text("Add items from a store's menu.")
                    )
                } else {
                    form
                }
            }
            .navigationTitle("Your cart")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
                if !session.cart.isEmpty {
                    ToolbarItem(placement: .primaryAction) {
                        Button("Clear", role: .destructive) { isConfirmingClear = true }
                    }
                }
            }
            .confirmationDialog("Remove everything from your cart?", isPresented: $isConfirmingClear, titleVisibility: .visible) {
                Button("Clear cart", role: .destructive) { session.cart.clear() }
            }
            .onAppear {
                if addressLine.isEmpty, let last = session.lastDeliveryAddress {
                    addressLine = last.line
                    note = last.note ?? ""
                    pinned = last.coordinate
                }
            }
            // Fresh rates each time the cart opens; checkout checks them again before ordering.
            .task { await session.refreshDeliverySettings() }
            .sheet(isPresented: $isPickingLocation) {
                if let store = session.cart.store {
                    LocationPickerView(store: store, initial: pinned) { pinned = $0 }
                }
            }
        }
    }

    private var form: some View {
        let cart = session.cart
        return List {
            if let store = cart.store {
                Section {
                    HStack(spacing: 12) {
                        StoreLogo(store: store, size: 40)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(store.name).font(.headline)
                            // HStack rather than Label: inside a List row, Label pads its icon into a wide column.
                            HStack(spacing: 4) {
                                Image(systemName: "clock")
                                Text(store.deliveryTimeText)
                            }
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        }
                    }
                }
            }

            Section("Items") {
                ForEach(cart.lines) { line in
                    CartLineRow(line: line) { quantity in
                        withAnimation { session.cart.setQuantity(quantity, for: line.id) }
                    }
                }
            }

            Section {
                TextField("Note for the store (optional)", text: storeNote, axis: .vertical)
                    .lineLimit(1...3)
                    .focused($focusedField, equals: .storeNote)
            } footer: {
                Text("e.g. extra napkins, no utensils. Notes for single items are on each item.")
            }

            if offersPickup {
                Section {
                    Picker("Order type", selection: $fulfillment) {
                        ForEach(Fulfillment.allCases, id: \.self) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                } footer: {
                    if isPickup { Text("Collect your order at the store. No delivery fee.") }
                }
            }

            whenSection

            if isPickup, let store = cart.store {
                Section("Pick up at") {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(store.name)
                        Text(store.address.line).font(.subheadline).foregroundStyle(.secondary)
                    }
                }
            } else {
                deliverToSection
            }

            Section("Payment") {
                Label(isPickup ? "Cash when you collect" : "Cash on delivery", systemImage: "banknote")
            }

            Section {
                LabeledContent("Subtotal", value: Money.format(cart.subtotal))
                if !isPickup { deliveryFeeRow }
                LabeledContent {
                    Text(fee.map { Money.format(cart.subtotal + $0) } ?? "–").bold()
                } label: {
                    Text("Total").bold()
                }
            } footer: {
                if !isPickup, case let .failure(error) = quote, error != .deliveryLocationMissing {
                    Label(error.localizedDescription, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(Brand.red)
                }
            }
            .monospacedDigit()

            if let closed = storeClosedText, scheduledFor == nil {
                Section {
                    Label(slots.isEmpty ? "\(closed). You can order once the store opens." : "\(closed). Choose a time above to order for later.",
                          systemImage: "moon.zzz.fill")
                        .foregroundStyle(Brand.red)
                }
            }

            if let errorMessage {
                Section {
                    Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(Brand.red)
                }
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .onChange(of: offersPickup) { _, offers in if !offers { fulfillment = .delivery } }
        .safeAreaInset(edge: .bottom) { placeOrderButton(total: fee.map { cart.subtotal + $0 }) }
    }

    /// As soon as possible (while the store is open) or a half-hour slot within its hours.
    @ViewBuilder private var whenSection: some View {
        let slots = slots
        let openNow = storeClosedText == nil
        if openNow || !slots.isEmpty {
            Section {
                Picker("When", selection: $scheduledFor) {
                    if openNow {
                        Text("As soon as possible").tag(Date?.none)
                    } else {
                        Text("Choose a time").tag(Date?.none)
                    }
                    ForEach(slots, id: \.self) { slot in
                        Text(OrderSchedule.text(for: slot)).tag(Date?.some(slot))
                    }
                }
                .pickerStyle(.menu)
            } footer: {
                if scheduledFor != nil {
                    Text(isPickup ? "Collect it from this time." : "The courier sets off shortly before this time.")
                }
            }
        }
    }

    private var deliverToSection: some View {
        Section {
            locationRow
            TextField("Street, building, unit", text: $addressLine, axis: .vertical)
                .textContentType(.fullStreetAddress)
                .lineLimit(1...3)
                .focused($focusedField, equals: .address)
            TextField("Note for the courier (optional)", text: $note, axis: .vertical)
                .lineLimit(1...3)
                .focused($focusedField, equals: .note)
        } header: {
            Text("Deliver to")
        } footer: {
            if pinned == nil {
                Text("Your location is used to work out the delivery fee.")
            } else if trimmedAddress.isEmpty {
                Text("Add the street, building or unit so the courier can find you.")
            }
        }
    }

    /// Before a spot is pinned: "Use my current location" (one tap) or "Choose on the map".
    /// After: a map preview of the pin that opens the picker to change it.
    @ViewBuilder private var locationRow: some View {
        if pinned == nil {
            Button(action: useCurrentLocation) {
                HStack {
                    Label("Use my current location", systemImage: "location.fill")
                    if isLocating {
                        Spacer()
                        ProgressView()
                    }
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Brand.red)
            }
            .buttonStyle(.plain)
            .disabled(isLocating)
            Button { isPickingLocation = true } label: {
                Label("Choose on the map", systemImage: "map")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Brand.red)
            }
            .buttonStyle(.plain)
            if let locationError {
                VStack(alignment: .leading, spacing: 6) {
                    Text(locationError)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    if locationDenied, let settings = URL(string: UIApplication.openSettingsURLString) {
                        Link("Open Settings", destination: settings)
                            .font(.footnote.weight(.semibold))
                    }
                }
            }
        } else {
            pinnedPreview
        }
    }

    private func useCurrentLocation() {
        isLocating = true
        locationError = nil
        Task {
            defer { isLocating = false }
            do {
                pinned = try await currentLocation.coordinate()
            } catch {
                locationDenied = (error as? CurrentLocation.Failure) == .denied
                locationError = error.localizedDescription
            }
        }
    }

    private var pinnedPreview: some View {
        Button { isPickingLocation = true } label: {
            if let pinned {
                ZStack {
                    Map(initialPosition: .region(MKCoordinateRegion(
                        center: pinned.clLocation,
                        span: MKCoordinateSpan(latitudeDelta: 0.005, longitudeDelta: 0.005)
                    ))) {
                        Marker("Delivery", coordinate: pinned.clLocation).tint(Brand.red)
                    }
                    .id(pinned) // re-centre when the pin moves
                    .allowsHitTesting(false)
                    .frame(height: 140)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    Text("Change")
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(.regularMaterial, in: Capsule())
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                        .padding(8)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Change delivery location")
    }

    private var deliveryFeeRow: some View {
        LabeledContent {
            if let fee {
                Text(fee == 0 ? "Free" : Money.format(fee))
            } else {
                Text("–").foregroundStyle(.secondary)
            }
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text("Delivery fee")
                if case let .success(quote) = quote {
                    Text(DeliveryPricing.distanceText(quote.distanceKm) + " away")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private func placeOrderButton(total: Int?) -> some View {
        Button(action: placeOrder) {
            HStack {
                if isPlacing {
                    ProgressView().tint(.white)
                } else {
                    Text("Place order")
                }
                Spacer()
                if let total {
                    Text(Money.format(total)).monospacedDigit()
                }
            }
            .font(.headline)
            .foregroundStyle(.white)
            .padding(.horizontal, 20)
            .padding(.vertical, 14)
            .background(Brand.red.opacity(canPlace ? 1 : 0.4), in: Capsule())
        }
        .buttonStyle(.plain)
        .disabled(!canPlace)
        .padding(.horizontal)
        .padding(.vertical, 10)
        .background(.bar)
    }

    /// Writes straight into the cart, so the note survives closing the sheet.
    private var storeNote: Binding<String> {
        Binding(get: { session.cart.storeNote },
                set: { session.cart.storeNote = String($0.prefix(Note.orderLimit)) })
    }

    private var canPlace: Bool {
        guard !isPlacing, !session.cart.isEmpty, fee != nil else { return false }
        if !isPickup, trimmedAddress.isEmpty { return false }
        // As soon as possible needs the store open now; a slot is checked when the order is placed.
        return scheduledFor != nil || storeClosedText == nil
    }

    /// Set while the cart's store is outside its opening hours (or switched off).
    private var storeClosedText: String? {
        session.cart.store?.closedText(at: .now)
    }

    private func placeOrder() {
        guard canPlace, let fee else { return }
        focusedField = nil
        isPlacing = true
        errorMessage = nil
        let address = isPickup ? nil : deliveryAddress
        let fulfillment = fulfillment
        let scheduledFor = scheduledFor
        Task {
            defer { isPlacing = false }
            do {
                let order = try await session.checkout(fulfillment, deliveryAddress: address, shownFee: fee, scheduledFor: scheduledFor)
                router.showOrder(order.id)
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
}

private struct CartLineRow: View {
    let line: CartLine
    let setQuantity: (Int) -> Void

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(line.item.name)
                    .font(.subheadline.weight(.semibold))
                if let options = line.optionsText {
                    Text(options)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                if let note = line.note {
                    Text("“\(note)”")
                        .font(.caption)
                        .italic()
                        .foregroundStyle(.secondary)
                }
                Text(Money.format(line.unitPrice))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            Spacer()
            QuantityStepper(quantity: line.quantity, setQuantity: setQuantity)
            Text(Money.format(line.lineTotal))
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
                .frame(minWidth: 64, alignment: .trailing)
        }
    }
}

/// − quantity + control; at 1 the minus becomes a trash button that removes the line.
private struct QuantityStepper: View {
    let quantity: Int
    let setQuantity: (Int) -> Void

    var body: some View {
        HStack(spacing: 0) {
            button(systemImage: quantity == 1 ? "trash" : "minus",
                   label: quantity == 1 ? "Remove" : "Decrease") { setQuantity(quantity - 1) }
            Text("\(quantity)")
                .font(.subheadline.weight(.bold))
                .monospacedDigit()
                .frame(minWidth: 24)
                .accessibilityLabel("Quantity \(quantity)")
            button(systemImage: "plus", label: "Increase") { setQuantity(quantity + 1) }
                .disabled(quantity >= Cart.maxQuantity)
        }
        .padding(2)
        .background(Brand.yellow.opacity(0.2), in: Capsule())
    }

    private func button(systemImage: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.caption.weight(.bold))
                .foregroundStyle(Brand.red)
                .frame(width: 30, height: 30)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .accessibilityLabel(label)
    }
}

#Preview {
    let session = AppSession.mock(signedInAs: MockData.customer)
    session.cart.add(MockData.menuItems[0], note: "No onions", from: MockData.stores[0])
    session.cart.add(MockData.menuItems[1], selection: ["addons": ["bacon", "egg"]], from: MockData.stores[0])
    session.cart.add(MockData.menuItems[3], from: MockData.stores[0])
    return CartView()
        .environment(session)
        .environment(CustomerRouter())
}
