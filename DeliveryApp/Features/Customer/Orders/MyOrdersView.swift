import SwiftUI

struct MyOrdersView: View {
    @Environment(AppSession.self) private var session
    @Environment(CustomerRouter.self) private var router
    @State private var orders: [Order] = []
    @State private var hasLoaded = false
    @State private var loadError: String?
    @State private var attempt = 0

    var body: some View {
        @Bindable var router = router
        NavigationStack(path: $router.ordersPath) {
            List {
                let active = orders.filter(\.status.isActive)
                let past = orders.filter { !$0.status.isActive }
                if !active.isEmpty {
                    Section("Active") { rows(active) }
                }
                if !past.isEmpty {
                    Section("Past") { rows(past) }
                }
            }
            .overlay {
                if let loadError {
                    LoadFailedView(message: loadError) {
                        self.loadError = nil
                        attempt += 1
                    }
                } else if hasLoaded && orders.isEmpty {
                    ContentUnavailableView {
                        Label("No orders yet", systemImage: "bag")
                    } description: {
                        Text("Your orders will show up here.")
                    } actions: {
                        Button("Browse stores") { router.tab = .stores }
                            .buttonStyle(.borderedProminent)
                    }
                }
            }
            .navigationTitle("My orders")
            .navigationDestination(for: String.self) { OrderDetailView(orderID: $0) }
            .task(id: "\(session.user?.id ?? "-")/\(attempt)") {
                guard let user = session.user else { return }
                do {
                    for try await value in session.orders.customerOrders(customerID: user.id) {
                        orders = value
                        hasLoaded = true
                    }
                } catch {
                    loadError = error.localizedDescription
                }
            }
        }
    }

    private func rows(_ orders: [Order]) -> some View {
        ForEach(orders) { order in
            NavigationLink(value: order.id) {
                OrderRow(order: order, perspective: .customer)
            }
        }
    }
}

#Preview {
    MyOrdersView()
        .environment(AppSession.mock(signedInAs: MockData.customer))
        .environment(CustomerRouter())
}
