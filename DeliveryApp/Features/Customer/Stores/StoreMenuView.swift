import SwiftUI

/// A store's page: banner, store info, a pinned category bar, and the menu grouped by category.
/// Tapping an item opens its options; the + button adds items without required choices
/// straight away. The cart bar at the bottom opens checkout.
struct StoreMenuView: View {
    let store: Store

    @Environment(AppSession.self) private var session
    @State private var sections: [MenuSection] = []
    @State private var selectedSection: String?
    @State private var errorMessage: String?
    @State private var hasLoaded = false
    /// True once the banner has scrolled under the navigation bar.
    @State private var isHeaderCollapsed = false
    /// An item from this store added while the cart holds another store's items.
    @State private var pendingChoice: ItemChoice?
    /// The item whose options sheet is open.
    @State private var openItem: MenuItem?
    @State private var favoriteError: String?

    private let bannerHeight: CGFloat = 240

    var body: some View {
        GeometryReader { outer in
            let topInset = outer.safeAreaInsets.top
            ScrollViewReader { proxy in
                ScrollView {
                    StretchyBanner(store: store, height: bannerHeight)
                        .onGeometryChange(for: Bool.self) { geo in
                            geo.frame(in: .scrollView).maxY < topInset + 20
                        } action: { collapsed in
                            withAnimation(.easeInOut(duration: 0.2)) { isHeaderCollapsed = collapsed }
                        }

                    StoreInfoHeader(store: store)
                        .background(.background, in: UnevenRoundedRectangle(topLeadingRadius: 24, topTrailingRadius: 24))
                        .padding(.top, -24)
                        // Leaves room for the pinned bar's spacer below without a visible gap.
                        .padding(.bottom, -topInset)

                    LazyVStack(alignment: .leading, spacing: 0, pinnedViews: [.sectionHeaders]) {
                        Section {
                            ForEach(sections) { section in
                                MenuSectionView(section: section, scrollAnchorOffset: topInset + 56, onAdd: quickAdd, onOpen: { openItem = $0 })
                            }
                        } header: {
                            VStack(spacing: 0) {
                                // Sits under the navigation bar once the bar is pinned.
                                Color.clear.frame(height: topInset)
                                if sections.count > 1 {
                                    CategoryBar(sections: sections, selection: selectedSection) { id in
                                        selectedSection = id
                                        withAnimation(.snappy) { proxy.scrollTo(id, anchor: .top) }
                                    }
                                }
                            }
                        }
                    }
                }
                .ignoresSafeArea(edges: .top)
            }
        }
        .overlay { overlay }
        .safeAreaInset(edge: .bottom) { CartBar() }
        .confirmationDialog(
            "Start a new cart?",
            isPresented: Binding(get: { pendingChoice != nil }, set: { if !$0 { pendingChoice = nil } }),
            titleVisibility: .visible,
            presenting: pendingChoice
        ) { choice in
            Button("Start new cart") {
                session.cart.startNew(with: choice.item, selection: choice.selection, note: choice.note,
                                      quantity: choice.quantity, from: store)
            }
            Button("Keep current cart", role: .cancel) {}
        } message: { choice in
            Text("Your cart has items from \(session.cart.store?.name ?? "another store"). Orders come from one store at a time. Clear it and add \(choice.item.name) from \(store.name)?")
        }
        .sheet(item: $openItem) { item in
            MenuItemSheet(item: item, onAdd: add)
        }
        .alert("Couldn't save favourite", isPresented: Binding(get: { favoriteError != nil }, set: { if !$0 { favoriteError = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(favoriteError ?? "")
        }
        .toolbar {
            if session.user?.role == .customer {
                ToolbarItem(placement: .primaryAction) {
                    FavoriteButton(store: store, onError: { favoriteError = $0 })
                }
            }
        }
        .navigationTitle(isHeaderCollapsed ? store.name : "")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(isHeaderCollapsed ? .visible : .hidden, for: .navigationBar)
        .task { await load() }
    }

    @ViewBuilder private var overlay: some View {
        if let errorMessage {
            ContentUnavailableView("Couldn't load menu", systemImage: "wifi.exclamationmark", description: Text(errorMessage))
        } else if !hasLoaded {
            ProgressView()
        } else if sections.isEmpty {
            ContentUnavailableView("No menu yet", systemImage: "menucard")
        }
    }

    /// The + button: adds one straight away, or opens the options when the item has any.
    private func quickAdd(_ item: MenuItem) {
        if item.hasOptions {
            openItem = item
        } else {
            add(ItemChoice(item: item))
        }
    }

    private func add(_ choice: ItemChoice) {
        let result = session.cart.add(choice.item, selection: choice.selection, note: choice.note,
                                      quantity: choice.quantity, from: store)
        if case .needsNewCart = result {
            pendingChoice = choice
        }
    }

    private func load() async {
        do {
            sections = MenuSection.group(try await session.stores.menu(storeID: store.id))
            selectedSection = selectedSection ?? sections.first?.id
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
        hasLoaded = true
    }
}

/// Store banner that stretches when the page is pulled down past the top.
private struct StretchyBanner: View {
    let store: Store
    let height: CGFloat

    var body: some View {
        GeometryReader { geo in
            let pull = max(0, geo.frame(in: .scrollView).minY)
            FoodArtwork(imageURL: store.imageURL, symbol: store.symbolName, seed: store.id, symbolSize: 64)
                .frame(width: geo.size.width, height: height + pull)
                .offset(y: -pull)
        }
        .frame(height: height)
    }
}

private struct StoreInfoHeader: View {
    @Environment(AppSession.self) private var session
    let store: Store

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            StoreLogo(store: store, size: 72)
                .padding(.top, -52)
            Text(store.name)
                .font(.title2.bold())
            Text(store.tagline)
                .foregroundStyle(.secondary)

            if let closed = store.closedText(at: .now) {
                Label(OrderSchedule.slots(for: store, from: .now).isEmpty
                      ? "\(closed). You can browse the menu, but orders open with the store."
                      : "\(closed). You can order now for a time when it's open.",
                      systemImage: "moon.zzz.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Brand.red)
            }

            HStack(spacing: 0) {
                info(store.deliveryTimeText, caption: "Delivery", symbol: "clock")
                Divider().frame(height: 32)
                deliveryFeeInfo
                Divider().frame(height: 32)
                info(store.cuisine, caption: "Cuisine", symbol: store.symbolName)
            }
            .padding(.vertical, 10)
            .background(Brand.yellow.opacity(0.18), in: RoundedRectangle(cornerRadius: 12))

            Label(store.address.line, systemImage: "mappin.and.ellipse")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .padding()
    }

    /// "US$49.00 / Delivery fee from" before a location is pinned; the exact fee after.
    @ViewBuilder private var deliveryFeeInfo: some View {
        switch session.deliveryFeeEstimate(for: store) {
        case let .exact(fee): info(fee == 0 ? "Free" : Money.format(fee), caption: "Delivery fee", symbol: "bicycle")
        case let .startingAt(fee): info(Money.format(fee), caption: "Delivery fee from", symbol: "bicycle")
        case .tooFar: info("Too far", caption: "From your location", symbol: "bicycle")
        }
    }

    private func info(_ value: String, caption: String, symbol: String) -> some View {
        VStack(spacing: 2) {
            Label(value, systemImage: symbol)
                .font(.subheadline.weight(.semibold))
                .labelStyle(.titleAndIcon)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Text(caption)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }
}

private struct CategoryBar: View {
    let sections: [MenuSection]
    let selection: String?
    let onSelect: (String) -> Void

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(sections) { section in
                        let isSelected = section.id == selection
                        Button {
                            onSelect(section.id)
                        } label: {
                            Text(section.title)
                                .font(.subheadline.weight(isSelected ? .semibold : .regular))
                                .padding(.horizontal, 14)
                                .padding(.vertical, 8)
                                .background(isSelected ? AnyShapeStyle(Brand.red) : AnyShapeStyle(.fill.tertiary), in: Capsule())
                                .foregroundStyle(isSelected ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
                        }
                        .buttonStyle(.plain)
                        .id("chip-\(section.id)")
                        .accessibilityAddTraits(isSelected ? .isSelected : [])
                    }
                }
                .padding(.horizontal)
                .padding(.vertical, 10)
            }
            .onChange(of: selection) { _, id in
                if let id { withAnimation { proxy.scrollTo("chip-\(id)", anchor: .center) } }
            }
        }
        .background(.bar)
        .overlay(alignment: .bottom) { Divider() }
    }
}

private struct MenuSectionView: View {
    let section: MenuSection
    /// Height of the pinned header; the scroll target sits this far above the section
    /// so a category tap lands the title just below the pinned bar.
    let scrollAnchorOffset: CGFloat
    let onAdd: (MenuItem) -> Void
    let onOpen: (MenuItem) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Color.clear
                .frame(height: scrollAnchorOffset)
                .id(section.id)
                .padding(.top, -scrollAnchorOffset)
            Text(section.title)
                .font(.title3.bold())
                .padding(.horizontal)
                .padding(.top, 20)
                .padding(.bottom, 4)
            ForEach(section.items) { item in
                MenuItemRow(item: item, onAdd: onAdd, onOpen: onOpen)
                Divider().padding(.leading)
            }
        }
    }
}

