# Architecture

How DeliveryApp is built. For what's done and what's next, see [STATUS.md](STATUS.md); for running and deploying, see [FIREBASE.md](FIREBASE.md).

## Key decisions

| Decision | Choice | Why |
|---|---|---|
| App shape | One app; the role (customer or courier) is chosen at sign-up | One codebase and one sign-in, and the whole order flow can be tested in one place. Code is split by feature, so it could become two apps later. |
| UI | SwiftUI, iOS 17+, `@Observable` | Modern, little boilerplate |
| Concurrency | Swift 6 style in Swift 5 language mode: main actor by default, `async/await`, `AsyncThrowingStream` for live updates | Matches the project's build settings |
| Backend | Firebase Auth + Cloud Firestore on the free Spark plan | Live updates on both sides, transactions for safe order acceptance, no server to run |
| Data access | Repository protocols with two implementations, Firestore and in-memory | Previews, tests and demo mode run without the network |
| Money | `Int` in minor units (centavos), shown as Philippine pesos (`₱1,234.50`, locale `en_PH`) | No floating-point rounding |
| Orders | One store per order (marketplace model) | Simpler cart, pickup and pricing |
| Admin | A separate web portal, with admins listed in `admins/{uid}` | Stores and menus are managed outside the phone app |

## Code layout

```text
DeliveryApp/
├─ DeliveryAppApp.swift   Picks the backend at launch (see "Choosing the backend")
├─ App/                   AppSession (user, cart, delivery rates, checkout), RootView (role routing)
├─ Core/
│  ├─ Models/             AppUser, Store, MenuItem/MenuSection, Order/OrderItem, OrderStatus, Address,
│  │                      Cart, Money, DeliveryPricing, StoreDraft
│  ├─ Repositories/       AuthRepository, StoreRepository, OrderRepository (the only way to reach data)
│  ├─ Firebase/           Firestore implementations, FirestoreCoding, FirebaseBackend
│  └─ Mock/               In-memory implementations and MockData (sample stores, menus, accounts, orders)
├─ Features/
│  ├─ Auth/               Sign in / sign up with role choice
│  ├─ Customer/           Stores (list, menu), Cart (checkout, LocationPickerView), Orders
│  └─ Courier/            Available, Active delivery, History
└─ Shared/
   ├─ UI/                 Order screen (both roles), store logo, brand colors, profile, error views
   └─ Location/           CurrentLocation (one-shot GPS fix with permission request)
admin-portal/src/
├─ pages/                 Dashboard, Stores, StoreEdit, DeliverySettings, Login, NotAdmin, Setup
├─ components/            Layout, MenuEditor, StoreLogo, LocationPicker (Leaflet map)
└─ lib/                   firebase, auth, data, types, money, delivery, image, stats, storeForm
```

### Choosing the backend

`DeliveryAppApp` uses the first of these that applies:

1. Debug build with `-demoRole customer|courier`: in-memory sample data, already signed in.
2. Debug build with `-firebaseEmulator YES`: the local emulator (project `demo-deliveryapp`).
3. `GoogleService-Info.plist` in the app bundle: the live project.
4. Otherwise: in-memory sample data, with demo sign-in buttons.

## Data models

Firestore stores the same `Codable` shapes; every document also holds its own `id`.

```swift
enum UserRole: String, Codable { case customer, courier }

struct AppUser {                 // users/{uid}  (+ activeOrderID while a courier is delivering)
    let id: String               // Firebase Auth uid
    let role: UserRole
    var name: String
    var phone: String
}

struct Address {                 // latitude/longitude are set once the place is pinned on a map
    var line: String
    var note: String?
    var latitude: Double?
    var longitude: Double?
}

struct Store {                   // stores/{storeID}
    let id: String
    var name: String
    var address: Address         // an open store must have a pin
    var imageURL: URL?           // cover photo, shown if set (the portal doesn't set it yet)
    var logoURL: URL?            // optional logo by URL; the portal saves logos in storeLogos/{storeID} instead
    var logoVersion: Int?        // bumped when the logo changes
    var isOpen: Bool
    var cuisine: String
    var deliveryMinutes: Int     // shown as a range, e.g. "25–35 min"
    var tagline: String
    var isFeatured: Bool         // "Popular near you"
}

struct MenuItem {                // stores/{storeID}/menu/{itemID}
    let id: String
    let storeID: String
    var name: String
    var price: Int               // centavos
    var imageURL: URL?
    var isAvailable: Bool
    var category: String
    var details: String
    var isPopular: Bool
    var sortOrder: Int
}

struct OrderItem {               // copied into the order, so later menu edits don't change it
    let menuItemID: String
    let name: String
    let unitPrice: Int
    var quantity: Int
}

struct Order {                   // orders/{orderID}
    let id, customerID, customerName, customerPhone: String
    let storeID, storeName: String
    let storeAddress: Address
    var courierID, courierName, courierPhone: String?   // set when a courier accepts
    let items: [OrderItem]
    let subtotal: Int
    let deliveryFee: Int         // by distance, fixed when placed
    let total: Int               // subtotal + deliveryFee
    var distanceKm: Double?      // straight-line store → customer pin
    let deliveryAddress: Address
    var status: OrderStatus
    let createdAt: Date
    var updatedAt: Date
}

struct DeliverySettings {        // config/delivery
    var baseFee: Int             // centavos, covers the first includedKm
    var includedKm: Double
    var perKmFee: Int            // centavos per km after that
    var maxKm: Double            // no delivery beyond this
}
```

