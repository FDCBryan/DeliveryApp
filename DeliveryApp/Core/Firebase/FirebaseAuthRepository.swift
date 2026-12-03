import FirebaseAuth
import FirebaseFirestore
import Foundation

/// Accounts in Firebase Auth (email + password), profiles in `users/{uid}`.
final class FirebaseAuthRepository: AuthRepository {
    private let auth: Auth
    private let users: CollectionReference
    private(set) var currentUser: AppUser?

    init(auth: Auth, db: Firestore) {
        self.auth = auth
        self.users = db.collection(FirestorePath.users)
    }

    func restoreSession() async -> AppUser? {
        guard let uid = auth.currentUser?.uid else { return nil }
        currentUser = try? await loadProfile(uid: uid)
        return currentUser
    }

    func signIn(email: String, password: String) async throws -> AppUser {
        let result: AuthDataResult
        do {
            result = try await auth.signIn(withEmail: SignUpDetails.normalizedEmail(email), password: password)
        } catch {
            throw Self.appError(for: error)
        }
        let user = try await loadProfile(uid: result.user.uid)
        currentUser = user
        return user
    }

    func signUp(name: String, phone: String, email: String, password: String, role: UserRole) async throws -> AppUser {
        let details = try SignUpDetails.validated(name: name, phone: phone, email: email, password: password, role: role)
        let result: AuthDataResult
        do {
            result = try await auth.createUser(withEmail: details.email, password: details.password)
        } catch {
            throw Self.appError(for: error)
        }

        let user = AppUser(id: result.user.uid, role: details.role, name: details.name, phone: details.phone)
        do {
            try await users.document(user.id).setData(FirestoreCoding.encode(user))
        } catch {
            // Don't leave an account without a profile behind.
            try? await result.user.delete()
            throw error
        }
        currentUser = user
        return user
    }

    func signOut() throws {
        try auth.signOut()
        currentUser = nil
    }

    func setFavoriteStores(_ storeIDs: [String]) async throws {
        guard var user = currentUser else { throw AuthError.profileMissing }
        try await users.document(user.id).updateData([FirestorePath.favoriteStoreIDs: storeIDs])
        user.favoriteStoreIDs = storeIDs
        currentUser = user
    }

    func setOnline(_ isOnline: Bool) async throws {
        guard var user = currentUser, user.role == .courier else { throw OrderError.notAllowed }
        if isOnline, user.isApproved != true { throw OrderError.courierNotApproved }
        try await users.document(user.id).updateData([FirestorePath.isOnline: isOnline])
        user.isOnline = isOnline
        currentUser = user
    }

    func refreshProfile() async throws -> AppUser {
        guard let uid = auth.currentUser?.uid else { throw AuthError.profileMissing }
        let user = try await loadProfile(uid: uid)
        currentUser = user
        return user
    }

    private func loadProfile(uid: String) async throws -> AppUser {
        let snapshot = try await users.document(uid).getDocument()
        // Store owners sign up in the web portal; their accounts aren't for this app.
        if snapshot.get("role") as? String == FirestorePath.storeOwnerRole {
            try? auth.signOut()
            throw AuthError.storeAccount
        }
        guard let user = try FirestoreCoding.decode(AppUser.self, from: snapshot) else {
            throw AuthError.profileMissing
        }
        return user
    }

    /// Maps Firebase Auth errors to the app's messages; anything else passes through.
    nonisolated static func appError(for error: Error) -> Error {
        let nsError = error as NSError
        guard nsError.domain == "FIRAuthErrorDomain", let code = AuthErrorCode(rawValue: nsError.code) else {
            return error
        }
        switch code {
        case .wrongPassword, .invalidCredential, .userNotFound, .invalidEmail:
            return AuthError.invalidCredentials
        case .emailAlreadyInUse:
            return AuthError.emailInUse
        case .weakPassword:
            return AuthError.weakPassword
        case .networkError:
            return AuthError.network
        default:
            return error
        }
    }
}
