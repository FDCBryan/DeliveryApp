import SwiftUI

/// Live view of one order, shared by both roles.
/// Customers can cancel while it's still placed. Couriers get one action button at the
/// bottom for their next step: accept, then picked up, then delivered.
struct OrderDetailView: View {
    let orderID: String
    /// Called after this courier accepts the order (e.g. to switch to the Active tab).
    var onAccepted: (() -> Void)?
    /// Set on the courier's Active tab: whether their location is reaching the customer.
    var sharingState: CourierLocationSharer.State? = nil

    @Environment(AppSession.self) private var session
    @State private var order: Order?
    @State private var hasLoaded = false
    @State private var loadError: String?
    @State private var attempt = 0
    @State private var isConfirmingCancel = false
    @State private var isConfirmingDelivery = false
    @State private var isWorking = false
    @State private var actionAlert: ActionAlert?

    private struct ActionAlert: Identifiable {
        let id = UUID()
        let title: String
        let message: String
    }

    var body: some View {
        Group {
            if let loadError {
                LoadFailedView(title: "Couldn't load this order", message: loadError) {
                    self.loadError = nil
                    attempt += 1
                }
            } else if let order {
                content(order)
                    .safeAreaInset(edge: .bottom) { courierActionBar(order) }
            } else if hasLoaded {
                ContentUnavailableView("Order not found", systemImage: "questionmark.folder")
            } else {
                ProgressView()
            }
        }
        .navigationTitle(order?.storeName ?? "Order")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: "\(orderID)/\(attempt)") {
            do {
                for try await value in session.orders.order(id: orderID) {
                    order = value
                    hasLoaded = true
                }
            } catch {
                loadError = error.localizedDescription
            }
        }
        .alert(
            actionAlert?.title ?? "",
            isPresented: Binding(get: { actionAlert != nil }, set: { if !$0 { actionAlert = nil } }),
            presenting: actionAlert
        ) { _ in
            Button("OK", role: .cancel) {}
        } message: { alert in
            Text(alert.message)
        }
    }

    private func content(_ order: Order) -> some View {
        List {
            Section("Status") {
                if order.isBeingTracked, !isCourierView, order.customerID == session.user?.id {
                    LiveTrackingMap(order: order)
                }
                if let scheduledFor = order.scheduledFor, order.status.isActive {
                    Label("Scheduled for \(OrderSchedule.text(for: scheduledFor))", systemImage: "calendar.badge.clock")
                        .font(.subheadline.weight(.semibold))
                }
                StatusTimeline(order: order)
                if let sharingState, order.isBeingTracked {
                    SharingStatusRow(state: sharingState)
                }
            }

            Section("Items") {
                ForEach(Array(order.items.enumerated()), id: \.offset) { _, item in
                    HStack(alignment: .firstTextBaseline) {
                        Text("\(item.quantity)×")
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.name)
                            if let options = item.optionsText {
                                Text(options).font(.caption).foregroundStyle(.secondary)
                            }
                            if let note = item.note {
                                Text("“\(note)”").font(.caption).italic().foregroundStyle(.secondary)
                            }
                        }
                        Spacer()
                        Text(Money.format(item.lineTotal)).monospacedDigit()
                    }
                }
                if let note = order.storeNote {
                    LabeledContent("Note for the store", value: note)
                }
                LabeledContent("Subtotal", value: Money.format(order.subtotal))
                if !order.isPickup {
                    LabeledContent {
                        Text(Money.format(order.deliveryFee))
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Delivery fee")
                            if let km = order.distanceKm {
                                Text(DeliveryPricing.distanceText(km)).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                LabeledContent("Total") {
                    Text(Money.format(order.total)).bold()
                }
            }

            if order.isPickup {
                Section("Pickup") {
                    addressRow(title: "Collect at", detail: "\(order.storeName), \(order.storeAddress.line)",
                               destination: order.storeAddress, directions: true)
                    LabeledContent("Payment", value: "Cash when you collect")
                }
            } else {
                Section("Delivery") {
                    addressRow(title: "Pick up", detail: "\(order.storeName), \(order.storeAddress.line)", destination: order.storeAddress)
                    addressRow(title: "Drop off", detail: order.deliveryAddress.line, destination: order.deliveryAddress)
                    if let note = order.deliveryAddress.note {
                        LabeledContent("Note", value: note)
                    }
                    LabeledContent("Payment", value: "Cash on delivery")
                }
            }

            if order.status == .delivered, order.customerID == session.user?.id {
                ReviewSection(order: order)
            }

            if !order.isPickup {
                Section("Contact") {
                    if isCourierView {
                        if order.courierID == session.user?.id {
                            contactRow(title: "Customer", name: order.customerName, phone: order.customerPhone)
                        } else {
                            LabeledContent("Customer", value: "Shown after you accept")
                        }
                    } else if let courierName = order.courierName {
                        contactRow(title: "Courier", name: courierName, phone: order.courierPhone)
                    } else {
                        LabeledContent("Courier", value: order.status == .cancelled ? "None" : "Waiting for a courier…")
                    }
                    if let user = session.user, order.courierID != nil, order.isParticipant(user.id) {
                        NavigationLink {
                            OrderChatView(order: order)
                        } label: {
                            Label(order.chatIsOpen ? "Message \(isCourierView ? "customer" : "courier")" : "Messages",
                                  systemImage: "bubble.left.and.bubble.right.fill")
                                .foregroundStyle(Brand.red)
                        }
                    }
                }
            }

            if canCancel(order) {
                Section {
                    Button(role: .destructive) {
                        isConfirmingCancel = true
                    } label: {
                        HStack {
                            Text("Cancel order")
                            if isWorking {
                                Spacer()
                                ProgressView()
                            }
                        }
                    }
                    .disabled(isWorking)
                    // Attached to the button so the dialog points at it, not the whole screen.
                    .confirmationDialog("Cancel this order?", isPresented: $isConfirmingCancel, titleVisibility: .visible) {
                        Button("Cancel order", role: .destructive, action: cancel)
                        Button("Keep order", role: .cancel) {}
                    } message: {
                        Text(Self.cancelRule(order))
                    }
                } footer: {
                    Text(Self.cancelRule(order))
                }
            }

            Section {
                LabeledContent("Order", value: order.id)
                LabeledContent("Placed") {
                    Text(order.createdAt, format: .dateTime.month().day().hour().minute())
                }
            }
            .font(.footnote)
            .foregroundStyle(.secondary)
        }
    }
}

