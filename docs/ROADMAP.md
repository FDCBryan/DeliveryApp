# Roadmap

The order to build the features DeliveryApp is missing compared with apps like GrabFood and foodpanda, and how to build each one. For what already works, see [STATUS.md](STATUS.md).

Last updated: 2026-12-02

## Why this order

1. **Ship first.** Phase 1 covers what Apple requires before the App Store, plus quick wins that need no server. It gets a TestFlight build into real hands.
2. **Then add a server.** On the free Spark plan the backend is only Firestore and its rules. Payments, push notifications, server-side price checks, vouchers and account clean-up all need code on a server holding secrets. Phase 2 adds that once, so the later phases can all use it.
3. **Money before the features that depend on it.** Tips, vouchers and refunds need online payment, so payments (Phase 3) come before them.
4. **Stores before scheduling.** Scheduled orders and "ready for pickup" only make sense once stores take part in each order (Phase 5).
5. **Rules tests before big rule changes.** Almost every phase changes `firestore.rules`, so automated rules tests come in Phase 2, before the rules grow.

| Phase | Theme | Needs a server | Size |
|---|---|---|---|
| 1 | Release basics and TestFlight | No | M |
| 2 | Server foundation | Is the server | M |
| 3 | Online payments (PayMongo) | Yes | L |
| 4 | Push notifications | Yes | M |
| 5 | Stores take part in orders | Partly | L |
| 6 | Richer menus and ordering | Partly | M |
| 7 | Live tracking and contact | No | M |
| 8 | Growth and courier tools | Yes | L |

Sizes are rough: S is a day or two, M about a week, L two weeks or more.

## Decisions to make first

| Decision | Options | Recommendation |
|---|---|---|
| Where server code runs | **(a)** Firebase **Blaze** plan + Cloud Functions; **(b)** stay on Spark and run a small worker elsewhere, e.g. Cloudflare Workers, using a service account | **(a) Blaze.** It has a free monthly allowance, so a small app pays about ₱0. Functions react to Firestore and Auth events directly and run in the local emulator. Set a budget alert of a few dollars on day one. |
| Apple Developer Program | Needed for TestFlight, the App Store and push notifications | Enroll before Phase 1 ends. |
| Final bundle ID | Keep `com.DeliveryApp.DeliveryApp` or change it | Decide before the first TestFlight build. A later change means registering the app with Firebase again. |
| PayMongo account | Sandbox now, live keys after business verification | Start live verification early; it can take a while. |

---

## Phase 1 — Release basics and TestFlight

No server needed. Ends with a TestFlight build.

**Password reset** (S)
- **App:** a "Forgot password?" link on sign-in calls `Auth.sendPasswordReset(withEmail:)`. Add `resetPassword(email:)` to `AuthRepository`, with an in-memory version that just succeeds.
- **Portal:** the same link on the login page.
- **Done when:** a reset email arrives, and the new password works in the app and the portal.

**Account deletion** (S, required by App Store guideline 5.1.1(v))
- **App:** Profile → Delete account → confirm → enter the password again (Firebase requires a recent sign-in) → delete `users/{uid}` → delete the Auth user → back to sign-in.
- **Rules:** allow a user to delete their own `users/{uid}`, but not while a courier has an `activeOrderID` or a customer has an order in progress.
- **Later (Phase 2):** a function on account deletion removes the name and phone from that person's past orders.
- **Done when:** the account can't sign in again, and the user document is gone.

**Saved addresses** (S)
- **Data:** `users/{uid}/addresses/{id}` holds an `Address` plus a label (Home, Work…). Only the owner can read or write it.
- **App:** checkout lists saved addresses above "Use my current location" and offers to save a new one after the order is placed.
- **Done when:** a returning customer checks out in two taps.

**Reorder** (S)
- **App:** an "Order again" button on a delivered order refills the cart from its items, with current menu prices. It skips items that are gone or sold out and says which.
- **Done when:** reordering from a past order shows the current prices and a note about anything left out.