private struct MenuItemRow: View {
    let item: MenuItem
    let onAdd: (MenuItem) -> Void
    let onOpen: (MenuItem) -> Void

    @Environment(AppSession.self) private var session

    private var quantity: Int { session.cart.quantity(of: item.id) }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(item.name)
                    .font(.headline)
                if !item.details.isEmpty {
                    Text(item.details)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
                Spacer(minLength: 4)
                if item.isAvailable {
                    Text(item.priceText)
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(Brand.red)
                        .monospacedDigit()
                } else {
                    Text("Sold out")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 0)
            FoodArtwork(imageURL: item.imageURL, symbol: item.symbolName, seed: item.id, symbolSize: 28)
                .frame(width: 96, height: 96)
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .saturation(item.isAvailable ? 1 : 0)
                .overlay(alignment: .bottomTrailing) {
                    if item.isAvailable { addButton }
                }
        }
        .padding(.horizontal)
        .padding(.vertical, 12)
        .opacity(item.isAvailable ? 1 : 0.55)
        .contentShape(Rectangle())
        .onTapGesture { if item.isAvailable { onOpen(item) } }
        .accessibilityElement(children: .contain)
        .accessibilityAction(named: "Show options") { if item.isAvailable { onOpen(item) } }
        .sensoryFeedback(.increase, trigger: quantity)
    }

    /// "+" when the item isn't in the cart, otherwise the quantity; each tap adds one.
    private var addButton: some View {
        Button {
            onAdd(item)
        } label: {
            Group {
                if quantity > 0 {
                    Text("\(quantity)")
                        .font(.subheadline.weight(.heavy))
                        .monospacedDigit()
                } else {
                    Image(systemName: "plus")
                        .font(.subheadline.weight(.heavy))
                }
            }
            .foregroundStyle(.white)
            .frame(width: 34, height: 34)
            .background(Brand.red, in: Circle())
            .overlay(Circle().strokeBorder(.white, lineWidth: 2))
            .shadow(color: .black.opacity(0.2), radius: 2, y: 1)
        }
        .buttonStyle(.plain)
        .padding(6)
        .contentShape(Rectangle())
        .accessibilityLabel(quantity > 0 ? "Add another \(item.name), \(quantity) in cart" : "Add \(item.name) to cart")
    }
}

/// Heart that adds the store to, or removes it from, the customer's favourites.
struct FavoriteButton: View {
    let store: Store
    var compact = false
    let onError: (String) -> Void

    @Environment(AppSession.self) private var session

    var body: some View {
        let isFavorite = session.isFavorite(store)
        Button {
            Task {
                do {
                    try await session.toggleFavorite(store)
                } catch {
                    onError(error.localizedDescription)
                }
            }
        } label: {
            Image(systemName: isFavorite ? "heart.fill" : "heart")
                .foregroundStyle(isFavorite ? Brand.red : (compact ? .white : .primary))
                .font(compact ? .subheadline.weight(.bold) : .body)
                .frame(width: compact ? 32 : nil, height: compact ? 32 : nil)
                .background {
                    if compact { Circle().fill(.black.opacity(0.35)) }
                }
        }
        .buttonStyle(.plain)
        .sensoryFeedback(.selection, trigger: isFavorite)
        .accessibilityLabel(isFavorite ? "Remove \(store.name) from favourites" : "Add \(store.name) to favourites")
    }
}

#Preview {
    NavigationStack {
        StoreMenuView(store: MockData.stores[0])
    }
    .environment(AppSession.mock(signedInAs: MockData.customer))
    .environment(CustomerRouter())
}
