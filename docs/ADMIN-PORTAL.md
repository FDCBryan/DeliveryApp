# Admin portal

A small web app in [`admin-portal/`](../admin-portal) for running DeliveryApp's stores. It talks straight to Firestore with the Firebase JS SDK; there is no server of its own.

- **Dashboard:** revenue and order counts for today and the last 7 days, orders by status, recent orders, number of users.
- **Stores:** list, open/close and featured toggles, create, edit and delete. The list flags stores whose location isn't set.
- **Store editor:** name, cuisine, tagline, address, a map to pin the store's location, delivery time, and a logo upload. The menu editor covers items, prices, categories, popular and available flags, and order.
- **Delivery fees:** the rates every delivery is priced at (see below), with a preview of what customers pay at a few distances.

Only **admins** can use it. An admin is a user whose UID has a document in `admins/{uid}`. That collection can't be written from any client (the rules say `write: if false`), so admins are added in the Firebase console only.

Everything fits the free Spark plan: Firestore, Auth and Hosting, and no Cloud Functions or Cloud Storage.

## How delivery fees work

The fee depends on the straight-line distance between the store's pin and the customer's pin:

> fee = **base fee** + (km beyond the **included distance**) × **price per km**, rounded up to a whole currency unit.
> Customers farther than the **maximum distance** can't order from that store.

| Where | What |
|---|---|
| `config/delivery` | `{ baseFee, includedKm, perKmFee, maxKm }`, money in minor units. Saved on the **Delivery fees** page. Until it's saved, the app and the rules use the standard rates: ₱49 for the first 3 km, ₱10 per km after, up to 10 km. |
| `stores/{id}.address` | `latitude` / `longitude`, set by clicking the map in the store editor. An open store must have them; the rules refuse to open a store without a pin. |
| `orders/{id}` | `deliveryFee` and `distanceKm`, fixed when the order is placed. Changing the rates later doesn't change existing orders. |

- **Customer's pin:** at checkout the customer taps **Use my current location** or picks their spot on a map. The map can also jump to their current location. The fee and distance are shown before they place the order, and the order isn't placed if the rates changed in the meantime.
- **Server check:** the security rules recompute the distance from both pins and refuse an order whose fee or distance doesn't match the current rates. The formula lives in three places that must stay identical: `DeliveryPricing.swift` (app), `admin-portal/src/lib/delivery.ts` (portal preview) and `firebase/firestore.rules`. Each has tests or emulator checks with the same example distances.
- **Why straight-line:** it's free and instant, and the rules can check it. Road routes would need a paid maps API or would have to be trusted from the phone. Straight-line distance is usually 20–40% shorter than the road, so set the per-km price with that in mind.
- **The map in the portal** uses OpenStreetMap tiles through Leaflet: free, no API key, attribution shown on the map.

## How logos are stored

Logos are kept **in Firestore as bytes**, not in Cloud Storage, so the project stays on the free plan:

| Where | What |
|---|---|
| `storeLogos/{storeID}` | `{ image: bytes, contentType: "image/jpeg" \| "image/png", version: number }` |
| `stores/{storeID}.logoVersion` | the same `version`, so apps know when to fetch the logo again |

- **In the portal:** it crops the picked image to a square and resizes it to 256 × 256. It saves it as JPEG, stepping down the quality until it fits in **200 KB** (the rules reject anything bigger, and anything that isn't JPEG or PNG).
- **In the app:** it loads the logo once per `logoVersion` and keeps it in memory. A store without a logo shows its monogram instead.
- **Logo optional for now:** the portal lets you save a store without a logo. The app's `StoreDraft` will require one when store owners sign up themselves (step 2).

## Run it locally against the emulator

No Firebase project or config is needed for this.

```bash
firebase emulators:start --project demo-deliveryapp --only auth,firestore
```

```bash
cd admin-portal && npm install && npm run dev:emulator
```

1. Open the printed URL and create an account on the sign-in page. It then shows "Not an admin yet" with your UID.
2. Make that UID an admin in the emulator, which bypasses the rules with the `owner` token:

   ```bash
   curl -X PATCH -H 'Authorization: Bearer owner' -H 'Content-Type: application/json' -d '{"fields":{}}' "http://127.0.0.1:8080/v1/projects/demo-deliveryapp/databases/(default)/documents/admins/<UID>"
   ```

3. Reload the page. The dashboard opens.

To see the stores in the iOS app, run it with `-firebaseEmulator YES` (see [M4-FIREBASE.md](M4-FIREBASE.md)).

## Use it with the real project (`deliveryapp-acec8`)

1. **Register a web app.** In the Firebase console, open Project settings → General → Your apps → Add app → Web. Hosting can be ticked here or skipped.
2. **Fill in the config.** Copy `admin-portal/.env.example` to `admin-portal/.env.local` and paste `apiKey` and `appId` from the web app's config. These values identify the project but aren't secrets, since the rules do the protecting. `.env.local` is git-ignored anyway.
3. **Sign in to the Firebase CLI** (yourself, once):

   ```bash
   firebase login
   ```

4. **Deploy rules and indexes**, from the repo root:

   ```bash
   firebase deploy --project prod --only firestore:rules,firestore:indexes
   ```

5. **Create your admin account.** Run `cd admin-portal && npm run dev`, open the page and create an account. Copy the UID shown on the "Not an admin yet" page.
6. **Make yourself an admin.** In the Firebase console, open Firestore → Start collection `admins` and add a document whose ID is that UID. It can have no fields.
7. **Reload.** You can now add stores, logos and menus, and they show up in the app.

### Publish it on Firebase Hosting (optional)

```bash
cd admin-portal && npm run build && cd .. && firebase deploy --project prod --only hosting
```

The site is served at `https://deliveryapp-acec8.web.app`. Anyone can open the page, but only admins can read or change anything. The page also asks search engines not to index it.

## Checks

| What | How |
|---|---|
| Unit tests: money parsing, logo sizing, dashboard sums | `cd admin-portal && npm test` |
| Type check and production build | `cd admin-portal && npm run build` |

These were checked by hand against the emulator on 2026-11-30:
- **Admin:** can create a store, upload its logo, and add and edit menu items.
- **Plain signed-in user:** is denied editing stores, menus and logos, and can't make themselves an admin.
- **Logo limits:** a logo over 200 KB or in another format is denied.
- **iOS app (customer):** lists the new store with its logo, and its menu grouped by category.

## Not done yet

- **Store-owner self sign-up with admin approval (step 2):** owners would register and submit a store, and an admin approves it in the portal.
- **Order management:** the portal only shows orders. Cancelling or reassigning them would need extra rules.
- **Automated rules tests:** the checks above were run by hand, not with `@firebase/rules-unit-testing`.
