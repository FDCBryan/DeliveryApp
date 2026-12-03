# Roadmap

The order to build the features DeliveryApp is missing compared with apps like GrabFood and foodpanda, and how to build each one. For what already works, see [STATUS.md](STATUS.md).

Last updated: 2026-12-02

## Why this order

1. **Build the ordering experience first.** Stores taking part in orders, richer menus, live tracking and courier tools (Phases 1–4) work with the current setup: cash on delivery, Firestore rules and the live in-app screens. Where a check would belong on a server, the app and the rules handle it until Phase 6.
2. **Rules tests before big rule changes.** Almost every phase changes `firestore.rules`, so automated rules tests open Phase 1. They run against the emulator and need no server.
3. **Stores before scheduling.** Scheduled orders and "ready for pickup" only make sense once stores take part in each order (Phase 1).
4. **Then release basics and TestFlight.** Phase 5 adds what Apple requires before the App Store (account deletion, password reset) plus quick wins, and ships a TestFlight build with everything so far.
5. **Then the server.** Phase 6 adds Cloud Functions and moves the price, option and voucher checks onto it, along with rating averages and account clean-up. Vouchers wait for it, because only a server can safely decide a discount.
6. **Payments and notifications last.** Online payments (Phase 7) and push notifications (Phase 8) both need the server. Tips move with payments, since they need online payment. Doing push last means it covers every event in one go: order status, new orders for stores and online couriers, chat messages and payments.

**Trade-off of this order:** real users don't see the app until Phase 5, and until Phase 6 a modified app could still send a wrong subtotal (the gap in [FIREBASE.md](FIREBASE.md#known-gaps)). Keep the live project to test accounts until then.

| Phase | Theme | Needs a server | Size |
|---|---|---|---|
| 1 | Stores take part in orders | No | L |
| 2 | Richer menus and ordering | No | M |
| 3 | Live tracking and contact | No | M |
| 4 | Growth and courier tools | No | L |
| 5 | Release basics and TestFlight | No | M |
| 6 | Server foundation (and vouchers) | Is the server | L |
| 7 | Online payments (PayMongo) and tips | Yes | L |
| 8 | Push notifications | Yes | M |

Sizes are rough: S is a day or two, M about a week, L two weeks or more.

## Decisions to make first

| Decision | Options | Recommendation |
|---|---|---|
| Where server code runs (before Phase 6) | **(a)** Firebase **Blaze** plan + Cloud Functions; **(b)** stay on Spark and run a small worker elsewhere, e.g. Cloudflare Workers, using a service account | **(a) Blaze.** It has a free monthly allowance, so a small app pays about ₱0. Functions react to Firestore and Auth events directly and run in the local emulator. Set a budget alert of a few dollars on day one. |
| Apple Developer Program | Needed for TestFlight and the App Store (Phase 5) and push notifications (Phase 8) | Enroll before Phase 5. |
| Final bundle ID | Keep `com.DeliveryApp.DeliveryApp` or change it | Decide before the first TestFlight build. A later change means registering the app with Firebase again. |
| PayMongo account | Sandbox now, live keys after business verification | Payments come in Phase 7, but start live verification early; it can take a while. |

---

## Phase 1 — Stores take part in orders

The largest change: a third role.

**Automated rules tests** (M, first: every phase from here changes the rules)
- **Code:** `@firebase/rules-unit-testing` with Vitest, against the emulator. No server needed.
- **Cover:** today's hand checks (admin-only writes, fee and distance checks, a store opened without a pin, accept races), then every rule change from here on.

**Store-owner role** (L)
- **Data:** `UserRole.storeOwner`, plus `stores/{id}.ownerIDs`. Owners sign up, and an admin approves them in the portal. `StoreDraft` already has the validation for a new store.
- **Where owners work:** a **Store** section in the admin portal, filtered to their own store. It's a web app, so tablets at the counter work too. An iPad view in the app can come later.
- **Rules:** owners edit only their own store, menu and logo, and only see orders for their store.

