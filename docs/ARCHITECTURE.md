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
| Store owners | Run their store in the same web portal, once an admin links them (`stores/{id}.ownerIDs`) | Works on a counter tablet or laptop; no third app to ship |
| Store's part of an order | A separate `storeStatus` field (`new → preparing → ready`), not more `OrderStatus` cases | Courier pickup and kitchen work happen in either order; stores without owners skip it, so existing orders and couriers' flow are unchanged |

## Code layout

```text
DeliveryApp/
├─ DeliveryAppApp.swift   Picks the backend at launch (see "Choosing the backend")
├─ App/                   AppSession (user, cart, delivery rates, checkout), RootView (role routing)
├─ Core/
│  ├─ Models/             AppUser, Store, MenuItem/MenuSection, Order/OrderItem, OrderStatus, Address,
│  │                      Cart, Money, DeliveryPricing, StoreDraft, WeeklyHours (opening hours), StoreStatus,
│  │                      MenuOptions (option groups, chosen options, notes), MenuSearch (dish search)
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
├─ pages/                 Dashboard, Stores, StoreEdit, StoreOrders, DeliverySettings, Login, Pending, Setup
├─ components/            Layout, MenuEditor, StoreLogo, LocationPicker (Leaflet map), HoursEditor, OwnersEditor
└─ lib/                   firebase, auth, data, types, money, delivery, image, stats, storeForm, hours, storeOrders
firebase/rules-tests/     Security-rules tests (Vitest + @firebase/rules-unit-testing, against the emulator)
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
    var favoriteStoreIDs: [String]? // customers
    var isApproved: Bool?        // couriers; set only by admins
    var isOnline: Bool?          // couriers; true only while approved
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
    var ownerIDs: [String]?      // store-owner accounts that run it; set by admins
    var hours: WeeklyHours?      // nil = open whenever isOpen is on
}

struct WeeklyHours {             // stored as { "1": [{open, close}], …, "7": [] }
    var days: [Int: [Range]]     // ISO weekday (1 = Monday) → up to 2 ranges, minutes after midnight, Manila time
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
    var optionGroups: [OptionGroup]? // e.g. Size (minChoices 1, maxChoices 1), Add-ons (0…3)
}

struct OptionGroup { let id: String; var name: String; var minChoices, maxChoices: Int; var options: [Option] }
struct Option { let id: String; var name: String; var price: Int }   // price is extra, centavos

struct OrderItem {               // copied into the order, so later menu edits don't change it
    let menuItemID: String
    let name: String
    let unitPrice: Int           // item price + chosen options
    var quantity: Int
    var options: [ChosenOption]? // {group, name, price}
    var note: String?            // "no onions", ≤ 200 characters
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
    var storeStatus: StoreStatus? // new → preparing → ready, or rejected; nil at stores without owners
    var storeNote: String?       // the customer's note for the store, ≤ 300 characters
    var fulfillment: Fulfillment? // nil = delivery; .pickup = the customer collects it (no fee, no courier)
    var scheduledFor: Date?      // a half-hour slot within the store's hours; nil = as soon as possible
    let createdAt: Date
    var updatedAt: Date
}

struct Review {                  // reviews/{orderID}, written once by the order's customer
    let id, orderID, storeID, storeName, customerID, customerName: String
    var courierID, courierName: String?
    let storeStars: Int          // 1–5
    var courierStars: Int?       // 1–5; nil for pickup
    var comment: String?         // ≤ 500 characters
    let createdAt: Date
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
### The store's steps

At a store with owners, each order also has a `storeStatus`, moved by the owners in the web portal:

```text
new ──(store confirms)──▶ preparing ──(food done)──▶ ready
 │
 └──(store declines)──▶ rejected   (also sets status to cancelled)