**M5 polish already in [STATUS.md](STATUS.md#next--m5-polish-and-release)**
- Launch screen, app icon, error and offline states, accessibility, `npm audit` updates.
- The TestFlight build.

---

## Phase 2 — Server foundation

Adds the server every later phase builds on.

**Set up Cloud Functions** (M)
- **Code:** a `functions/` folder (TypeScript), added to `firebase.json` and the emulator, with its own tests and deployed with `firebase deploy --only functions`.
- **Secrets:** API keys live in Firebase Secret Manager (`defineSecret`), never in the app or in git.

**Automated rules tests** (M)
- **Code:** `@firebase/rules-unit-testing` with Vitest, against the emulator.
- **Cover:** today's hand checks (admin-only writes, fee and distance checks, a store opened without a pin, accept races), then every rule change from here on.

**Server-side order check** (M, closes the "prices aren't re-checked" gap in [FIREBASE.md](FIREBASE.md#known-gaps))
- **Flow:** the app calls `placeOrder` (a callable function) instead of writing the order itself. The function reads the menu, recomputes the subtotal, fee and total, and writes the order.
- **Rules:** customers can no longer create orders directly.
- **Done when:** a tampered subtotal is rejected.

**Clean-up on account deletion** (S)
- **Code:** a function on Auth user deletion removes the name and phone from that person's past orders.

---

## Phase 3 — Online payments (PayMongo)

Reuses the Checkout Sessions approach from [OrderingApp](https://github.com/FDCBryan/OrderingApp), but with the secret key on the server.

**Before starting**
- In the PayMongo dashboard, generate a new test secret key. The old one is published in OrderingApp's `NetworkManager.swift`, which is in a public repo. Remove it from that file too.

**Data**
- **Order fields:** `paymentMethod` (`cash` | `online`) and `paymentStatus` (`unpaid` | `pending` | `paid` | `refunded` | `failed`), plus `paymongoCheckoutID`.
- **Rules:** only the server can change `paymentStatus`. Couriers see an online order only once it is `paid`; cash orders are unchanged.

**Server**
1. **`createCheckout`** (callable): checks the order, creates a PayMongo checkout session (GCash, Maya, card) with the order ID as the reference, and returns `checkout_url`.
2. **`paymongoWebhook`** (HTTPS): checks PayMongo's signature header, then marks the order `paid` on `checkout_session.payment.paid`. The webhook is the source of truth, not the app.
3. **Refunds:** cancelling a paid order calls PayMongo's refund API and sets `paymentStatus = refunded`.
4. **Expiry:** an online order unpaid after 30 minutes is cancelled by a scheduled function.

**App**
- **Checkout:** a choice between "Cash on delivery" and "GCash / Maya / Card".
- **Paying:** online payment opens `checkout_url` in `ASWebAuthenticationSession`, so the app returns on its own when payment is done. The order screen then shows "Waiting for payment…" until the webhook marks it paid.
- **Order screens:** a payment badge, and couriers see "Paid online — don't collect cash" in place of the cash check.

**Portal:** payment status on the dashboard, and revenue split by cash and online.

**Done when:** in PayMongo's sandbox, a GCash test payment marks the order paid and shows it to couriers, a failed payment does neither, and cancelling a paid order refunds it.

---

## Phase 4 — Push notifications

**Setup:** an APNs key from the Apple Developer account, uploaded to Firebase Cloud Messaging. The `FirebaseMessaging` SDK goes in the app.

**App**
- **Permission:** asked after the first order is placed, not at launch.
- **Tokens:** saved to `users/{uid}/devices/{token}`.
- **Opening a notification** opens that order.

**Server:** a function on every order update sends:
- **To the customer:** accepted, picked up, delivered, payment received, cancelled.
- **To couriers who are online** (Phase 8; all couriers until then): a new order is waiting.
- **To the store** (Phase 5): a new order.

**Done when:** each status change reaches a phone that is locked, within a few seconds.

---

## Phase 5 — Stores take part in orders

The largest change: a third role.

**Store-owner role** (L)
- **Data:** `UserRole.storeOwner`, plus `stores/{id}.ownerIDs`. Owners sign up, and an admin approves them in the portal. `StoreDraft` already has the validation for a new store.
- **Where owners work:** a **Store** section in the admin portal, filtered to their own store. It's a web app, so tablets at the counter work too. An iPad view in the app can come later.
- **Rules:** owners edit only their own store, menu and logo, and only see orders for their store.

**New statuses** (M)
- **Flow:** `placed → accepted → preparing → readyForPickup → pickedUp → delivered`. The store moves the order to `preparing` and then `readyForPickup`. Couriers can still accept while it is being prepared, but **Picked up** waits for `readyForPickup`.
- **Store rejects:** the order is cancelled, and a paid order is refunded (Phase 3).
- **Code:** update `OrderStatus`, `Order.moved(to:by:at:)`, the rules table and both repositories together. The rules tests from Phase 2 guard this.

**Store hours** (S)
- **Data:** a weekly schedule on the store, e.g. `hours: { mon: [{open: "10:00", close: "21:00"}] }`, in Asia/Manila time.
- **App:** shows "Closed — opens at 10:00"; checkout and the server refuse orders outside the hours.
- **Portal:** an hours editor. The open/closed switch stays as a "closed today" override.

---

## Phase 6 — Richer menus and ordering

**Item options and add-ons** (M)
- **Data:** `MenuItem.optionGroups`: a name, min and max choices, and options with an extra price. For example, Size (pick 1: Regular +₱0, Large +₱30) and Add-ons (pick up to 3).
- **Cart and order:** an `OrderItem` keeps the chosen options and their prices. Two of the same item with different options are separate lines.
- **Server:** `placeOrder` recomputes option prices (needs Phase 2).
- **Portal:** an option-group editor in the menu editor.

**Special instructions** (S)
- **Data:** a note per item ("no onions") and per order for the store, separate from the existing courier note.

**Search menu items** (S)
- **App:** store search also matches menu item names. Load the menus of open stores once per session; Firestore can't search text, and the menus are small.

**Favourite stores** (S)
- **Data:** `users/{uid}.favoriteStoreIDs`.
- **App:** a heart on store cards and a "Your favourites" row.

---

## Phase 7 — Live tracking and contact

**Courier location** (M)
- **Data:** while a courier has an active order, the app writes the courier's position to `orders/{id}/tracking/courier` every 10–15 seconds, or every 50 m, using `CLLocationUpdate.liveUpdates()`. Only that order's customer and courier can read it.
- **App:** the customer's order screen shows a map with the store, the courier and the destination, plus a rough arrival time (straight-line distance ÷ average speed, like the fee).
- **Battery:** updates stop the moment the order is delivered or cancelled.
- **Info.plist:** a location-in-use reason. Background location only if testing shows it's needed.

**Call and chat** (S + M)
- **Call:** a call button using `tel:` links, for customer ↔ courier.
- **Chat:** `orders/{id}/messages`, live, readable only by that customer and courier while the order is in progress. Push for new messages (Phase 4).
- **Later:** number masking needs a paid telephony service.

---

## Phase 8 — Growth and courier tools

**Ratings and reviews** (M)
- **Data:** after delivery, the customer rates the store and the courier (1–5 stars and an optional comment) in `orders/{id}/rating`, written once.
- **Server:** a function keeps averages on the store and the courier.
- **App:** store cards show the rating; the portal lists reviews.

**Vouchers and promos** (M)
- **Data:** `promos/{code}` holds the discount type (fixed, percent or free delivery), minimum order, dates, a usage limit and the stores it applies to.
- **Server:** `placeOrder` applies and counts the code; the app never decides a discount.
- **Portal and app:** promos are managed in the portal; the deals banner shows real promos.

**Tips** (S, needs Phase 3)
- **App:** add a tip at checkout (online payments) or after delivery.
- **Data:** the tip is a separate order field, so the courier's totals can show it.

**Courier tools** (M)
- **Online switch:** couriers go online or offline. Only online couriers see waiting orders and get new-order notifications.
- **Earnings:** a summary by day and week (delivery fees plus tips) in the History tab.
- **Approval:** new couriers wait for admin approval in the portal before they can go online. This closes "anyone can sign up as a courier".

**Pickup and scheduled orders** (M)
- **Pickup:** the customer collects the order. There's no delivery fee or courier, and the store marks it collected.
- **Scheduled:** pick a time slot within the store's hours (Phase 5). The order stays hidden from couriers until shortly before the slot.

---

## Not planned for now

- **Multi-store orders:** one store per order stays.
- **Road-distance pricing:** needs a paid routing API; straight-line pricing stays (see [ARCHITECTURE.md](ARCHITECTURE.md#delivery-pricing)).
- **Subscriptions** (like Pro or PandaPro), **groceries** and **courier payouts** inside the app: revisit after launch.
