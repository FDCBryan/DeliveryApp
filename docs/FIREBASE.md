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

## Deploying

Deploy from an up-to-date `main`:

```bash
git switch main && git pull
```

| What | Command |
|---|---|
| Security rules and indexes | `firebase deploy --project prod --only firestore:rules,firestore:indexes` |
| Admin portal | `cd admin-portal && npm run build && cd .. && firebase deploy --project prod --only hosting` |

- **Rules and app go together:** when a change touches both the rules and the app or portal (as the delivery-fee change did), deploy the rules and the portal together. Older app builds may stop working against the new rules.
- **No seeding the live project:** don't run the seed script with `--production` on the live project. It would add the sample Makati stores. Add real stores in the admin portal instead.

## Admins

An admin is any user with a document at `admins/{uid}`. Nothing can write that collection except the Firebase console.

1. **Get the UID:** create an account on the portal's sign-in page. The "Not an admin yet" page shows its UID.
2. **Add the admin:** in the Firebase console, go to **Firestore → Data → admins**. Click **Add document**, use the UID as the document ID, and add no fields (or a note).
3. **Reload the portal.**

To remove an admin, delete their document.

## Known gaps

- **Prices aren't re-checked on the server.** The rules check that the delivery fee matches the distance and that total = subtotal + fee. They can't add up item lines, though, so a modified app could send a wrong subtotal. Fixing this needs a Cloud Function, which requires the paid Blaze plan.
- **Couriers can read a waiting order's customer phone.** The app hides it until the courier accepts, but the data is readable. Fix: move contact details into a sub-document only the assigned courier can read.
- **A courier can clear their own `activeOrderID`** and take a second order. It affects only that courier.
- **No automated rules tests.** The rules were checked by hand against the emulator.
- **`firebase/storage.rules` is unused.** Logos live in Firestore; the file only keeps Cloud Storage closed.
