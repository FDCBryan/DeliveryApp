# M4 — Firebase backend

Status: **code in place, not yet run against Firebase.**
Without a Firebase project the app behaves exactly as before, on sample data.

---

## 1. What's built

| Piece | Where |
|---|---|
| Firebase iOS SDK 12.19.3 (Core, Auth, Firestore) via Swift Package Manager | Xcode project |
| Accounts: email + password in Firebase Auth, profile in `users/{uid}` | `Core/Firebase/FirebaseAuthRepository.swift` |
| Stores and menus: `stores/{id}`, `stores/{id}/menu/{itemId}` (read-only from the app) | `Core/Firebase/FirestoreStoreRepository.swift` |
| Orders with live updates: `orders/{id}` | `Core/Firebase/FirestoreOrderRepository.swift` |
| Converting models to and from Firestore documents | `Core/Firebase/FirestoreCoding.swift` |
| Choosing the backend at launch | `DeliveryAppApp.swift`, `Core/Firebase/FirebaseBackend.swift` |
| Security rules, indexes, emulator config | `firebase.json`, `firebase/` |
| Seed script for sample stores, menus, demo accounts and orders | `scripts/firebase/` |

**How orders stay safe:**
- **Two couriers can't take the same order.** Accepting an order is a **Firestore transaction**: the order is re-read inside it, so when two couriers tap Accept at once, exactly one wins.
- **One delivery at a time.** The same transaction records the order as the courier's `activeOrderID`, so a courier can't hold two deliveries. Finishing or cancelling clears it.
- **Same rules everywhere.** The status rules live in one place, `Order.accepted(by:at:)` and `Order.moved(to:by:at:)`. Both backends use them, and `firebase/firestore.rules` enforces the same rules on the server.
- **Signed-in state survives restarts.** Firebase keeps you signed in between launches, so the app restores the session on startup.

---

## 2. How the app picks a backend

The app checks these in order and uses the first that applies:

1. **Debug builds, `-demoRole customer` or `-demoRole courier`:** sample data, already signed in. Used for screenshots and UI tests.
2. **Debug builds, `-firebaseEmulator YES`:** the local Firebase emulator on this Mac. No Firebase project is needed.
3. **A `GoogleService-Info.plist` is in the app:** your real Firebase project.
4. **Otherwise:** sample data in memory, as before M4.

---

## 3. Setting up the real project (your steps)

1. **Choose the bundle ID** and set it in Xcode:
   1. Open the **DeliveryApp target → General → Identity → Bundle Identifier**.
   2. Replace the default `com.DeliveryApp.DeliveryApp`.
   3. Set the test target to the same ID followed by `Tests`.
2. **Create the project** at <https://console.firebase.google.com> (free plan).
   1. **Build → Authentication:** enable **Email/Password**.
   2. **Build → Firestore Database:** create the database in **production mode**, in the region closest to your users.
3. **Register the iOS app** with that bundle ID.
   1. Download `GoogleService-Info.plist`.
   2. Drop it into the `DeliveryApp/` folder; Xcode picks it up automatically.
   3. Commit it. It identifies the app and isn't secret.
4. **Install the tools** (once per Mac):
   ```bash
   brew install node
   ```
   ```bash
   npm install -g firebase-tools
   ```
   ```bash
   firebase login
   ```
5. **Link the repo** to the project, from the repo root, then choose your project:
   ```bash
   firebase use --add
   ```
6. **Deploy the security rules and indexes:**
   ```bash
   firebase deploy --only firestore:rules,firestore:indexes,storage
   ```
7. **Load the stores and menus.** In production this adds stores and menus only, never demo accounts or orders.
   1. Sign in for the Admin SDK:
      ```bash
      gcloud auth application-default login
      ```
      Alternatively, point `GOOGLE_APPLICATION_CREDENTIALS` at a service-account key that you keep **out of git**.
   2. Run the seed script, replacing `<project-id>` with your project's ID:
      ```bash
      cd scripts/firebase && npm install && GCLOUD_PROJECT=<project-id> node seed.mjs --production
      ```
8. **Run the app:**
   1. Sign up as a customer on one simulator and as a courier on another.
   2. Place an order and deliver it.
   3. Both screens should update live.

---

## 4. Running locally with the emulator (no project needed)

You need Node (step 4 above) and Java. Java is already installed through Homebrew; export it in each terminal you use:

```bash
export JAVA_HOME=/opt/homebrew/opt/openjdk
```

1. **Start the emulators** from the repo root. Their web UI is at <http://localhost:4000>.
   ```bash
   firebase emulators:start
   ```
2. **Load the sample data** in a second terminal. This adds stores, menus, the three demo accounts and the sample orders.
   ```bash
   cd scripts/firebase && npm install && npm run seed:emulator
   ```
3. **Run the app against the emulator** with the launch argument `-firebaseEmulator YES`, in either of these ways:
   - **In Xcode:** Product → Scheme → Edit Scheme → Run → Arguments.
   - **From the terminal:**
     ```bash
     xcrun simctl launch booted com.DeliveryApp.DeliveryApp -firebaseEmulator YES
     ```
4. **Sign in** with the **Sign in as demo customer** and **Sign in as demo courier** buttons, which work against the seeded emulator.

**After changing the sample data** in `MockData.swift`, regenerate `firebase/seed-data.json`:

```bash
./scripts/firebase/export-seed-data.sh
```

---

## 5. Known gaps (to close before release)

- **Prices aren't re-checked on the server.**
  - The rules check the delivery fee against the store and that the total equals subtotal plus fee.
  - They can't add up the item lines, so a modified app could send a wrong subtotal.
  - **Fix:** a Cloud Function that recomputes order prices from the menu.
- **Couriers can read a waiting order's customer phone.**
  - The app hides it until the courier accepts, but the data is there for any courier.
  - **Fix:** move contact details into a sub-document that only the assigned courier can read.
- **A courier can clear their own `activeOrderID`** and take a second order. It only affects that courier. A Cloud Function can enforce this if it matters.
- **Logo upload isn't built yet.** `firebase/storage.rules` keeps uploads closed until the store-owner role exists; the intended checks are written in the file.
- **No offline messaging.** Firestore caches data and retries on its own, but the app doesn't show "you're offline" yet. That's M5 polish.

## 6. M4 checklist

- [x] Firebase SDK added; the app still runs on sample data without a project
- [x] Auth, Store and Order repositories for Firebase, with transactions for accept and status changes
- [x] Security rules, composite indexes, emulator config
- [x] Seed script (emulator: everything; production: stores and menus only)
- [x] Unit tests for the shared order rules, sign-up checks, Firestore conversion and auth error messages
- [ ] Bundle ID chosen, Firebase project created, `GoogleService-Info.plist` added (**you**)
- [ ] Rules and indexes deployed; stores seeded
- [ ] Run end to end against the emulator
- [ ] Two simulators, one order, live updates on both
- [ ] Security-rules tests against the emulator
- [ ] Cloud Function to recompute order prices