## Order lifecycle

```text
placed ──(courier accepts)──▶ accepted ──(picked up at store)──▶ pickedUp ──(cash collected)──▶ delivered
   │
   └──(customer cancels, only while still placed)──▶ cancelled
```

- **One set of rules:** allowed moves live in `OrderStatus` and in `Order.accepted(by:at:)` / `Order.moved(to:by:at:)`. Both backends use them, and the security rules enforce the same table.
- **Accepting is a Firestore transaction.** It re-reads the order and the courier's `users/{uid}.activeOrderID`, then writes both. If two couriers tap Accept together, exactly one wins; the other sees "Another courier already took this order". A courier can hold only one active delivery.
- **Updates write only the changed fields** (`updateData`). Re-saving the whole order shifted `createdAt` by a microsecond through `Date`, and the rules then refused the write.
- **Store-owner statuses:** when the store-owner role arrives, `preparing` and `readyForPickup` slot in between `placed` and `pickedUp`.

## Firestore layout

```text
users/{uid}                      AppUser (+ activeOrderID)
admins/{uid}                     empty document: this user may use the admin portal
stores/{storeID}                 Store
stores/{storeID}/menu/{itemID}   MenuItem
storeLogos/{storeID}             { image: bytes ≤ 200 KB, contentType: jpeg|png, version }
config/delivery                  DeliverySettings
orders/{orderID}                 Order
```

| Screen | Query |
|---|---|
| Store list | `stores` where `isOpen == true` |
| My orders | `orders` where `customerID == uid`, newest first (live) |
| Order tracking | live listener on `orders/{id}` |
| Courier — Available | `orders` where `status == "placed"`, oldest first (live) |
| Courier — Active and History | `orders` where `courierID == uid`, by `updatedAt` (live) |

The three combined filter-and-sort queries have composite indexes in `firebase/firestore.indexes.json`.

## Security rules

`firebase/firestore.rules`, deployed to the live project:

| Collection | Read | Write |
|---|---|---|
| `users/{uid}` | the user, or an admin | create once with role `customer` or `courier`; the role can't change later |
| `admins/{uid}` | the user themselves | nobody (added in the Firebase console) |
| `stores`, `menu`, `storeLogos` | anyone signed in | admins only, with field checks; an open store must have a pin; logos must be JPEG/PNG ≤ 200 KB |
| `config/delivery` | anyone signed in | admins only, with valid ranges |
| `orders/{id}` | its customer, its courier, any courier while it's `placed`, admins | see below |

**Orders:**
- **Create:** by a customer, for an open store. The fee and distance must match the store and customer pins at the current rates, and the total must equal subtotal + fee.
- **Update:** only the moves in the lifecycle above, by the right person, changing only `status`, `updatedAt` and, on accept, the courier fields.

## Delivery pricing

> fee = base fee + (km beyond the included distance) × price per km, rounded up to a whole peso.
> Beyond the maximum distance, the store doesn't deliver.

- **Distance:** straight line between the store's pin and the customer's pin, using the equirectangular approximation (well under 1% error at delivery distances).
- **No trig in the rules:** Firestore rules have no trig functions, so cos(latitude) is a Taylor series to x⁸, and all three copies use it.
- **Rounding:** the fee is rounded to whole centavos first, then up to a whole peso, so floating-point noise such as 2400.0000000000005 can't add a peso.
- **Three copies of the formula** must stay identical:
  - the app: `Core/Models/DeliveryPricing.swift`
  - the portal preview: `admin-portal/src/lib/delivery.ts`
  - the server check: `firebase/firestore.rules`

  The app and portal tests use the same example distances. The rules allow one rounding step of slack.
- **Defaults:** if `config/delivery` hasn't been saved, everything uses the standard rates (₱49 for 3 km, ₱10/km, up to 10 km).
- **Checkout:** the app re-reads the rates and refuses to place the order if the fee changed since it was shown.
- **Why straight-line:** it's free, instant and checkable by the rules. Road routes would need a paid API or would have to be trusted from the phone. Straight-line distance is usually 20–40% shorter than the road, so set the per-km price with that in mind.

## Store logos

- **Storage:** logos are stored in Firestore as bytes (`storeLogos/{storeID}`), not in Cloud Storage, so the project stays on the free plan.
- **Portal:** it crops a picked image to a 256 × 256 square and saves it as a JPEG of at most 200 KB. It then sets the store's `logoVersion`.
- **App:** it loads a logo once per `logoVersion`. A store without a logo shows a badge with its initials on its own color.
- **Store owners (later):** `StoreDraft` holds the rules a store created by its owner must meet: a JPEG/PNG logo of 2 MB or less (checked from the file's bytes), name, cuisine, address, a map pin, and a delivery time of 5–180 minutes.

## Testing

- **App:** unit tests (Swift Testing) against the in-memory repositories and pure models. They cover:
  - order rules, including two couriers racing to accept
  - cart and checkout
  - delivery pricing, peso formatting and Firestore coding
  - one full customer → courier run
- **Portal:** Vitest tests for money, pricing, logos, dashboard sums and the store form.
- **Rules:** checked by hand against the emulator, with Node scripts using the Firebase JS SDK. Automated `@firebase/rules-unit-testing` tests are still to do.
- **End to end:** two simulators, a customer and a courier, against the emulator or the live project.
