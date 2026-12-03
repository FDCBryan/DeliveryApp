import SwiftUI

/// The courier's current delivery (at most one in v1), with its action button.
/// When it's delivered, shows a short completion screen.
struct ActiveDeliveryView: View {
    @Environment(AppSession.self) private var session
    @Environment(CourierRouter.self) private var router
    @State private var active: Order?
    @State private var justCompleted: Order?
    @State private var hasLoaded = false
    @State private var loadError: String?
    @State private var locationSharer = CourierLocationSharer()

    var body: some View {
        NavigationStack {
            Group {
                if let loadError {
                    LoadFailedView(title: "Couldn't load your delivery", message: loadError) {
                        self.loadError = nil
                        router.reloadToken += 1
                    }
                    .navigationTitle("Active")
                } else if let active {
                    OrderDetailView(orderID: active.id, sharingState: locationSharer.state)
                } else if let justCompleted {
                    completion(justCompleted)
                } else if hasLoaded {
                    ContentUnavailableView {
                        Label("No active delivery", systemImage: "bicycle")
                    } description: {
                        Text("Accept an order from the Available tab.")
                    } actions: {
                        Button("See available orders") { router.tab = .available }
                            .buttonStyle(.borderedProminent)
                    }
                    .navigationTitle("Active")
                } else {
                    ProgressView()
                }
            }
            .task(id: "\(session.user?.id ?? "-")/\(router.reloadToken)") {
                guard let user = session.user else { return }
                do {
                    for try await orders in session.orders.courierOrders(courierID: user.id) {
                        let current = orders.first(where: \.status.isActive)
                        if let previous = active, current?.id != previous.id,
                           let finished = orders.first(where: { $0.id == previous.id }), finished.status == .delivered {
                            justCompleted = finished
                        }
                        if current != nil { justCompleted = nil }
                        active = current
                        hasLoaded = true
                    }
                } catch {
                    loadError = error.localizedDescription
                }
            }
            // Shares the courier's position while this delivery is on its way; a new order,
            // or none, cancels the task and stops location updates.
            .task(id: active?.isBeingTracked == true ? active?.id : nil) {
                guard let active, active.isBeingTracked else { return }
                await locationSharer.share(orderID: active.id, using: session.orders)
            }
        }
    }

    private func completion(_ order: Order) -> some View {
        ContentUnavailableView {
            Label("Delivery complete", systemImage: "checkmark.seal.fill")
                .foregroundStyle(Brand.red)
        } description: {
            Text("Delivered \(order.storeName) order to \(order.customerName). Cash collected: \(Money.format(order.total)).")
        } actions: {
            Button("Find next order") {
                justCompleted = nil
                router.tab = .available
            }
            .buttonStyle(.borderedProminent)
        }
        .navigationTitle("Active")
    }
}

/// Finished deliveries (delivered or cancelled), newest first, with earnings from delivery
/// fees by day and week.
struct DeliveryHistoryView: View {
    @Environment(AppSession.self) private var session
    @Environment(CourierRouter.self) private var router
    @State private var orders: [Order] = []
    @State private var hasLoaded = false
    @State private var loadError: String?

    private var delivered: [Order] { orders.filter { $0.status == .delivered } }

    var body: some View {
        NavigationStack {
            List {
                if !delivered.isEmpty, let user = session.user {
                    earnings(CourierEarnings(orders: delivered, courierID: user.id, now: .now))
                    Section {
                        LabeledContent("Deliveries", value: "\(delivered.count)")
                        LabeledContent("Cash collected", value: Money.format(delivered.reduce(0) { $0 + $1.total }))
                    } header: {
                        Text("All time")
                    } footer: {
                        Text("Cash collected includes the food, which goes to the store.")
                    }
                    .monospacedDigit()
                }
                Section {
                    ForEach(orders) { order in
                        NavigationLink(value: order.id) {
                            OrderRow(order: order, perspective: .courier)
                        }
                    }
                }
            }
            .overlay {
                if let loadError {
                    LoadFailedView(title: "Couldn't load your history", message: loadError) {
                        self.loadError = nil
                        router.reloadToken += 1
                    }
                } else if hasLoaded && orders.isEmpty {
                    ContentUnavailableView("No deliveries yet", systemImage: "clock")
                }
            }
            .navigationTitle("History")
            .navigationDestination(for: String.self) { OrderDetailView(orderID: $0) }
            .task(id: "\(session.user?.id ?? "-")/\(router.reloadToken)") {
                guard let user = session.user else { return }
                do {
                    for try await value in session.orders.courierOrders(courierID: user.id) {
                        orders = value.filter { !$0.status.isActive }
                        hasLoaded = true
                    }
                } catch {
                    loadError = error.localizedDescription
                }
            }
        }
    }
}

extension DeliveryHistoryView {
    /// Today and this week up top, then the last two weeks day by day.
    private func earnings(_ earnings: CourierEarnings) -> some View {
        Section {
            HStack {
                earningsTile("Today", Money.format(earnings.today))
                Divider()
                earningsTile("This week", Money.format(earnings.thisWeek),
                             detail: "\(earnings.deliveriesThisWeek) deliver\(earnings.deliveriesThisWeek == 1 ? "y" : "ies")")
            }
            .padding(.vertical, 4)
            ForEach(earnings.days.prefix(14)) { day in
                LabeledContent {
                    Text(Money.format(day.fees))
                } label: {
                    Text(day.date, format: Date.FormatStyle(timeZone: WeeklyHours.timeZone).weekday(.abbreviated).day().month(.abbreviated))
                    Text("\(day.deliveries) deliver\(day.deliveries == 1 ? "y" : "ies")")
                }
            }
        } header: {
            Text("Earnings")
        } footer: {
            Text("Delivery fees from delivered orders.")
        }
        .monospacedDigit()
    }

    private func earningsTile(_ title: String, _ value: String, detail: String? = nil) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(value).font(.title2.weight(.bold))
            if let detail {
                Text(detail).font(.caption).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

#Preview {
    DeliveryHistoryView()
        .environment(AppSession.mock(signedInAs: MockData.courier))
        .environment(CourierRouter())
}
