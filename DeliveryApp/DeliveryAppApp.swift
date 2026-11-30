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
    /// 1. Debug `-demoRole customer|courier`: sample data, already signed in (screenshots, UI tests).
    /// 2. Debug `-firebaseEmulator YES`: the local Firebase Emulator Suite (docs/M4-FIREBASE.md).
    /// 3. GoogleService-Info.plist in the app: the real Firebase project.
    /// 4. Otherwise: in-memory sample data, as before M4.
    private static func makeSession() -> AppSession {
        #if DEBUG
        let defaults = UserDefaults.standard
        switch defaults.string(forKey: "demoRole") {
        case "customer": return .mock(signedInAs: MockData.customer)
        case "courier": return .mock(signedInAs: MockData.courier)
        default: break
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