// MARK: - Courier actions

extension OrderDetailView {
    private var isCourierView: Bool { session.user?.role == .courier }

    private func nextStep(for order: Order) -> OrderStatus? {
        guard let user = session.user, user.role == .courier else { return nil }
        return order.nextCourierStep(for: user.id)
    }

    @ViewBuilder
    private func courierActionBar(_ order: Order) -> some View {
        if nextStep(for: order) == .pickedUp, !order.isReadyForPickup {
            Label(order.storeStatus == .new ? StoreStatus.new.title : "The store is preparing this order",
                  systemImage: "frying.pan.fill")
                .font(.headline)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .background(.quaternary, in: Capsule())
                .padding(.horizontal)
                .padding(.vertical, 10)
                .background(.bar)
        } else if let step = nextStep(for: order) {
            Button {
                switch step {
                case .accepted: accept()
                case .delivered: isConfirmingDelivery = true
                default: advance(to: step)
                }
            } label: {
                HStack {
                    if isWorking {
                        ProgressView().tint(.white)
                    } else {
                        Image(systemName: Self.symbol(for: step))
                    }
                    Text(Self.title(for: step))
                    Spacer()
                    if step == .delivered {
                        Text(Money.format(order.total)).monospacedDigit()
                    }
                }
                .font(.headline)
                .foregroundStyle(.white)
                .padding(.horizontal, 20)
                .padding(.vertical, 14)
                .background(Brand.red, in: Capsule())
            }
            .buttonStyle(.plain)
            .disabled(isWorking)
            // Attached to the button so the dialog points at it, not the status timeline.
            .confirmationDialog("Complete delivery?", isPresented: $isConfirmingDelivery, titleVisibility: .visible) {
                Button("Cash collected, mark delivered") { advance(to: .delivered) }
                Button("Not yet", role: .cancel) {}
            } message: {
                Text("Collect \(Money.format(order.total)) in cash from \(order.customerName) before confirming.")
            }
            .padding(.horizontal)
            .padding(.vertical, 10)
            .background(.bar)
        }
    }

