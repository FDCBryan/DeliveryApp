import Foundation

/// Sample stores, menus, demo accounts and orders for M1–M3. Nothing here is real data.
enum MockData {
    static let demoPassword = "demo-pass-1"

    static let customer = AppUser(id: "user-customer-1", role: .customer, name: "Ana Reyes", phone: "555-0101")
    static let courier = AppUser(id: "user-courier-1", role: .courier, name: "Ben Cruz", phone: "555-0202",
                                 isApproved: true, isOnline: true)
    /// A courier who has signed up but isn't approved yet.
    static let newCourier = AppUser(id: "user-courier-2", role: .courier, name: "Dan Santos", phone: "555-0404")
    static let otherCustomer = AppUser(id: "user-customer-2", role: .customer, name: "Carla Lim", phone: "555-0303")

    static let accounts: [(email: String, password: String, user: AppUser)] = [
        ("customer@demo.test", demoPassword, customer),
        ("courier@demo.test", demoPassword, courier),
        ("carla@demo.test", demoPassword, otherCustomer),
        ("newcourier@demo.test", demoPassword, newCourier),
    ]

    static let stores: [Store] = [
        Store(id: "store-burger", name: "Burger Barn", address: Address(line: "12 Main St", latitude: 14.5547, longitude: 121.0244), isOpen: true,
              cuisine: "Burgers", deliveryMinutes: 25, tagline: "Smash burgers, fries and shakes", isFeatured: true),
        Store(id: "store-noodle", name: "Noodle House", address: Address(line: "48 Market Ave", latitude: 14.5636, longitude: 121.0332), isOpen: true,
              cuisine: "Noodles", deliveryMinutes: 30, tagline: "Ramen, pho and dumplings"),
        Store(id: "store-bakery", name: "Corner Bakery", address: Address(line: "3 Elm Rd", latitude: 14.5512, longitude: 121.017), isOpen: true,
              cuisine: "Bakery", deliveryMinutes: 20, tagline: "Fresh bread, pastries and coffee"),
        Store(id: "store-pizza", name: "Slice Society", address: Address(line: "77 Bay St", latitude: 14.5378, longitude: 121.0014), isOpen: true,
              cuisine: "Pizza", deliveryMinutes: 35, tagline: "Wood-fired pizza by the slice or pie", isFeatured: true),
        Store(id: "store-bowls", name: "Green Bowl Co.", address: Address(line: "5 River Walk", latitude: 14.5583, longitude: 121.0451), isOpen: true,
              cuisine: "Healthy", deliveryMinutes: 20, tagline: "Salads, grain bowls and juices"),
        Store(id: "store-chicken", name: "Crispy Coop", address: Address(line: "210 North Rd", latitude: 14.5764, longitude: 121.0352), isOpen: true,
              cuisine: "Chicken", deliveryMinutes: 25, tagline: "Fried chicken, rice meals and sides", isFeatured: true),
        Store(id: "store-closed", name: "Late Night Tacos", address: Address(line: "90 Harbor Blvd", latitude: 14.5306, longitude: 120.9955), isOpen: false,
              cuisine: "Mexican", deliveryMinutes: 30, tagline: "Tacos and burritos after dark"),
    ]

