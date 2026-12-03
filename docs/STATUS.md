# Status

Last updated: 2026-12-03

| Milestone | Status |
|---|---|
| M1 — Foundation: models, data layer, sign-in, roles, tests | ✅ Done |
| M2 — Customer flow: browse → cart → checkout → track → cancel | ✅ Done |
| M3 — Courier flow: available → accept → picked up → delivered | ✅ Done |
| M4 — Firebase backend, admin portal, distance-based fees, pesos | ✅ Done and live |
| Roadmap Phase 1 — Stores take part in orders | 🚧 Built, not deployed |
| Roadmap Phase 2 — Richer menus and ordering | 🚧 Built, not deployed |
| Roadmap Phase 3 — Live tracking and contact | 🚧 Built, not deployed |
| Roadmap Phase 4 — Growth and courier tools | 🚧 Built, not deployed |
| M5 — Polish and TestFlight | ⏳ Next |
| Later — notifications, payments, … | ⏳ Not started |

## What's live

| | |
|---|---|
| **Firebase project** | `deliveryapp-acec8`, Spark (free) plan, with rules and indexes deployed from `main` |
| **Admin portal** | https://deliveryapp-acec8.web.app, open to accounts listed in `admins/{uid}` |
| **Stores** | Crispy Queen and Pizza Hauz, pinned at Sugbo Mercado, Cebu IT Park |
| **Delivery rates** | Standard rates, because none are saved on the **Delivery fees** page yet: ₱49 for the first 3 km, ₱10 per km after, up to 10 km |
| **Test accounts** | One customer, one courier and one admin in the live project. Their logins are in `firebase-test-accounts.local.txt`, which is git-ignored, never committed. |

Checked end to end on the live project: a customer placed an order; on a second simulator a courier accepted it, picked it up and delivered it, and the customer's screen updated live at each step.

## What works

### Customer
- **Store list:** search, cuisine filters, a deals banner, a "Popular near you" row, and store cards with delivery time and fee. The card shows "from ₱49" until the customer has pinned a location, then the real fee.
- **Store page:** a stretchy banner, an info card, a category bar that jumps to each section, and menu items with a sold-out state. Every store shows its logo, or its initials when it has none.
- **Cart:** items from one store only; adding from another store asks to start a new cart. Quantities are capped at 20.
- **Checkout:**
  - **Location:** **Use my current location** (one tap), or **Choose on the map**, plus the street or unit and a note for the courier.
  - **Fee:** the delivery fee comes from the distance and is shown before ordering. Places that are too far can't order.
  - **Payment:** cash on delivery.
  - **Rate check:** if the rates changed since the fee was shown, the order isn't placed and the new total appears.
- **Order tracking:** a live status timeline, plus the courier's name and phone once assigned. The customer can cancel while the order is still "Placed".

### Courier
- **Available:** every waiting order, updated live, with a badge count.
- **Order screen:** one button for the next step, **Accept → Picked up → Delivered**, with a cash-collection check before "Delivered". Apple Maps directions go to the exact store and customer pins.
- **Safety:**
  - Only one courier can win an order, and a courier holds one delivery at a time.
  - The customer's phone number is shown only after the courier accepts.
- **Active and History tabs:** the current delivery, a "Delivery complete" screen, and totals for past deliveries.

### Admin portal
Dashboard, stores (create, edit, open/close, feature, delete), map pins for stores, logos, menus, opening hours and delivery rates. See [ADMIN-PORTAL.md](ADMIN-PORTAL.md).

### Stores (Phase 1, not deployed yet)
- **Store owners:** sign up in the portal; an admin links them to their store. They then run its orders, details, hours, logo and menu.
- **Store steps:** at a store with owners, orders go **New → Preparing → Ready for pickup**. Couriers see an order only after the store confirms it, and can't pick it up until it's ready. The store can decline a new order. The app's order timeline shows these steps.
- **Opening hours:** per day, up to two ranges. The app shows "Closed · Opens at 10:00" and refuses checkout outside them; so do the rules.
- **Checked end to end** in the emulator: owner sign-up, linking, hours, confirm, a courier refused before confirming and before ready, then pickup; the app shows the timeline.
- **To go live:** deploy the rules and indexes, and the portal, together. App builds from before this change still work, but don't show the store's steps.

