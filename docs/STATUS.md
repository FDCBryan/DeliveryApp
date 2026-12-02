# Status

Last updated: 2026-12-02 (main at `8026ab1`)

| Milestone | Status |
|---|---|
| M1 — Foundation: models, data layer, sign-in, roles, tests | ✅ Done |
| M2 — Customer flow: browse → cart → checkout → track → cancel | ✅ Done |
| M3 — Courier flow: available → accept → picked up → delivered | ✅ Done |
| M4 — Firebase backend, admin portal, distance-based fees, pesos | ✅ Done and live |
| M5 — Polish and TestFlight | ⏳ Next |
| Later — store owners, notifications, payments, … | ⏳ Not started |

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
Dashboard, stores (create, edit, open/close, feature, delete), map pins for stores, logos, menus and delivery rates. See [ADMIN-PORTAL.md](ADMIN-PORTAL.md).

### Tests
- **App:** 96 unit tests (Swift Testing), all passing. Parameterized tests count once. They cover:
  - order rules, including two couriers racing to accept
  - in-memory live updates
  - cart and checkout
  - delivery pricing and peso formatting
  - one full customer → courier → customer run
- **Portal:** 19 tests, covering money, delivery pricing (the same example distances as the app), logo sizing, dashboard sums and the store form.
- **Rules:** checked by hand against the emulator. The checks included admin-only writes, a fee that doesn't match the distance, a faked distance, an address that's too far, and a store opened without a pin. No automated rules tests yet.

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

- **Store owners:** sign up with admin approval, manage their own store and menu, and accept orders. This adds the statuses `preparing` and `readyForPickup`. `StoreDraft` already holds the rules for a new store.
- **Server-side checks:** a Cloud Function to recompute item prices. It needs the paid Blaze plan; see [FIREBASE.md](FIREBASE.md#known-gaps).
- **Customer experience:** push notifications, live courier location, online payment, ratings.
- **Couriers:** approval before they can take orders. Today anyone can sign up as a courier.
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
| Couriers | Open sign-up for now | v1 assumption |

## Known limitations

- **No live data without config:** without `GoogleService-Info.plist` or the emulator, the app uses sample data that resets on every launch.
- **Cart:** lives only while the app is open and is cleared on sign-out.
- **No take-backs:** a courier can't un-accept an order or report a problem.
- **Placeholder pictures:** placeholders stand in for every store banner and menu item.
