import SwiftUI

struct StatusBadge: View {
    let order: Order

    private var status: OrderStatus { order.status }

    /// While the order waits for a courier, the store's progress says more than "Placed".
    private var title: String {
        if status == .placed, let storeStatus = order.storeStatus, storeStatus != .rejected {
            return storeStatus.title
        }
        if status == .cancelled, order.storeStatus == .rejected { return StoreStatus.rejected.title }
        return order.statusTitle
    }

    var body: some View {
        Text(title)
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(color.opacity(0.15), in: Capsule())
            .foregroundStyle(color)
    }

    private var color: Color {
        switch status {
        case .placed: .orange
        case .accepted, .pickedUp: .blue
        case .delivered: .green
        case .cancelled: .secondary
        }
    }
}
