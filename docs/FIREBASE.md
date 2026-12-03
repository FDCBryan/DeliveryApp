# Firebase

Running the backend locally, deploying to the live project, and managing admins. The data layout and rules are described in [ARCHITECTURE.md](ARCHITECTURE.md).

## The live project

| | |
|---|---|
| Project | `deliveryapp-acec8`, Spark (free) plan |
| Sign-in | Email/password (Firebase Auth) |
| iOS app | bundle ID `com.DeliveryApp.DeliveryApp`. Its config file, `GoogleService-Info.plist`, isn't in git; copy it into `DeliveryApp/`. |
| Web app | "DeliveryApp Admin Portal". Its config goes in `admin-portal/.env.local` (git-ignored; see `.env.example`). |
| Hosting | https://deliveryapp-acec8.web.app (also `deliveryapp-acec8.firebaseapp.com`) |
| CLI aliases | `.firebaserc`: `default` is the emulator project `demo-deliveryapp`, `prod` is `deliveryapp-acec8` |

## Tools

You need these once per Mac. Java is only for the emulator.

```bash
brew install node openjdk
```

```bash
npm install -g firebase-tools
```

```bash
firebase login
```

In every terminal that runs the emulator:

```bash
export JAVA_HOME=/opt/homebrew/opt/openjdk
```

## Local emulator

No Firebase project is needed. Run everything from the repo root.

1. **Start the emulators** (Auth, Firestore). The web UI is at http://localhost:4000.
   ```bash
   firebase emulators:start --only auth,firestore
   ```
2. **Load sample data** in a second terminal: the sample stores (pinned in Makati), menus, the three demo accounts and sample orders.
   ```bash
   cd scripts/firebase && npm install && npm run seed:emulator
   ```
3. **Run the app against it** with the launch argument `-firebaseEmulator YES`. Set it in Xcode under Scheme → Run → Arguments, or launch from the terminal:
   ```bash
   xcrun simctl launch booted com.DeliveryApp.DeliveryApp -firebaseEmulator YES
   ```
   Then use the **Sign in as demo customer / courier** buttons.
4. **Run the admin portal against it:** see [ADMIN-PORTAL.md](ADMIN-PORTAL.md#run-it-locally).

**Sample data:** after changing it in `MockData.swift`, regenerate `firebase/seed-data.json`:

```bash
./scripts/firebase/export-seed-data.sh
```

The emulator forgets everything when it stops. Add `--export-on-exit <dir>` and `--import <dir>` to keep data between runs.

## Rules tests

`firebase/rules-tests` checks `firestore.rules` against the Firestore emulator: pricing, the order lifecycle, the store's steps, opening hours, owners and admins, option groups, order notes, favourites, the courier's location, the order chat, courier approval and the online switch, pickup, scheduled orders and reviews. It starts and stops its own emulator:

```bash
cd firebase/rules-tests && npm install && npm test
```

With the emulator already running, use `npm run test:running` instead. Run them before every rules deploy.

## Deploying

Deploy from an up-to-date `main`:

```bash
git switch main && git pull
```

| What | Command |
|---|---|
| Security rules and indexes | `firebase deploy --project prod --only firestore:rules,firestore:indexes` (run the [rules tests](#rules-tests) first) |
| Admin portal | `cd admin-portal && npm run build && cd .. && firebase deploy --project prod --only hosting` |

- **Rules and app go together:** when a change touches both the rules and the app or portal (as the delivery-fee change did), deploy the rules and the portal together. Older app builds may stop working against the new rules.
- **Approve couriers after deploying Phase 4:** the rules then let only approved, online couriers take orders. Approve each existing courier on the portal's **Couriers** page; they then turn on the switch in the app.
- **No seeding the live project:** don't run the seed script with `--production` on the live project. It would add the sample Makati stores. Add real stores in the admin portal instead.

## Admins

An admin is any user with a document at `admins/{uid}`. Nothing can write that collection except the Firebase console.

1. **Get the account ID:** create an account on the portal's sign-in page (**Create a store account**). The page it lands on shows the ID under "Setting up an admin?".
2. **Add the admin:** in the Firebase console, go to **Firestore → Data → admins**. Click **Add document**, use the UID as the document ID, and add no fields (or a note).
3. **Reload the portal.**

To remove an admin, delete their document.

## Store owners

1. **The owner signs up** in the portal with **Create a store account**. That creates `users/{uid}` with role `storeOwner`.
2. **An admin links them:** open the store in the portal and add the account under **Store owners**. That writes the store's `ownerIDs`.
3. **From then on,** new orders at that store wait for the owner to confirm them. Remove every owner to go back to orders going straight to couriers.

**In the emulator:** create the owner account in the portal, make another account an admin (see [ADMIN-PORTAL.md](ADMIN-PORTAL.md#run-it-locally)), and link them the same way.

## Known gaps

- **Prices aren't re-checked on the server.** The rules check that the delivery fee matches the distance and that total = subtotal + fee. They can't add up item lines or option prices, though, so a modified app could send a wrong subtotal or skip a required option. Fixing this needs a Cloud Function, which requires the paid Blaze plan.
- **Couriers can read a waiting order's customer phone.** The app hides it until the courier accepts, but the data is readable. Fix: move contact details into a sub-document only the assigned courier can read.
- **A courier can clear their own `activeOrderID`** and take a second order. It affects only that courier.
- **Couriers can read orders still waiting for their store.** The app hides them until the store confirms, but the rules let couriers read every placed order (the same gap as the customer's phone).
- **Store owners can see the customer's name and phone** on their orders, as couriers can after accepting.
- **The courier's location has no history,** only the latest position, and a customer can't see a courier who has stopped sharing. Both are by design for now.
- **Phone numbers aren't masked.** The customer and courier call each other's real numbers, as before; masking needs a calling service.
- **Scheduled times aren't re-checked at accept time against the hours,** only when placed. If a store changes its hours afterwards, the order still goes ahead at the slot.
- **Ratings aren't averaged yet.** That needs a function (Phase 6); the portal works out a store's average from the reviews it loads.
- **`firebase/storage.rules` is unused.** Logos live in Firestore; the file only keeps Cloud Storage closed.