    static let menuItems: [MenuItem] = addingOptions(to:
        menu("store-burger", [
            ("burger-classic", "Burgers", "Classic Burger", 899, "Beef patty, cheddar, lettuce, tomato, house sauce", true, true),
            ("burger-cheese", "Burgers", "Double Cheeseburger", 1199, "Two smashed patties, double cheese, pickles, onions", true, true),
            ("burger-chicken", "Burgers", "Crispy Chicken Burger", 999, "Buttermilk chicken, slaw, spicy mayo", false, true),
            ("burger-fries", "Sides", "Fries", 349, "Skin-on fries with sea salt", true, true),
            ("burger-rings", "Sides", "Onion Rings", 449, "Beer-battered, with ranch dip", false, true),
            ("burger-shake", "Drinks", "Vanilla Shake", 499, "Thick shake with real vanilla", false, false),
            ("burger-cola", "Drinks", "Cola", 199, "330 ml can", false, true),
        ])
        + menu("store-noodle", [
            ("noodle-ramen", "Noodle Soups", "Shoyu Ramen", 1299, "Soy broth, chashu pork, egg, bamboo, scallion", true, true),
            ("noodle-pho", "Noodle Soups", "Beef Pho", 1349, "Slow-cooked beef broth, rice noodles, herbs", true, true),
            ("noodle-tantan", "Noodle Soups", "Spicy Tantanmen", 1399, "Sesame-chili broth, minced pork, bok choy", false, true),
            ("noodle-dumpling", "Small Plates", "Pork Dumplings (6)", 699, "Pan-fried, with black vinegar dip", true, true),
            ("noodle-bun", "Small Plates", "Pork Belly Bao (2)", 799, "Steamed buns, hoisin, cucumber", false, true),
            ("noodle-tea", "Drinks", "Iced Jasmine Tea", 299, "Lightly sweetened", false, true),
        ])
        + menu("store-bakery", [
            ("bakery-croissant", "Pastries", "Butter Croissant", 325, "Flaky, all-butter, baked this morning", true, true),
            ("bakery-pain", "Pastries", "Pain au Chocolat", 375, "Croissant dough with dark chocolate", false, true),
            ("bakery-sourdough", "Bread", "Sourdough Loaf", 799, "24-hour fermented country loaf", false, true),
            ("bakery-baguette", "Bread", "Baguette", 399, "Crisp crust, open crumb", false, true),
            ("bakery-coffee", "Coffee", "Latte", 450, "Double shot with steamed milk", true, true),
            ("bakery-americano", "Coffee", "Americano", 350, "Double shot with hot water", false, true),
        ])
        + menu("store-pizza", [
            ("pizza-margherita", "Pizzas", "Margherita", 1499, "Tomato, fior di latte, basil, olive oil", true, true),
            ("pizza-pepperoni", "Pizzas", "Pepperoni", 1699, "Tomato, mozzarella, spicy pepperoni", true, true),
            ("pizza-funghi", "Pizzas", "Funghi", 1599, "Mushrooms, garlic cream, thyme", false, true),
            ("pizza-garlic", "Sides", "Garlic Knots (6)", 599, "With marinara dip", false, true),
            ("pizza-caesar", "Sides", "Caesar Salad", 899, "Romaine, parmesan, croutons", false, false),
        ])
        + menu("store-bowls", [
            ("bowl-salmon", "Bowls", "Salmon Poke Bowl", 1499, "Salmon, rice, edamame, avocado, ponzu", true, true),
            ("bowl-chicken", "Bowls", "Chicken Quinoa Bowl", 1299, "Grilled chicken, quinoa, roasted veg, tahini", true, true),
            ("bowl-greens", "Salads", "Super Greens", 1099, "Kale, spinach, seeds, lemon dressing", false, true),
            ("bowl-juice", "Juices", "Green Juice", 599, "Apple, cucumber, celery, ginger", false, true),
        ])
        + menu("store-chicken", [
            ("chicken-2pc", "Chicken", "2-Piece Fried Chicken", 899, "Crispy, juicy, with gravy", true, true),
            ("chicken-wings", "Chicken", "Spicy Wings (6)", 799, "Tossed in house hot sauce", true, true),
            ("chicken-rice", "Rice Meals", "Chicken Rice Meal", 699, "1 piece chicken, rice, gravy", false, true),
            ("chicken-fries", "Sides", "Cajun Fries", 349, "Seasoned fries", false, true),
            ("chicken-iced-tea", "Drinks", "Iced Tea", 199, "House-brewed", false, true),
        ])
        + menu("store-closed", [
            ("taco-alpastor", "Tacos", "Al Pastor Taco", 399, "Pork, pineapple, onion, cilantro", true, true),
        ]))