**New statuses** (M)
- **Flow:** `placed → accepted → preparing → readyForPickup → pickedUp → delivered`. The store moves the order to `preparing` and then `readyForPickup`. Couriers can still accept while it is being prepared, but **Picked up** waits for `readyForPickup`.
- **Store rejects:** the order is cancelled, and once online payments exist (Phase 7), a paid order is refunded.
- **Code:** update `OrderStatus`, `Order.moved(to:by:at:)`, the rules table and both repositories together. The rules tests from the start of this phase guard this.

**Store hours** (S)
- **Data:** a weekly schedule on the store, e.g. `hours: { mon: [{open: "10:00", close: "21:00"}] }`, in Asia/Manila time.
- **App:** shows "Closed — opens at 10:00"; checkout and the rules refuse orders outside the hours. Manila has no daylight saving, so the rules can check `request.time` against the schedule with a fixed +8 hours.
- **Portal:** an hours editor. The open/closed switch stays as a "closed today" override.

---

## Phase 2 — Richer menus and ordering

**Item options and add-ons** (M)
- **Data:** `MenuItem.optionGroups`: a name, min and max choices, and options with an extra price. For example, Size (pick 1: Regular +₱0, Large +₱30) and Add-ons (pick up to 3).
- **Cart and order:** an `OrderItem` keeps the chosen options and their prices. Two of the same item with different options are separate lines.
- **Checks:** until the server foundation (Phase 6), the app prices options and the rules check the fee and total as today. Phase 6 moves the subtotal check, options included, to the server.
- **Portal:** an option-group editor in the menu editor.

**Special instructions** (S)
- **Data:** a note per item ("no onions") and per order for the store, separate from the existing courier note.

**Search menu items** (S)
- **App:** store search also matches menu item names. Load the menus of open stores once per session; Firestore can't search text, and the menus are small.

**Favourite stores** (S)
- **Data:** `users/{uid}.favoriteStoreIDs`.
- **App:** a heart on store cards and a "Your favourites" row.

---

## Phase 3 — Live tracking and contact

**Courier location** (M)
- **Data:** while a courier has an active order, the app writes the courier's position to `orders/{id}/tracking/courier` every 10–15 seconds, or every 50 m, using `CLLocationUpdate.liveUpdates()`. Only that order's customer and courier can read it.
- **App:** the customer's order screen shows a map with the store, the courier and the destination, plus a rough arrival time (straight-line distance ÷ average speed, like the fee).
- **Battery:** updates stop the moment the order is delivered or cancelled.
- **Info.plist:** a location-in-use reason. Background location only if testing shows it's needed.

**Call and chat** (S + M)
- **Call:** a call button using `tel:` links, for customer ↔ courier.
- **Chat:** `orders/{id}/messages`, live, readable only by that customer and courier while the order is in progress. Push for new messages comes with Phase 8.
- **Later:** number masking needs a paid telephony service.

---

## Phase 4 — Growth and courier tools

**Ratings and reviews** (M)
- **Data:** after delivery, the customer rates the store and the courier (1–5 stars and an optional comment), written once. Built as `reviews/{orderID}` instead of `orders/{id}/rating`, so the portal can list a store's reviews in one query.
- **Portal:** lists reviews from the start.
- **Averages:** come with the server foundation (Phase 6), which keeps them on the store and the courier for the store cards.

**Courier tools** (M)
- **Online switch:** couriers go online or offline. Only online couriers see waiting orders (and, from Phase 8, get new-order notifications).
- **Earnings:** a summary by day and week of delivery fees in the History tab. Tips join it in Phase 7.
- **Approval:** new couriers wait for admin approval in the portal before they can go online. This closes "anyone can sign up as a courier".

**Pickup and scheduled orders** (M)
- **Pickup:** the customer collects the order. There's no delivery fee or courier, and the store marks it collected.
- **Scheduled:** pick a time slot within the store's hours (Phase 1). The order stays hidden from couriers until shortly before the slot.

---

