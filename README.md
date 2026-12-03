# DeliveryApp

A food-delivery app for iPhone with two roles in one app:

- **Customers** browse and search stores and dishes, keep favourites, choose options such as size and add-ons, add notes for the store, order from one store at a time, pin where to deliver, pay cash on delivery and follow the order live, with the courier on a map, an arrival time and a chat with the courier.
- **Couriers** see waiting orders from every store, accept one, pick it up and deliver it, sharing their location with the customer on the way.
- **Store owners** confirm each order and mark it ready, in the web portal.

Stores, menus (with options), logos, opening hours and delivery rates are managed in a small **web portal**, by admins and by store owners. Prices are in Philippine pesos, and delivery fees depend on the distance from the store.

| Part | Built with | Where |
|---|---|---|
| iOS app | SwiftUI, iOS 17+, Swift 6-style concurrency (Swift 5 mode, main actor by default) | `DeliveryApp/`, tests in `DeliveryAppTests/` |
| Backend | Firebase Auth + Cloud Firestore (free Spark plan) | rules and indexes in `firebase/` |
| Admin portal | React + Vite + Firebase JS SDK, on Firebase Hosting | `admin-portal/` → https://deliveryapp-acec8.web.app |

## Run the app

Open `DeliveryApp.xcodeproj` in Xcode 27 and run the **DeliveryApp** scheme. The app picks its data source at launch:

| How you launch it | Data |
|---|---|
| Debug, launch argument `-demoRole customer`, `-demoRole courier` or `-demoRole newCourier` | Sample data, already signed in (`newCourier` is waiting for approval). Add `-demoTracking YES` for an order already on its way, with the courier on the map and a message in the chat |
| Debug, launch argument `-firebaseEmulator YES` | The local Firebase emulator ([FIREBASE.md](docs/FIREBASE.md#local-emulator)) |
| `DeliveryApp/GoogleService-Info.plist` present | The live Firebase project `deliveryapp-acec8` |
| None of the above | Sample data in memory; sign in with the demo buttons |

`GoogleService-Info.plist` isn't in git. Copy it into `DeliveryApp/` to build against the live project.

**Tests:** ⌘U in Xcode, or:

```bash
xcodebuild test -project DeliveryApp.xcodeproj -scheme DeliveryApp -destination 'platform=iOS Simulator,name=iPhone 17' -parallel-testing-enabled NO
```

The portal has its own tests: `cd admin-portal && npm test`. The security rules do too: `cd firebase/rules-tests && npm test` (it starts the emulator itself).

## Docs

| Doc | Read it for |
|---|---|
| [STATUS.md](docs/STATUS.md) | What works, what's live, and what's next |
| [ROADMAP.md](docs/ROADMAP.md) | The missing features, in the order to build them, and how |
| [ARCHITECTURE.md](docs/ARCHITECTURE.md) | How it's built: models, order rules, Firestore layout, security rules, delivery pricing |
| [FIREBASE.md](docs/FIREBASE.md) | Running the emulator, deploying, adding admins, known security gaps |
| [ADMIN-PORTAL.md](docs/ADMIN-PORTAL.md) | Using, running and publishing the admin portal |

## Repo map

```text
DeliveryApp/            iOS app (App, Core/{Models,Repositories,Firebase,Mock}, Features/{Auth,Customer,Courier}, Shared/{UI,Location})
DeliveryAppTests/       Unit tests (Swift Testing)
admin-portal/           Admin web app (src/pages, src/lib, test)
firebase/               firestore.rules, firestore.indexes.json, seed-data.json, rules-tests/
scripts/firebase/       Emulator seed script and seed-data exporter
docs/                   The docs above
firebase.json           Emulator, rules, indexes and Hosting config (.firebaserc: default = emulator, prod = deliveryapp-acec8)
```