    /// Sample option groups: required choices (size, spice) and optional add-ons.
    static let sampleOptions: [String: [OptionGroup]] = [
        "burger-cheese": [
            OptionGroup(id: "addons", name: "Add-ons", minChoices: 0, maxChoices: 3, options: [
                .init(id: "bacon", name: "Bacon", price: 150),
                .init(id: "cheese", name: "Extra cheese", price: 100),
                .init(id: "egg", name: "Fried egg", price: 120),
            ]),
        ],
        "noodle-pho": [
            OptionGroup(id: "spice", name: "Spice level", minChoices: 1, maxChoices: 1, options: [
                .init(id: "mild", name: "Mild", price: 0),
                .init(id: "medium", name: "Medium", price: 0),
                .init(id: "hot", name: "Hot", price: 0),
            ]),
        ],
        "pizza-margherita": [
            OptionGroup(id: "size", name: "Size", minChoices: 1, maxChoices: 1, options: [
                .init(id: "10", name: "10-inch", price: 0),
                .init(id: "14", name: "14-inch", price: 500),
            ]),
            OptionGroup(id: "extras", name: "Extras", minChoices: 0, maxChoices: 2, options: [
                .init(id: "burrata", name: "Burrata", price: 350),
                .init(id: "chili", name: "Chili oil", price: 50),
            ]),
        ],
        "bakery-americano": [
            OptionGroup(id: "milk", name: "Milk", minChoices: 0, maxChoices: 1, options: [
                .init(id: "oat", name: "Oat milk", price: 75),
                .init(id: "fresh", name: "Fresh milk", price: 50),
            ]),
        ],
    ]

    private static func addingOptions(to items: [MenuItem]) -> [MenuItem] {
        items.map { item in
            var item = item
            item.optionGroups = sampleOptions[item.id]
            return item
        }
    }

    private static func menu(
        _ storeID: String,
        _ rows: [(id: String, category: String, name: String, price: Int, details: String, popular: Bool, available: Bool)]
    ) -> [MenuItem] {
        rows.enumerated().map { index, row in
            MenuItem(id: row.id, storeID: storeID, name: row.name, price: row.price, isAvailable: row.available,
                     category: row.category, details: row.details, isPopular: row.popular, sortOrder: index)
        }
    }

    /// Sample delivery locations, a few km from the sample stores.
    static let anaHome = Address(line: "221 Oak St, Apt 4", latitude: 14.5701, longitude: 121.0485)
    static let carlaHome = Address(line: "7 Pine Ct", latitude: 14.5421, longitude: 121.0538)

    /// Two open orders for couriers to see and one finished delivery for history.
    static func orders(now: Date = Date()) -> [Order] {
        func make(_ id: String, _ customer: AppUser, _ storeID: String, _ lines: [(String, Int)], _ address: Address, minutesAgo: Double) -> Order {
            let store = stores.first { $0.id == storeID }!
            let items = lines.map { itemID, qty in OrderItem(menuItems.first { $0.id == itemID }!, quantity: qty) }
            let quote = try! DeliveryPricing.quote(from: store, to: address, settings: .standard)
            return try! Order.new(
                id: id, customer: customer, store: store, items: items,
                deliveryAddress: address, quote: quote, now: now.addingTimeInterval(-minutesAgo * 60)
            )
        }

        let placed1 = make("order-1001", customer, "store-burger", [("burger-classic", 2), ("burger-fries", 1)], anaHome, minutesAgo: 6)
        let placed2 = make("order-1002", otherCustomer, "store-noodle", [("noodle-ramen", 1), ("noodle-dumpling", 2)], carlaHome, minutesAgo: 2)
        var delivered = make("order-0990", customer, "store-bakery", [("bakery-croissant", 3), ("bakery-coffee", 2)], anaHome, minutesAgo: 60 * 26)
        delivered.courierID = courier.id
        delivered.courierName = courier.name
        delivered.courierPhone = courier.phone
        delivered.status = .delivered
        delivered.updatedAt = delivered.createdAt.addingTimeInterval(35 * 60)
        return [placed1, placed2, delivered]
    }

    #if DEBUG
    /// Debug `-demoTracking YES`: the courier has accepted Ana's open Burger Barn order, is
    /// part-way to the store and has sent a message, so the live map and chat have something
    /// to show.
    static func startDeliveryInProgress(in orders: any OrderRepository) async {
        do {
            let order = try await orders.accept(orderID: "order-1001", courier: courier)
            let onTheWay = Coordinate(latitude: 14.5612, longitude: 121.0331)
            try await orders.shareCourierPosition(CourierPosition(onTheWay, at: Date()), orderID: order.id)
            _ = try await orders.sendMessage("Hi Ana, I'm on my way to Burger Barn now.", orderID: order.id, from: courier)
        } catch {
            print("Couldn't set up the tracking demo: \(error.localizedDescription)")
        }
    }
    #endif
}
