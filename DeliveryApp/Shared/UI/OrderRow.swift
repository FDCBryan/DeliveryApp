import SwiftUI

struct OrderRow: View {
    enum Perspective { case customer, courier }

    let order: Order
    let perspective: Perspective

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(order.storeName).font(.headline)
                Spacer()
                StatusBadge(order: order)
            }
            Text(detail)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            if order.isPickup || (order.scheduledFor != nil && order.status.isActive) {
                HStack(spacing: 8) {
                    if order.isPickup {
                        Label("Pickup", systemImage: "bag")
                    }
                    if let scheduledFor = order.scheduledFor, order.status.isActive {
                        Label(OrderSchedule.text(for: scheduledFor), systemImage: "calendar.badge.clock")
                    }
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(Brand.red)
            }
            HStack {
                Text("\(order.itemCount) item\(order.itemCount == 1 ? "" : "s") · \(Money.format(order.total))")
                Spacer()
                Text(order.createdAt, format: .relative(presentation: .named))
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .padding(.vertical, 2)
    }

    private var detail: String {
        switch perspective {
        case .customer: order.items.map { "\($0.quantity)× \($0.name)" }.joined(separator: ", ")
        case .courier: "Drop-off: \(order.deliveryAddress.line)"
        }
    }
}
