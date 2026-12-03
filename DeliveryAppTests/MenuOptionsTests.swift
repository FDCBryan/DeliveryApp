import Foundation
import Testing
@testable import DeliveryApp

/// Item options, special instructions, dish search and favourite stores (roadmap Phase 2).
struct MenuOptionsTests {
    let pizzaStore = MockData.stores.first { $0.id == "store-pizza" }!
    let burgerStore = MockData.stores.first { $0.id == "store-burger" }!
    var margherita: MenuItem { MockData.menuItems.first { $0.id == "pizza-margherita" }! } // 1499, size required
    var cheeseburger: MenuItem { MockData.menuItems.first { $0.id == "burger-cheese" }! } // 1199, add-ons up to 3
    var classic: MenuItem { MockData.menuItems.first { $0.id == "burger-classic" }! }

    @Test func chosenOptionsFollowTheGroupLimits() throws {
        #expect(throws: ItemChoiceError.tooFew(group: "Size", minimum: 1)) { try margherita.chosenOptions([:]) }
        #expect(throws: ItemChoiceError.tooMany(group: "Extras", maximum: 2)) {
            try MenuItem(id: "x", storeID: "s", name: "X", price: 0, isAvailable: true, optionGroups: [
                OptionGroup(id: "extras", name: "Extras", minChoices: 0, maxChoices: 2, options: [
                    .init(id: "a", name: "A", price: 0), .init(id: "b", name: "B", price: 0), .init(id: "c", name: "C", price: 0),
                ]),
            ]).chosenOptions(["extras": ["a", "b", "c"]])
        }
        #expect(throws: ItemChoiceError.unknownOption) { try margherita.chosenOptions(["size": ["16"]]) }
        #expect(throws: ItemChoiceError.unknownOption) { try classic.chosenOptions(["size": ["10"]]) }

        let chosen = try margherita.chosenOptions(["size": ["14"], "extras": ["chili", "burrata"]])
        // Menu order, not tap order.
        #expect(chosen.map(\.name) == ["14-inch", "Burrata", "Chili oil"])
        #expect(margherita.unitPrice(with: chosen) == 1499 + 500 + 350 + 50)
        #expect(try classic.chosenOptions([:]).isEmpty)
    }

    @Test func groupRulesAndFromPrices() {
        let size = margherita.groups[0]
        #expect(size.ruleText == "Required · Choose 1")
        #expect(cheeseburger.groups[0].ruleText == "Optional · Up to 3")
        #expect(OptionGroup(id: "g", name: "G", minChoices: 1, maxChoices: 2, options: []).ruleText == "Required · Choose 1–2")
        // Cheapest required size is free, but extras can cost more.
        #expect(margherita.priceText == "from " + Money.format(1499))
        #expect(classic.priceText == Money.format(classic.price))
    }

    @Test func requiredOptionsKeepItemsOutOfTheCart() {
        var cart = Cart()
        #expect(cart.add(margherita, from: pizzaStore) == .invalidChoice(.tooFew(group: "Size", minimum: 1)))
        #expect(cart.isEmpty)
        #expect(cart.store == nil)
    }

    @Test func differentOptionsOrNotesMakeSeparateLines() {
        var cart = Cart()
        cart.add(margherita, selection: ["size": ["10"]], from: pizzaStore)
        cart.add(margherita, selection: ["size": ["10"]], from: pizzaStore)
        cart.add(margherita, selection: ["size": ["14"]], quantity: 2, from: pizzaStore)
        cart.add(margherita, selection: ["size": ["10"]], note: "  well done  ", from: pizzaStore)
        #expect(cart.lines.map(\.quantity) == [2, 2, 1])
        #expect(cart.lines[2].note == "well done")
        #expect(cart.quantity(of: margherita.id) == 5)
        #expect(cart.subtotal == 1499 * 3 + 1999 * 2)

        let items = cart.orderItems
        #expect(items[1].unitPrice == 1999)
        #expect(items[1].optionsText == "14-inch")
        #expect(items[2].note == "well done")
        #expect(items[0].options == [ChosenOption(group: "Size", name: "10-inch", price: 0)])
    }

    @Test func notesAreTrimmedCappedAndBlankIsNil() {
        #expect(Note.clean("   ", limit: 10) == nil)
        #expect(Note.clean(" hi ", limit: 10) == "hi")
        #expect(Note.clean(String(repeating: "a", count: 400), limit: Note.orderLimit)?.count == Note.orderLimit)
        var cart = Cart()
        cart.add(classic, note: "\n", from: burgerStore)
        #expect(cart.lines[0].note == nil)
    }

    @Test func clearingTheCartDropsTheStoreNote() {
        var cart = Cart()
        cart.add(classic, from: burgerStore)
        cart.storeNote = "Extra napkins"
        cart.setQuantity(0, for: cart.lines[0].id)
        #expect(cart.storeNote.isEmpty)
    }

    @Test func orderKeepsOptionsAndStoreNote() throws {
        let items = [OrderItem(margherita, quantity: 1, options: [ChosenOption(group: "Size", name: "14-inch", price: 500)], note: "Cut in 8")]
        let order = try Order.new(id: "o1", customer: Fixture.customer, store: Fixture.store, items: items,
                                  deliveryAddress: Fixture.address, quote: Fixture.quote, storeNote: "  Ring twice ", now: Fixture.now)
        #expect(order.subtotal == 1999)
        #expect(order.storeNote == "Ring twice")

        let decoded = try FirestoreCoding.decode(Order.self, from: FirestoreCoding.encode(order), id: "o1")
        #expect(decoded == order)
        let blank = try Order.new(id: "o2", customer: Fixture.customer, store: Fixture.store, items: Fixture.items,
                                  deliveryAddress: Fixture.address, quote: Fixture.quote, storeNote: " ", now: Fixture.now)
        #expect(blank.storeNote == nil)
        #expect(try FirestoreCoding.encode(blank)["storeNote"] == nil)
        #expect(try FirestoreCoding.encode(Fixture.items[0])["options"] == nil)
    }

    @Test func menuItemsWithoutOptionsStillDecode() throws {
        var document = try FirestoreCoding.encode(classic)
        document["optionGroups"] = nil
        #expect(try FirestoreCoding.decode(MenuItem.self, from: document, id: classic.id).groups.isEmpty)
        let withOptions = try FirestoreCoding.decode(MenuItem.self, from: FirestoreCoding.encode(margherita), id: margherita.id)
        #expect(withOptions == margherita)
    }

    @Test func checkoutSendsOptionsAndTheStoreNote() async throws {
        let session = AppSession.mock(signedInAs: MockData.customer)
        session.cart.add(cheeseburger, selection: ["addons": ["bacon"]], note: "No pickles", from: burgerStore)
        session.cart.storeNote = "Leave at the gate"
        let fee = try #require(try session.deliveryQuote(to: MockData.anaHome)).fee
        let order = try await session.checkout(deliveryAddress: MockData.anaHome, shownFee: fee)
        #expect(order.items.first?.unitPrice == 1199 + 150)
        #expect(order.items.first?.note == "No pickles")
        #expect(order.storeNote == "Leave at the gate")
        #expect(session.cart.storeNote.isEmpty)
    }
}