### Menus and ordering (Phase 2, not deployed yet)
- **Item options:** menu items can have option groups such as **Size** (required, choose 1) or **Add-ons** (optional, up to 3), each option with an extra price. Tapping an item opens its options, a note and a quantity; the + button still adds items without required choices in one tap. The same item with different options is a separate cart line.
- **Special instructions:** a note on each item ("no onions") and a note for the store at checkout. The store sees both on its Orders page; the customer sees them on the order.
- **Dish search:** the store search also finds dishes by name, description or category, and lists the stores that serve them.
- **Favourite stores:** a heart on store cards and the store page, and a **Your favourites** row on the store list. Saved on the customer's profile (`favoriteStoreIDs`).
- **Portal:** an option-group editor on each menu item; orders show options and notes.
- **To go live:** deploy the rules and the portal. Old app builds ignore options: they add items at the base price with no choices. Ship the new app before adding options to live menus.

### Live tracking and contact (Phase 3, not deployed yet)
- **Courier location:** while a delivery is accepted or picked up and the courier has the app open, their phone sends its position every 15 s, or sooner once they have moved 50 m (never more than every 5 s). It goes to `orders/{id}/tracking/courier`; the Active tab says "Sharing your location with the customer", or how to turn location on.
- **Customer map:** the order screen shows the store, the customer's pin and the courier on a map, with "Arriving in about N min". The time is a straight-line estimate at 18 km/h, via the store (plus 3 min there) before pickup. After 2 minutes without an update the courier fades and the screen says when the location last updated.
- **Call and chat:** the existing call buttons, plus **Message courier / Message customer** once a courier has accepted. Messages arrive live while the chat is open, can be sent until the order is delivered or cancelled, and stay readable afterwards. Up to 500 characters; never edited or deleted.
- **Only the two of them:** the rules let only the order's customer and assigned courier read the location and the chat, and only the courier write the location, only while the order is on its way.
- **Checked in the simulator** with `-demoTracking YES`: the customer's map, ETA and chat (sending included), and the courier's sharing row.
- **To go live:** deploy the rules. Old app builds don't show the map or chat but keep working.