    private static func title(for step: OrderStatus) -> String {
        switch step {
        case .accepted: "Accept order"
        case .pickedUp: "Picked up from store"
        case .delivered: "Delivered"
        default: step.title
        }
    }

    private static func symbol(for step: OrderStatus) -> String {
        switch step {
        case .accepted: "hand.raised.fill"
        case .pickedUp: "bag.fill"
        case .delivered: "checkmark.seal.fill"
        default: "arrow.right"
        }
    }

    private func accept() {
        run(failureTitle: "Couldn't accept") {
            _ = try await session.acceptOrder(id: orderID)
            onAccepted?()
        }
    }

    private func advance(to status: OrderStatus) {
        run(failureTitle: "Couldn't update the order") {
            _ = try await session.advanceDelivery(id: orderID, to: status)
        }
    }
}

// MARK: - Customer actions and shared helpers

extension OrderDetailView {
    private func canCancel(_ order: Order) -> Bool {
        guard let user = session.user, user.id == order.customerID else { return false }
        return order.status.canTransition(to: .cancelled, by: user.role) && order.customerCanCancel
    }

    private static func cancelRule(_ order: Order) -> String {
        order.storeStatus == nil
            ? "You can cancel until a courier accepts the order."
            : "You can cancel until the store starts preparing the order."
    }

    private func cancel() {
        run(failureTitle: "Couldn't cancel") {
            try await session.cancelOrder(id: orderID)
        }
    }

    private func run(failureTitle: String, _ action: @escaping () async throws -> Void) {
        guard !isWorking else { return }
        isWorking = true
        Task {
            defer { isWorking = false }
            do {
                try await action()
            } catch {
                actionAlert = ActionAlert(title: failureTitle, message: error.localizedDescription)
            }
        }
    }

    /// Title and address stacked on the left, a directions button on the right for couriers.
    /// (A LabeledContent with a trailing Link rendered rows hundreds of points tall in a List.)
    private func addressRow(title: String, detail: String, destination: Address, directions: Bool = false) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                Text(detail)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            if isCourierView || directions, let url = Self.mapsURL(for: destination) {
                Link(destination: url) {
                    Image(systemName: "arrow.triangle.turn.up.right.diamond.fill")
                        .font(.title2)
                        .foregroundStyle(Brand.red)
                }
                .accessibilityLabel("Directions to \(title.lowercased()) address")
            }
        }
    }

    /// Directions in Apple Maps: to the exact pin when the place has one, else a search for the text.
    static func mapsURL(for address: Address) -> URL? {
        var components = URLComponents(string: "https://maps.apple.com/")
        let destination = address.coordinate.map { "\($0.latitude),\($0.longitude)" } ?? address.line
        components?.queryItems = [URLQueryItem(name: "daddr", value: destination)]
        return components?.url
    }

    private func contactRow(title: String, name: String, phone: String?) -> some View {
        LabeledContent(title) {
            HStack(spacing: 12) {
                Text(name)
                if let phone, let url = URL(string: "tel:\(phone.filter { $0.isNumber || $0 == "+" })") {
                    Link(destination: url) {
                        Image(systemName: "phone.fill")
                            .foregroundStyle(.white)
                            .frame(width: 30, height: 30)
                            .background(Brand.red, in: Circle())
                    }
                    .accessibilityLabel("Call \(name)")
                }
            }
        }
    }
}

struct StatusTimeline: View {
    let order: Order

    var body: some View {
        if order.status == .cancelled {
            Label(order.storeStatus == .rejected ? "The store couldn't take this order" : "This order was cancelled",
                  systemImage: "xmark.circle")
                .foregroundStyle(.secondary)
        } else {
            let steps = order.timeline
            // The latest step that has happened is shown in bold.
            let current = steps.lastIndex(where: \.isDone) ?? 0
            VStack(alignment: .leading, spacing: 10) {
                ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                    Label(step.title, systemImage: step.isDone ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(step.isDone ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                        .fontWeight(index == current ? .semibold : .regular)
                }
            }
            .padding(.vertical, 4)
        }
    }
}

#Preview("Customer") {
    NavigationStack {
        OrderDetailView(orderID: "order-1001")
    }
    .environment(AppSession.mock(signedInAs: MockData.customer))
}

#Preview("Courier") {
    NavigationStack {
        OrderDetailView(orderID: "order-1002")
    }
    .environment(AppSession.mock(signedInAs: MockData.courier))
}
