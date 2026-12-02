# Admin portal

A web app in [`admin-portal/`](../admin-portal) for running DeliveryApp's stores. It talks straight to Firestore with the Firebase JS SDK and has no server of its own. It's live at **https://deliveryapp-acec8.web.app**.

## What it does

| Page | |
|---|---|
| **Dashboard** | Revenue and order counts for today and the last 7 days, orders by status, recent orders, number of users. Revenue counts delivered orders only. |
| **Stores** | All stores, with open/closed and featured toggles. Flags any store whose location isn't set. |
| **Store editor** | Name, cuisine, tagline and address. Also a **map** to pin the store's location (click, or drag the pin), the delivery time, the logo, and the **menu** (items, prices, categories, popular and available flags, order). |
| **Delivery fees** | Base fee, the distance it covers, the price per km after that, and the maximum distance, with a preview of what customers pay. These rates apply to every store. |

How fees and logos work behind the scenes: [ARCHITECTURE.md](ARCHITECTURE.md#delivery-pricing).

Things to know:
- **Opening a store needs a pin.** Fees are priced from the store's location, so the portal and the rules both refuse to open a store without one.
- **Logos are processed for you.** Any JPEG or PNG works; the portal crops it to a square and shrinks it to 256 × 256, at most 200 KB.
- **Prices are in pesos.** Type them like `49` or `49.50`.
- **Changes reach the app quickly.** New checkouts use new rates right away; orders already placed keep their fee.

## Who can use it

- **Admins only:** an admin is a user listed in `admins/{uid}`; see [FIREBASE.md](FIREBASE.md#admins).
- **Anyone else:** can open the site, and even create an account, but then only sees "Not an admin yet". The rules block everything else.
- **Not indexed:** the page asks search engines not to list it.

## Run it locally

Against the **emulator** (no config needed), with the emulator running as in [FIREBASE.md](FIREBASE.md#local-emulator):

```bash
cd admin-portal && npm install && npm run dev:emulator
```

To make yourself an admin in the emulator, create an account in the portal and copy the UID it shows. Then run this, which bypasses the rules with the emulator's `owner` token:

```bash
curl -X PATCH -H 'Authorization: Bearer owner' -H 'Content-Type: application/json' -d '{"fields":{}}' "http://127.0.0.1:8080/v1/projects/demo-deliveryapp/databases/(default)/documents/admins/<UID>"
```

Against the **live project**, you need `admin-portal/.env.local`; copy `.env.example` and fill in the web app's `apiKey` and `appId`. Then:

```bash
cd admin-portal && npm run dev
```

## Publish

From an up-to-date `main`:

```bash
cd admin-portal && npm run build && cd .. && firebase deploy --project prod --only hosting
```

Both addresses, `deliveryapp-acec8.web.app` and `deliveryapp-acec8.firebaseapp.com`, update together. Hosting is free on the Spark plan.

## Checks

```bash
cd admin-portal && npm test
```

```bash
cd admin-portal && npm run build
```

The first runs the tests (money, delivery pricing, logo sizing, dashboard sums, store form); the second runs the type check and the production build.

## Not done yet

- **Store owners:** self sign-up with admin approval.
- **Orders:** the portal only shows them; it can't cancel or reassign them.
- **Rules tests:** none are automated yet.
