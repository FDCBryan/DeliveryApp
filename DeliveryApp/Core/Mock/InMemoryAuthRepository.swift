import Foundation

/// Mock auth for M1. Keeps accounts in memory only; passwords here are fake demo values.
final class InMemoryAuthRepository: AuthRepository {
    private struct Account {
        let password: String
        let user: AppUser
    }

    private var accounts: [String: Account] = [:]
    private let makeID: () -> String
    private(set) var currentUser: AppUser?

    /// `signedIn` starts the repository already signed in as that user (demo launches and previews).
    init(seed: [(email: String, password: String, user: AppUser)] = [], signedIn: AppUser? = nil, makeID: @escaping () -> String = { UUID().uuidString }) {
        self.makeID = makeID
        self.currentUser = signedIn
        for entry in seed {
            accounts[Self.key(entry.email)] = Account(password: entry.password, user: entry.user)
        }
    }

    func restoreSession() async -> AppUser? {
        currentUser
    }

    func signIn(email: String, password: String) async throws -> AppUser {
        guard let account = accounts[Self.key(email)], account.password == password else {
            throw AuthError.invalidCredentials
        }
        currentUser = account.user
        return account.user
    }

    func signUp(name: String, phone: String, email: String, password: String, role: UserRole) async throws -> AppUser {
        let details = try SignUpDetails.validated(name: name, phone: phone, email: email, password: password, role: role)
        guard accounts[details.email] == nil else { throw AuthError.emailInUse }

        let user = AppUser(id: makeID(), role: role, name: details.name, phone: details.phone)
        accounts[details.email] = Account(password: password, user: user)
        currentUser = user
        return user
    }

    func signOut() throws {
        currentUser = nil
    }

    func setFavoriteStores(_ storeIDs: [String]) async throws {
        try update { $0.favoriteStoreIDs = storeIDs }
    }

    func setOnline(_ isOnline: Bool) async throws {
        guard let user = currentUser, user.role == .courier else { throw OrderError.notAllowed }
        if isOnline, user.isApproved != true { throw OrderError.courierNotApproved }
        try update { $0.isOnline = isOnline }
    }

    func refreshProfile() async throws -> AppUser {
        guard let user = currentUser else { throw AuthError.profileMissing }
        let saved = accounts.values.first { $0.user.id == user.id }?.user ?? user
        currentUser = saved
        return saved
    }

    /// Stands in for an admin approving (or not) a courier in the web portal.
    func setApproved(_ isApproved: Bool, userID: String) {
        guard let key = accounts.first(where: { $0.value.user.id == userID })?.key else { return }
        var user = accounts[key]!.user
        user.isApproved = isApproved
        if !isApproved { user.isOnline = false }
        accounts[key] = Account(password: accounts[key]!.password, user: user)
    }

    private func update(_ change: (inout AppUser) -> Void) throws {
        guard var user = currentUser else { throw AuthError.profileMissing }
        change(&user)
        currentUser = user
        if let key = accounts.first(where: { $0.value.user.id == user.id })?.key {
            accounts[key] = Account(password: accounts[key]!.password, user: user)
        }
    }

    private static func key(_ email: String) -> String {
        SignUpDetails.normalizedEmail(email)
    }
}
