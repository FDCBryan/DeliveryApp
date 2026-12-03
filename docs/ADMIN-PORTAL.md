# Admin portal

A web app in [`admin-portal/`](../admin-portal) for running DeliveryApp's stores, used by admins and by store owners. It talks straight to Firestore with the Firebase JS SDK and has no server of its own. It's live at **https://deliveryapp-acec8.web.app**.

## What it does

| Page | |
|---|---|
| **Dashboard** | Revenue and order counts for today and the last 7 days, orders by status, recent orders, number of users. Revenue counts delivered orders only. |
| **Stores** | All stores, with open/closed and featured toggles. Flags any store whose location isn't set. |
| **Store editor** | Name, cuisine, tagline and address. Also a **map** to pin the store's location (click, or drag the pin), the delivery time, the logo, and the **menu** (items, prices, categories, popular and available flags, order, and **options**). |
| **Menu item options** | On each menu item: option groups such as **Size** (required, choose 1) or **Add-ons** (optional, up to 3), each option with an extra price (blank = free). The app asks for required choices before adding the item to the cart. |
| **Delivery fees** | Base fee, the distance it covers, the price per km after that, and the maximum distance, with a preview of what customers pay. These rates apply to every store. |
| **Opening hours** | On the store editor: per day, closed or one or two time ranges (Manila time). Outside them the app shows "Closed · Opens at 10:00" and orders are refused. Leave hours off to use only the open switch. |
| **Store owners** | On the store editor (admins): link the store-owner accounts that run it. |
| **Orders** (per store) | Live orders in three queues: **New** (Confirm or Decline), **Preparing** (Mark ready) and **Ready for pickup**, plus a switch to stop taking orders. Each order shows the chosen options, item notes and the customer's note for the store. Pickup orders are marked **Pickup** and get **Mark collected** once ready; scheduled orders show their slot, e.g. **For Today 18:30**. |
| **Reviews** | Customers' ratings with the average: every store's for admins, one store's for its owners (under the store in the menu). |
| **Couriers** (admins) | Every courier, whether they're approved and online. **Approve** lets a new courier go online and take orders; **Remove approval** takes them offline. |

### For store owners

1. **Sign up:** on the sign-in page, choose **Create a store account** and enter your name, phone, email and a password.
2. **Wait to be linked:** the portal says "Waiting for your store" until an admin links your account to your store.
3. **Run the store:** you then land on your store's **Orders**. You can also edit its details, hours, logo and menu under **Store and menu**. You can't feature the store, delete it or change its owners.

**How orders work once a store has owners:** a new order waits in **New** for you to confirm it. Couriers only see it after you confirm. Then **Mark ready** when the food is done; the courier can't mark it picked up before that. Declining a new order cancels it. The customer can cancel only until you confirm.

How fees and logos work behind the scenes: [ARCHITECTURE.md](ARCHITECTURE.md#delivery-pricing).

Things to know:
- **Opening a store needs a pin.** Fees are priced from the store's location, so the portal and the rules both refuse to open a store without one.
- **Logos are processed for you.** Any JPEG or PNG works; the portal crops it to a square and shrinks it to 256 × 256, at most 200 KB.
- **Prices are in pesos.** Type them like `49` or `49.50`.
- **Changes reach the app quickly.** New checkouts use new rates right away; orders already placed keep their fee.

## Who can use it

- **Admins:** users listed in `admins/{uid}`; see [FIREBASE.md](FIREBASE.md#admins). They manage every store.
- **Store owners:** store accounts an admin has linked to a store; they manage only that store.
- **Anyone else:** can open the site and create a store account, but then only sees "Waiting for your store". The rules block everything else.
- **Not indexed:** the page asks search engines not to list it.

## Run it locally

Against the **emulator** (no config needed), with the emulator running as in [FIREBASE.md](FIREBASE.md#local-emulator):

```bash
cd admin-portal && npm install && npm run dev:emulator
```

To make yourself an admin in the emulator, create an account in the portal and copy the account ID it shows. Then run this, which bypasses the rules with the emulator's `owner` token:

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

The first runs the tests (money, delivery pricing, logo sizing, dashboard sums, store form, opening hours, store order queues, pickup and scheduled orders, menu item options, star ratings); the second runs the type check and the production build.

## Not done yet

- **New stores by owners:** owners run an existing store; only admins create stores.
- **Orders for admins:** admins can view a store's orders but not move them; only the store's owners can, and nobody can reassign a courier.
- **Alerts:** no sound or notification for a new order yet; keep the Orders page open.
