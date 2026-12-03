import SwiftUI

@main
struct DeliveryAppApp: App {
    @State private var session = Self.makeSession()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(session)
        }
    }

    /// Picks the backend:
    /// 1. Debug `-demoRole customer|courier|newCourier`: sample data, already signed in (screenshots, UI tests).
    ///    Add `-demoTracking YES` for an order already on its way, with the courier on the map.
    /// 2. Debug `-firebaseEmulator YES`: the local Firebase Emulator Suite (docs/FIREBASE.md).
    /// 3. GoogleService-Info.plist in the app: the real Firebase project.
    /// 4. Otherwise: in-memory sample data, as before M4.
    private static func makeSession() -> AppSession {
        #if DEBUG
        let defaults = UserDefaults.standard
        let demoUser: AppUser? = switch defaults.string(forKey: "demoRole") {
        case "customer": MockData.customer
        case "courier": MockData.courier
        case "newCourier": MockData.newCourier
        default: nil
        }
        if let demoUser {
            let session = AppSession.mock(signedInAs: demoUser)
            if defaults.bool(forKey: "demoTracking") {
                Task { await MockData.startDeliveryInProgress(in: session.orders) }
            }
            return session
        }
        if defaults.bool(forKey: "firebaseEmulator") {
            return FirebaseBackend.makeEmulatorSession()
        }
        #endif
        if FirebaseBackend.isConfigured {
            return FirebaseBackend.makeSession()
        }
        return .mock()
    }
}