## Phase 5 — Release basics and TestFlight

No server needed. Ends with a TestFlight build of everything from Phases 1–4.

**Password reset** (S)
- **App:** a "Forgot password?" link on sign-in calls `Auth.sendPasswordReset(withEmail:)`. Add `resetPassword(email:)` to `AuthRepository`, with an in-memory version that just succeeds.
- **Portal:** the same link on the login page.
- **Done when:** a reset email arrives, and the new password works in the app and the portal.

**Account deletion** (S, required by App Store guideline 5.1.1(v))
- **App:** Profile → Delete account → confirm → enter the password again (Firebase requires a recent sign-in) → delete `users/{uid}` → delete the Auth user → back to sign-in.
- **Rules:** allow a user to delete their own `users/{uid}`, but not while a courier has an `activeOrderID` or a customer has an order in progress.
- **Later (Phase 6):** a function on account deletion removes the name and phone from that person's past orders.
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

## Phase 6 — Server foundation

Adds the server that payments and push need, and moves onto it the checks that Phases 1–4 left to the app and the rules.

**Set up Cloud Functions** (M)
- **Code:** a `functions/` folder (TypeScript), added to `firebase.json` and the emulator, with its own tests and deployed with `firebase deploy --only functions`.
- **Secrets:** API keys live in Firebase Secret Manager (`defineSecret`), never in the app or in git.

**Server-side order check** (M, closes the "prices aren't re-checked" gap in [FIREBASE.md](FIREBASE.md#known-gaps))
- **Flow:** the app calls `placeOrder` (a callable function) instead of writing the order itself. The function reads the menu, recomputes the subtotal, fee and total, and writes the order.
- **Covers:** item options from Phase 2 and vouchers below.
- **Rules:** customers can no longer create orders directly.
- **Done when:** a tampered subtotal is rejected.

**Rating averages** (S)
- **Server:** a function keeps the average rating on the store and the courier, from the ratings collected since Phase 4.
- **App:** store cards show the rating.

**Vouchers and promos** (M)
- **Data:** `promos/{code}` holds the discount type (fixed, percent or free delivery), minimum order, dates, a usage limit and the stores it applies to.
- **Server:** `placeOrder` applies and counts the code; the app never decides a discount.
- **Portal and app:** promos are managed in the portal; the deals banner shows real promos.

**Clean-up on account deletion** (S)
- **Code:** a function on Auth user deletion removes the name and phone from that person's past orders.

---

## Phase 7 — Online payments (PayMongo) and tips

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

**Tips** (S)
- **App:** add a tip at checkout (online payments) or after delivery.
- **Data:** the tip is a separate order field, so the courier's totals can show it.

**Portal:** payment status on the dashboard, and revenue split by cash and online.

**Done when:** in PayMongo's sandbox, a GCash test payment marks the order paid and shows it to couriers, a failed payment does neither, and cancelling a paid order refunds it.

---

## Phase 8 — Push notifications

**Setup:** an APNs key from the Apple Developer account, uploaded to Firebase Cloud Messaging. The `FirebaseMessaging` SDK goes in the app.

**App**
- **Permission:** asked after the first order is placed, not at launch.
- **Tokens:** saved to `users/{uid}/devices/{token}`.
- **Opening a notification** opens that order.

**Server:** a function on every order update sends:
- **To the customer:** accepted, preparing, ready, picked up, delivered, payment received, cancelled.
- **To couriers who are online** (Phase 4): a new order is waiting.
- **To the store** (Phase 1): a new order.
- **To the other person in a chat** (Phase 3): a new message.

**Done when:** each status change reaches a phone that is locked, within a few seconds.

---

## Not planned for now

- **Multi-store orders:** one store per order stays.
- **Road-distance pricing:** needs a paid routing API; straight-line pricing stays (see [ARCHITECTURE.md](ARCHITECTURE.md#delivery-pricing)).
- **Subscriptions** (like Pro or PandaPro), **groceries** and **courier payouts** inside the app: revisit after launch.