### Growth and courier tools (Phase 4, not deployed yet)
- **Ratings:** once an order is delivered or collected, its customer can rate the store and, if there was one, the courier (1–5 stars) with an optional comment up to 500 characters. A rating is sent once and can't be changed. It's stored at `reviews/{orderID}` rather than the roadmap's `orders/{id}/rating`, so the portal can list a store's reviews in one query. The portal has a **Reviews** page for admins (every store) and for each store's owners, with the average.
- **Courier approval:** new couriers see "Waiting for approval" until an admin approves them on the portal's **Couriers** page. Only admins can set `isApproved`; removing approval also takes the courier offline.
- **Online switch:** at the top of the Available tab. Offline couriers don't see waiting orders or the badge; a delivery in progress carries on. The rules let only approved, online couriers read waiting orders and accept them.
- **Earnings:** the History tab shows delivery fees for today and this week (Monday to Sunday, Manila time), and the last 14 days with deliveries, plus all-time deliveries and cash collected.
- **Pickup:** at stores with owners, checkout offers **Delivery** or **Pickup**. Pickup has no fee and no courier; the store confirms, prepares and marks it ready, then **Mark collected** when the customer picks it up. Its timeline is Placed → Preparing → Ready for pickup → Collected.
- **Scheduled orders:** checkout has a **When** menu with half-hour slots, from about 45 minutes ahead up to 48 hours, only when the store will be open. A closed store can still take orders for later. Couriers see a scheduled order 30 minutes before its slot; the rules refuse an earlier accept. Store owners see "For Today 18:30" on the order.
- **Checked in the simulator:** the online switch, earnings, the new courier's waiting screen, rating a delivered order, and picking a time slot. Pickup isn't in the sample data (no sample store has owners); the tests and rules tests cover it.
- **To go live:** deploy the rules, the indexes and the portal together, then **approve the existing couriers** on the Couriers page; until then they can't go online. Old app builds can't take orders (they don't set `isOnline`) and don't show pickup, slots or ratings.

### Tests
- **App:** 167 unit tests (Swift Testing), all passing. Parameterized tests count once. They cover:
  - order rules, including two couriers racing to accept
  - in-memory live updates
  - cart and checkout
  - delivery pricing and peso formatting
  - the store's steps and opening hours
  - item options, notes, dish search and favourites
  - arrival times, how often the courier's position is sent, and who can chat when
  - time slots, scheduled and pickup orders, courier approval and the online switch, earnings and ratings
  - one full customer → courier → customer run
- **Portal:** 33 tests, covering money, delivery pricing (the same example distances as the app), logo sizing, dashboard sums, the store form, opening hours, the store's order queues (including pickup and scheduled orders), menu item options and star ratings.
- **Rules:** 101 automated tests in `firebase/rules-tests` against the emulator: admin-only writes, fees and distances, the order lifecycle, the store's steps, opening hours, what owners can and can't change, option groups, order notes, favourites, the courier's location, the order chat, courier approval and the online switch, pickup, scheduled orders and reviews.

## Next — M5 polish and release

- [ ] **Launch screen:** the app shows a plain white screen for up to ~15 s while it checks for a saved sign-in. Show the app name and a spinner instead.
- [ ] **App icon:** the asset catalog slot is empty.
- [ ] **Bundle ID:** keep `com.DeliveryApp.DeliveryApp` or choose the final one before TestFlight. Firebase is registered with the current one.
- [ ] **Error states:** better error, offline and loading states, and pull-to-refresh where missing.
- [ ] **Accessibility:** VoiceOver labels, large Dynamic Type sizes, and contrast of the red and yellow.
- [ ] **Firebase config:** decide whether to commit `GoogleService-Info.plist`. It identifies the app and isn't secret, but GitHub flags the API key inside it.
- [ ] **Portal dependencies:** update `firebase` and `react-router`, which `npm audit` flags.
- [ ] **TestFlight build.**

## Later

The full plan, with the order and how to build each feature, is in [ROADMAP.md](ROADMAP.md).

- **Store owners creating stores:** owners run an existing store today; letting them create one (with admin approval) would use `StoreDraft`.
- **Server-side checks:** a Cloud Function to recompute item prices. It needs the paid Blaze plan; see [FIREBASE.md](FIREBASE.md#known-gaps).
- **Customer experience:** push notifications (including for new chat messages), online payment, average ratings on store cards (Phase 6).
- **Tracking in the background:** the courier's location is sent only while the app is open; sending with the app in the background needs "Always" location permission and App Store review.
- **Content:** real promotions and real "Popular near you" ranking, which today are a banner built from store data and a flag on each store. Item and cover photos, which today are placeholders.

## Decisions made

| Decision | Choice | When |
|---|---|---|
| App shape | One app, role chosen at sign-up | M1 |
| Backend | Firebase Auth + Firestore, free Spark plan | M4 |
| Stores and menus | Managed by admins in a web portal | M4 |
| Logos | Resized bytes in Firestore, not Cloud Storage (keeps the free plan) | M4 |
| Delivery fee | Base + per km by straight-line distance, one rate set for all stores | 2026-11-30 |
| Delivery location | Map pin or current location, plus typed street/unit | 2026-11-30 |
| Currency | Philippine peso, formatted `₱1,234.50` | 2026-12-01 |
| Couriers | Open sign-up; an admin approves each courier before they can go online | 2026-12-03 |
| Store owners | Run their store in the web portal; admins link them | 2026-12-02 |
| Store's steps | Separate `storeStatus` (new → preparing → ready); couriers see orders after the store confirms | 2026-12-02 |
| Item options | Option groups on the menu item; the chosen options are copied onto the order line and priced into `unitPrice` | 2026-12-03 |
| Live tracking | One position document per order, written by the courier's phone while the app is open; arrival time from straight-line distance; chat in a subcollection, closed when the order finishes | 2026-12-03 |
| Ratings | One `reviews/{orderID}` document per order, written once by its customer; top-level so the portal can query by store | 2026-12-03 |
| Pickup and scheduled orders | Pickup only at stores with owners (they mark it collected); scheduled slots every 30 min within the store's hours, shown to couriers 30 min before | 2026-12-03 |

## Known limitations

- **No live data without config:** without `GoogleService-Info.plist` or the emulator, the app uses sample data that resets on every launch.
- **Cart:** lives only while the app is open and is cleared on sign-out.
- **No take-backs:** a courier can't un-accept an order or report a problem.
- **Placeholder pictures:** placeholders stand in for every store banner and menu item.
