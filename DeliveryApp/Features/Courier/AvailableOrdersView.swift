import SwiftUI

/// Orders from every store that no courier has taken yet, oldest first. Only approved couriers
/// who are online see them; scheduled orders appear `Order.courierLeadTime` before their slot.
struct AvailableOrdersView: View {
    @Environment(AppSession.self) private var session
    @Environment(CourierRouter.self) private var router
    @State private var orders: [Order] = []
    @State private var hasActiveDelivery = false
    @State private var hasLoaded = false
    @State private var loadError: String?

    private var user: AppUser? { session.user }
    private var isApproved: Bool { user?.isApproved == true }
    private var isOnline: Bool { user?.canTakeOrders == true }

    var body: some View {
        @Bindable var router = router
        NavigationStack(path: $router.availablePath) {
            Group {
                if isApproved {
                    // Re-checked every minute so scheduled orders appear when they're due.
                    TimelineView(.everyMinute) { context in
                        list(due: orders.filter { $0.isDueForCouriers(at: context.date) })
                    }
                } else {
                    WaitingForApprovalView()
                }
            }
            .navigationTitle("Available")
            .navigationDestination(for: String.self) { id in
                OrderDetailView(orderID: id, onAccepted: router.showActiveDelivery)
            }
            // Listens only while online: the rules refuse waiting orders to offline couriers.
            .task(id: "\(isOnline)/\(router.reloadToken)") {
                guard isOnline else {
                    orders = []
                    hasLoaded = false
                    return
                }
                do {
                    for try await value in session.orders.availableOrders() {
                        orders = value
                        hasLoaded = true
                    }
                } catch {
                    loadError = error.localizedDescription
                }
            }
            .task(id: "\(user?.id ?? "-")/\(router.reloadToken)") {
                guard let user else { return }
                do {
                    for try await mine in session.orders.courierOrders(courierID: user.id) {
                        hasActiveDelivery = mine.contains(where: \.status.isActive)
                    }
                } catch {
                    loadError = error.localizedDescription
                }
            }
        }
    }

    private func list(due: [Order]) -> some View {
        List {
            Section {
                OnlineToggle()
            }
            if hasActiveDelivery {
                Section {
                    Button {
                        router.tab = .active
                    } label: {
                        Label("Finish your current delivery before accepting another.", systemImage: "bicycle")
                            .font(.subheadline)
                    }
                }
            }
            ForEach(due) { order in
                NavigationLink(value: order.id) {
                    OrderRow(order: order, perspective: .courier)
                }
            }
        }
        .overlay {
            if let loadError {
                LoadFailedView(message: loadError) {
                    self.loadError = nil
                    router.reloadToken += 1
                }
            } else if !isOnline {
                ContentUnavailableView("You're offline", systemImage: "moon.zzz",
                                       description: Text("Go online to see orders waiting for a courier."))
            } else if hasLoaded && due.isEmpty {
                ContentUnavailableView("No orders waiting", systemImage: "tray",
                                       description: Text("New orders appear here as customers place them."))
            }
        }
    }
}

/// The courier's online switch. Going offline hides waiting orders; a delivery in progress
/// carries on either way.
struct OnlineToggle: View {
    @Environment(AppSession.self) private var session
    @State private var errorMessage: String?
    @State private var isSaving = false

    var body: some View {
        let isOnline = session.user?.isOnline == true
        VStack(alignment: .leading, spacing: 4) {
            Toggle(isOn: Binding(get: { isOnline }, set: set)) {
                Label(isOnline ? "You're online" : "You're offline",
                      systemImage: isOnline ? "dot.radiowaves.left.and.right" : "moon.zzz.fill")
                    .font(.headline)
                    .foregroundStyle(isOnline ? Brand.red : .secondary)
            }
            .tint(Brand.red)
            .disabled(isSaving)
            if let errorMessage {
                Text(errorMessage).font(.footnote).foregroundStyle(Brand.red)
            }
        }
    }

    private func set(_ online: Bool) {
        isSaving = true
        errorMessage = nil
        Task {
            defer { isSaving = false }
            do {
                try await session.setOnline(online)
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
}

/// A new courier's Available tab until an admin approves them in the web portal.
struct WaitingForApprovalView: View {
    @Environment(AppSession.self) private var session
    @State private var isChecking = false
    @State private var message: String?

    var body: some View {
        ContentUnavailableView {
            Label("Waiting for approval", systemImage: "person.badge.clock")
        } description: {
            Text("An admin checks every new courier before they can take orders. You'll be able to go online once your account is approved.")
            if let message {
                Text(message)
            }
        } actions: {
            Button {
                check()
            } label: {
                if isChecking { ProgressView() } else { Text("Check again") }
            }
            .buttonStyle(.borderedProminent)
            .disabled(isChecking)
        }
    }

    private func check() {
        isChecking = true
        message = nil
        Task {
            defer { isChecking = false }
            do {
                try await session.refreshProfile()
                if session.user?.isApproved != true { message = "Not approved yet." }
            } catch {
                message = error.localizedDescription
            }
        }
    }
}

#Preview {
    AvailableOrdersView()
        .environment(AppSession.mock(signedInAs: MockData.courier))
        .environment(CourierRouter())
}
