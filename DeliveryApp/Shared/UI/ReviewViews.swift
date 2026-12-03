import SwiftUI

/// On a delivered or collected order: the customer's rating, or a button to leave one.
struct ReviewSection: View {
    let order: Order

    @Environment(AppSession.self) private var session
    @State private var review: Review?
    @State private var hasLoaded = false
    @State private var isRating = false

    var body: some View {
        Section("Your rating") {
            if let review {
                StarsRow(title: order.storeName, stars: review.storeStars)
                if let courierStars = review.courierStars {
                    StarsRow(title: review.courierName ?? "Courier", stars: courierStars)
                }
                if let comment = review.comment {
                    Text("“\(comment)”").italic().foregroundStyle(.secondary)
                }
            } else if hasLoaded {
                Button {
                    isRating = true
                } label: {
                    Label("Rate this order", systemImage: "star.bubble.fill")
                        .foregroundStyle(Brand.red)
                }
            } else {
                ProgressView()
            }
        }
        .task(id: order.id) {
            review = try? await session.orders.review(orderID: order.id)
            hasLoaded = true
        }
        .sheet(isPresented: $isRating) {
            RateOrderSheet(order: order) { review = $0 }
        }
    }
}

private struct StarsRow: View {
    let title: String
    let stars: Int

    var body: some View {
        LabeledContent(title) {
            StarsView(stars: stars)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(title): \(stars) out of 5 stars")
    }
}

struct StarsView: View {
    let stars: Int

    var body: some View {
        HStack(spacing: 2) {
            ForEach(Review.stars, id: \.self) { index in
                Image(systemName: index <= stars ? "star.fill" : "star")
                    .foregroundStyle(index <= stars ? Brand.yellow : .secondary)
            }
        }
        .font(.subheadline)
    }
}

/// Stars you tap, 1 to 5.
private struct StarPicker: View {
    let title: String
    @Binding var stars: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.headline)
            HStack(spacing: 10) {
                ForEach(Review.stars, id: \.self) { index in
                    Button {
                        stars = index
                    } label: {
                        Image(systemName: index <= stars ? "star.fill" : "star")
                            .font(.title)
                            .foregroundStyle(index <= stars ? Brand.yellow : .secondary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(index) star\(index == 1 ? "" : "s")")
                    .accessibilityAddTraits(index == stars ? .isSelected : [])
                }
            }
        }
        .padding(.vertical, 4)
    }
}

/// Rates the store and, for deliveries, the courier. Sent once; can't be changed afterwards.
struct RateOrderSheet: View {
    let order: Order
    let onSaved: (Review) -> Void

    @Environment(AppSession.self) private var session
    @Environment(\.dismiss) private var dismiss
    @State private var storeStars = 0
    @State private var courierStars = 0
    @State private var comment = ""
    @State private var isSaving = false
    @State private var errorMessage: String?

    private var hasCourier: Bool { order.courierID != nil }
    private var canSend: Bool { !isSaving && storeStars > 0 && (!hasCourier || courierStars > 0) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    StarPicker(title: order.storeName, stars: $storeStars)
                    if hasCourier {
                        StarPicker(title: order.courierName ?? "Courier", stars: $courierStars)
                    }
                }
                Section {
                    TextField("Anything to add? (optional)", text: $comment, axis: .vertical)
                        .lineLimit(3...6)
                        .onChange(of: comment) { _, text in
                            if text.count > Review.commentLimit { comment = String(text.prefix(Review.commentLimit)) }
                        }
                } footer: {
                    Text("The store sees your rating and comment. Ratings can't be changed after you send them.")
                }
                if let errorMessage {
                    Section {
                        Label(errorMessage, systemImage: "exclamationmark.triangle.fill").foregroundStyle(Brand.red)
                    }
                }
            }
            .navigationTitle("Rate your order")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Send", action: send).disabled(!canSend)
                }
            }
        }
    }

    private func send() {
        isSaving = true
        errorMessage = nil
        Task {
            defer { isSaving = false }
            do {
                let review = try await session.rate(order, storeStars: storeStars,
                                                    courierStars: hasCourier ? courierStars : nil, comment: comment)
                onSaved(review)
                dismiss()
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
}
