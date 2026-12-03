import MapKit
import SwiftUI

/// The customer's live view of their delivery: the store, the courier and their own pin on a
/// map, plus a rough arrival time. Shown while the order is accepted or picked up.
struct LiveTrackingMap: View {
    let order: Order

    @Environment(AppSession.self) private var session
    @State private var position: CourierPosition?
    @State private var camera: MapCameraPosition = .automatic

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Map(position: $camera) {
                if let store = order.storeAddress.coordinate {
                    Marker(order.storeName, systemImage: "storefront.fill", coordinate: store.clLocation)
                        .tint(Brand.yellow)
                }
                if let home = order.deliveryAddress.coordinate {
                    Marker("You", systemImage: "house.fill", coordinate: home.clLocation)
                        .tint(Brand.red)
                }
                if let position {
                    Annotation(order.courierName ?? "Courier", coordinate: position.coordinate.clLocation) {
                        Image(systemName: "bicycle")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(.white)
                            .frame(width: 32, height: 32)
                            .background(Brand.red, in: Circle())
                            .overlay(Circle().strokeBorder(.white, lineWidth: 2))
                            .shadow(radius: 2)
                            .opacity(position.isStale(at: .now) ? 0.5 : 1)
                    }
                }
            }
            .mapControls { }
            .frame(height: 200)
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .accessibilityLabel(accessibilitySummary)

            TimelineView(.periodic(from: .now, by: 30)) { context in
                Label(statusText(at: context.date), systemImage: position == nil ? "location.slash" : "clock")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(position == nil || position!.isStale(at: context.date) ? .secondary : .primary)
            }
        }
        .padding(.vertical, 4)
        .task(id: order.id) {
            do {
                for try await value in session.orders.courierPosition(orderID: order.id) {
                    position = value
                }
            } catch {
                // No map updates; the order screen itself still works.
            }
        }
    }

    private func statusText(at now: Date) -> String {
        guard let position else { return "Waiting for the courier's location" }
        if position.isStale(at: now) {
            return "Courier's location last updated \(position.updatedAt.formatted(.relative(presentation: .named)))"
        }
        guard let minutes = DeliveryETA.minutes(for: order, courierAt: position.coordinate) else {
            return "Courier on the way"
        }
        let where_ = order.status == .accepted ? "Courier heading to the store · " : ""
        return where_ + DeliveryETA.text(minutes: minutes)
    }

    private var accessibilitySummary: String {
        position == nil ? "Map of the store and your delivery spot" : "Map showing the courier, the store and your delivery spot"
    }
}

/// Courier's side: whether their location is reaching the customer.
struct SharingStatusRow: View {
    let state: CourierLocationSharer.State

    var body: some View {
        switch state {
        case .sharing:
            Label("Sharing your location with the customer", systemImage: "location.fill")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        case .denied:
            VStack(alignment: .leading, spacing: 4) {
                Label("Location is off, so the customer can't see you on the map.", systemImage: "location.slash.fill")
                    .font(.subheadline)
                    .foregroundStyle(Brand.red)
                if let settings = URL(string: UIApplication.openSettingsURLString) {
                    Link("Open Settings", destination: settings).font(.subheadline.weight(.semibold))
                }
            }
        case .idle:
            EmptyView()
        }
    }
}