```

- **Couriers wait for the store:** an order is offered to couriers (`Order.isOfferedToCouriers`) only once the store has confirmed it. The courier may be assigned before or after the food is ready, but **Picked up** waits for `ready`.
- **Cancelling:** the customer can cancel only until the store confirms. The store can decline only while the order is new, which is before any courier could have taken it.
- **Stores without owners** have no `storeStatus`, and their orders work exactly as above.
- **Opening hours:** a store with `hours` takes orders only inside them, checked by the app at checkout and by the rules (`openNow`). The open switch still closes it at any time.

## Firestore layout

```text
users/{uid}                      AppUser (+ activeOrderID); role storeOwner for portal-only store accounts
admins/{uid}                     empty document: this user may use the admin portal
stores/{storeID}                 Store
stores/{storeID}/menu/{itemID}   MenuItem
storeLogos/{storeID}             { image: bytes ≤ 200 KB, contentType: jpeg|png, version }
config/delivery                  DeliverySettings
orders/{orderID}                 Order
orders/{orderID}/tracking/courier         CourierPosition { latitude, longitude, updatedAt }
orders/{orderID}/messages/{messageID}     ChatMessage { id, senderID, senderName, text, sentAt }
reviews/{orderID}                Review
```

| Screen | Query |
|---|---|
| Store list | `stores` where `isOpen == true` |
| My orders | `orders` where `customerID == uid`, newest first (live) |
| Order tracking | live listener on `orders/{id}` |
| Courier on the map | live listener on `orders/{id}/tracking/courier` |
| Order chat | `orders/{id}/messages` by `sentAt` (live) |
| Courier — Available | `orders` where `status == "placed"`, oldest first (live), only while online |
| Rating on an order | `reviews/{orderID}` |
| Portal — reviews | `reviews` by `createdAt` (admins), or where `storeID == id` (owners), newest first |
| Portal — couriers | `users` where `role == "courier"` |
| Courier — Active and History | `orders` where `courierID == uid`, by `updatedAt` (live) |
| Portal — a store's orders | `orders` where `storeID == id`, newest first (live) |
| Portal — owner's stores | `stores` where `ownerIDs` array-contains uid |

The four combined filter-and-sort queries have composite indexes in `firebase/firestore.indexes.json`. The Available list also drops orders still waiting for their store, pickup orders, and scheduled orders more than 30 minutes before their slot; those filters run in the app, so they need no extra index, and the accept rule enforces the same conditions.

## Security rules

`firebase/firestore.rules`, deployed to the live project:

| Collection | Read | Write |
|---|---|---|
| `users/{uid}` | the user, or an admin | create once with role `customer`, `courier` or `storeOwner`; the role can't change later. Only admins set a courier's `isApproved` (and may set `isOnline` to false); a courier may set `isOnline` to true only once approved |
| `admins/{uid}` | the user themselves | nobody (added in the Firebase console) |
| `stores`, `menu`, `storeLogos` | anyone signed in | admins, with field checks; an open store must have a pin; logos must be JPEG/PNG ≤ 200 KB. A store's owners may edit its details, hours, open switch, logo and menu, but not `ownerIDs` or `isFeatured` |
| `config/delivery` | anyone signed in | admins only, with valid ranges |
| `orders/{id}` | its customer, its courier, any approved and online courier while it's `placed`, its store's owners, admins | see below |
| `reviews/{orderID}` | its customer, its courier, the store's owners, admins | created once by the order's customer after it's delivered; never changed |

**Orders:**
- **Create:** by a customer, for a store that is open now (switch on and within its hours), or for a slot 25 minutes to 49 hours ahead within its hours. Pickup needs a store with owners, a zero fee and zero distance. The fee and distance must match the store and customer pins at the current rates, and the total must equal subtotal + fee. `storeStatus` must be `new` if the store has owners, and absent otherwise.
- **Update:** only the moves in the lifecycle above, by the right person, changing only `status`, `updatedAt` and, on accept, the courier fields. Store owners change only `storeStatus` and `updatedAt` (and `status`, when declining, or to `delivered` when a ready pickup order is collected). Only approved, online couriers accept, never a pickup order, and a scheduled order only from 30 minutes before its slot.
- **Tracking and chat:** only the order's customer and assigned courier read `tracking` and `messages`. Only the assigned courier writes the position, and anyone writes a message only as themselves, both only while the order is `accepted` or `pickedUp`. Times must be within 5 minutes of the server's clock. Messages are 1–500 characters and are never edited or deleted.
- **Tests:** `firebase/rules-tests` covers every rule above; see [FIREBASE.md](FIREBASE.md#rules-tests).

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
- **Store owners:** they upload logos the same way, in the portal. `StoreDraft` holds the rules a store created by its owner must meet (owners can't create stores yet): a JPEG/PNG logo of 2 MB or less (checked from the file's bytes), name, cuisine, address, a map pin, and a delivery time of 5–180 minutes.

## Testing

- **App:** unit tests (Swift Testing) against the in-memory repositories and pure models. They cover:
  - order rules, including two couriers racing to accept
  - cart and checkout
  - delivery pricing, peso formatting and Firestore coding
  - the store's steps and opening hours
  - item options, notes, dish search and favourites
  - arrival times, the location throttle and the chat rules
  - one full customer → courier run
- **Portal:** Vitest tests for money, pricing, logos, dashboard sums, the store form, opening hours, the store's order queues and menu item options.
- **Rules:** `firebase/rules-tests`, Vitest with `@firebase/rules-unit-testing` against the emulator. They cover pricing, the order lifecycle, the store's steps, opening hours, owners, admins, option groups, order notes, favourites, the courier's location and the order chat.
- **End to end:** two simulators, a customer and a courier, against the emulator or the live project.
