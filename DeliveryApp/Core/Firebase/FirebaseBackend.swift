import FirebaseAuth
import FirebaseCore
import FirebaseFirestore
import Foundation

/// Sets up Firebase and builds an `AppSession` backed by it.
enum FirebaseBackend {
    /// Project ID used with the local emulator. Firebase treats `demo-` projects as
    /// emulator-only, so no real project or GoogleService-Info.plist is needed.
    static let emulatorProjectID = "demo-deliveryapp"

    /// Set once Firebase is configured. (Asking `FirebaseApp.app()` first logs a misleading
    /// "not yet configured" warning, so the app tracks it itself.)
    private static var isStarted = false

    /// True when the app bundle contains a GoogleService-Info.plist (a real Firebase project).
    static var isConfigured: Bool {
        Bundle.main.url(forResource: "GoogleService-Info", withExtension: "plist") != nil
    }

    /// Real Firebase project, from GoogleService-Info.plist.
    static func makeSession() -> AppSession {
        if !isStarted {
            FirebaseApp.configure()
            isStarted = true
        }
        return session(auth: Auth.auth(), db: Firestore.firestore())
    }

    /// Local Firebase Emulator Suite on this Mac (Auth :9099, Firestore :8080).
    /// The simulator reaches the Mac's localhost directly.
    static func makeEmulatorSession(host: String = "localhost") -> AppSession {
        if !isStarted {
            let options = FirebaseOptions(googleAppID: "1:000000000000:ios:0000000000000000", gcmSenderID: "000000000000")
            options.projectID = emulatorProjectID
            options.apiKey = "emulator-api-key-not-a-secret"
            FirebaseApp.configure(options: options)
            isStarted = true
        }
        let auth = Auth.auth()
        auth.useEmulator(withHost: host, port: 9099)
        let db = Firestore.firestore()
        let settings = db.settings
        settings.host = "\(host):8080"
        settings.isSSLEnabled = false
        settings.cacheSettings = MemoryCacheSettings()
        db.settings = settings
        return session(auth: auth, db: db, hasDemoAccounts: true)
    }

    private static func session(auth: Auth, db: Firestore, hasDemoAccounts: Bool = false) -> AppSession {
        AppSession(
            auth: FirebaseAuthRepository(auth: auth, db: db),
            stores: FirestoreStoreRepository(db: db),
            orders: FirestoreOrderRepository(db: db),
            hasDemoAccounts: hasDemoAccounts
        )
    }
}
