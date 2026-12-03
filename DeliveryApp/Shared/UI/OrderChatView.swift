import SwiftUI

/// Chat between an order's customer and courier. Open while the order is on its way; after
/// that the messages stay readable. Messages arrive live while the screen is open (push
/// notifications for them come with roadmap Phase 8).
struct OrderChatView: View {
    let order: Order

    @Environment(AppSession.self) private var session
    @State private var messages: [ChatMessage] = []
    @State private var draft = ""
    @State private var isSending = false
    @State private var errorMessage: String?
    @State private var loadError: String?
    @State private var attempt = 0
    @FocusState private var isComposing: Bool

    private var otherName: String {
        session.user?.id == order.customerID ? (order.courierName ?? "Courier") : order.customerName
    }

    var body: some View {
        Group {
            if let loadError {
                LoadFailedView(title: "Couldn't load messages", message: loadError) {
                    self.loadError = nil
                    attempt += 1
                }
            } else {
                messageList
            }
        }
        .navigationTitle(otherName)
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) { composer }
        .task(id: "\(order.id)/\(attempt)") {
            do {
                for try await value in session.orders.messages(orderID: order.id) {
                    messages = value
                }
            } catch {
                loadError = error.localizedDescription
            }
        }
    }

    private var messageList: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 8) {
                    if messages.isEmpty {
                        Text(order.chatIsOpen
                             ? "Send \(otherName) a message about this order."
                             : "No messages on this order.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .padding(.top, 40)
                    }
                    ForEach(messages) { message in
                        MessageBubble(message: message, isMine: message.senderID == session.user?.id)
                            .id(message.id)
                    }
                }
                .padding()
            }
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: messages.last?.id) { _, id in
                if let id { withAnimation { proxy.scrollTo(id, anchor: .bottom) } }
            }
            .onAppear {
                if let id = messages.last?.id { proxy.scrollTo(id, anchor: .bottom) }
            }
        }
    }

    @ViewBuilder private var composer: some View {
        if order.chatIsOpen {
            VStack(spacing: 4) {
                if let errorMessage {
                    Text(errorMessage)
                        .font(.footnote)
                        .foregroundStyle(Brand.red)
                }
                HStack(alignment: .bottom, spacing: 8) {
                    TextField("Message", text: $draft, axis: .vertical)
                        .lineLimit(1...5)
                        .focused($isComposing)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 9)
                        .background(.fill.tertiary, in: RoundedRectangle(cornerRadius: 18))
                        .onChange(of: draft) { _, text in
                            if text.count > ChatMessage.maxLength { draft = String(text.prefix(ChatMessage.maxLength)) }
                        }
                    Button(action: send) {
                        Image(systemName: isSending ? "ellipsis" : "arrow.up")
                            .font(.headline)
                            .foregroundStyle(.white)
                            .frame(width: 36, height: 36)
                            .background(Brand.red.opacity(canSend ? 1 : 0.4), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .disabled(!canSend)
                    .accessibilityLabel("Send")
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 8)
            .background(.bar)
        } else {
            Text("This chat closed when the order finished.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(.bar)
        }
    }

    private var canSend: Bool {
        !isSending && ChatMessage.clean(draft) != nil
    }

    private func send() {
        guard canSend, let user = session.user else { return }
        let text = draft
        isSending = true
        errorMessage = nil
        Task {
            defer { isSending = false }
            do {
                _ = try await session.orders.sendMessage(text, orderID: order.id, from: user)
                draft = ""
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
}

private struct MessageBubble: View {
    let message: ChatMessage
    let isMine: Bool

    var body: some View {
        HStack {
            if isMine { Spacer(minLength: 48) }
            VStack(alignment: isMine ? .trailing : .leading, spacing: 2) {
                Text(message.text)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .foregroundStyle(isMine ? .white : .primary)
                    .background(isMine ? AnyShapeStyle(Brand.red) : AnyShapeStyle(.fill.tertiary),
                                in: RoundedRectangle(cornerRadius: 16))
                Text(message.sentAt, format: .dateTime.hour().minute())
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            if !isMine { Spacer(minLength: 48) }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(isMine ? "You" : message.senderName): \(message.text)")
    }
}