struct MenuSearchTests {
    let stores = MockData.stores.filter(\.isOpen)
    let menus = Dictionary(grouping: MockData.menuItems, by: \.storeID)

    @Test func findsDishesByNameBeforeDescriptionOrCategory() {
        let matches = MenuSearch.matches(for: "chicken", stores: stores, menus: menus)
        // Spicy Wings matches only by its "Chicken" category, so it comes after the name matches.
        #expect(matches.map(\.item.name) == ["Crispy Chicken Burger", "Chicken Quinoa Bowl", "2-Piece Fried Chicken", "Chicken Rice Meal", "Spicy Wings (6)"])
        #expect(matches[2].store.id == "store-chicken")
    }

    @Test func skipsSoldOutAndShortQueries() {
        #expect(MenuSearch.matches(for: "c", stores: stores, menus: menus).isEmpty)
        #expect(MenuSearch.matches(for: "Vanilla Shake", stores: stores, menus: menus).isEmpty) // sold out
        #expect(MenuSearch.matches(for: "taco", stores: stores, menus: menus).isEmpty) // closed store not listed
    }

    @Test func storesWithMatchingDishes() {
        #expect(MenuSearch.storeIDs(for: "latte", stores: stores, menus: menus) == ["store-bakery"])
        #expect(MenuSearch.storeIDs(for: " ", stores: stores, menus: menus).isEmpty)
    }
}

struct FavoriteStoreTests {
    let burger = MockData.stores[0]
    let noodle = MockData.stores[1]

    @Test func togglingAddsNewestFirstAndRemoves() async throws {
        let auth = InMemoryAuthRepository(seed: MockData.accounts)
        let session = AppSession(auth: auth, stores: InMemoryStoreRepository(stores: MockData.stores, menuItems: MockData.menuItems),
                                 orders: InMemoryOrderRepository())
        try await session.signIn(email: "customer@demo.test", password: MockData.demoPassword)
        try await session.toggleFavorite(burger)
        try await session.toggleFavorite(noodle)
        #expect(session.user?.favoriteStoreIDs == [noodle.id, burger.id])
        #expect(session.isFavorite(burger))

        try await session.toggleFavorite(burger)
        #expect(!session.isFavorite(burger))

        // Saved with the account, so they come back after signing in again.
        session.signOut()
        try await session.signIn(email: "customer@demo.test", password: MockData.demoPassword)
        #expect(session.user?.favoriteStoreIDs == [noodle.id])
    }

    @Test func demoSessionCanSaveFavorites() async throws {
        let session = AppSession.mock(signedInAs: MockData.customer)
        try await session.toggleFavorite(burger)
        #expect(session.isFavorite(burger))
    }

    @Test func couriersHaveNoFavorites() async {
        let session = AppSession.mock(signedInAs: MockData.courier)
        await #expect(throws: OrderError.notAllowed) { try await session.toggleFavorite(burger) }
    }

    @Test func profileWithoutFavoritesDecodes() throws {
        let document: [String: Any] = ["id": "u", "role": "customer", "name": "Ana", "phone": "1"]
        #expect(try FirestoreCoding.decode(AppUser.self, from: document, id: "u").favoriteStoreIDs == nil)
        #expect(try FirestoreCoding.encode(MockData.customer)["favoriteStoreIDs"] == nil)
    }
}
