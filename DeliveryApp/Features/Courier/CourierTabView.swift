import SwiftUI

struct CourierTabView: View {
    @Environment(AppSession.self) private var session
    @State private var router = CourierRouter()
    @State private var availableCount = 0

    var body: some View {
        TabView(selection: $router.tab) {
            AvailableOrdersView()
                .tabItem { Label("Available", systemImage: "tray.full") }
                .badge(availableCount)
                .tag(CourierRouter.Tab.available)
            ActiveDeliveryView()
                .tabItem { Label("Active", systemImage: "bicycle") }
                .tag(CourierRouter.Tab.active)
            DeliveryHistoryView()
                .tabItem { Label("History", systemImage: "clock") }
                .tag(CourierRouter.Tab.history)
            ProfileView()
                .tabItem { Label("Profile", systemImage: "person.crop.circle") }
                .tag(CourierRouter.Tab.profile)
        }
        .environment(router)
        .task(id: "\(session.user?.canTakeOrders == true)/\(router.reloadToken)") {
            // Offline or unapproved couriers see no waiting orders, so no badge either.
            guard session.user?.canTakeOrders == true else {
                availableCount = 0
                return
            }
            // The Available tab shows the error; the badge just clears until Retry.
            do {
                for try await orders in session.orders.availableOrders() {
                    availableCount = orders.filter { $0.isDueForCouriers(at: .now) }.count
                }
            } catch {
                availableCount = 0
            }
        }
    }
}

#Preview {
    CourierTabView().environment(AppSession.mock(signedInAs: MockData.courier))
}
