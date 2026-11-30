// Prints the app's sample data (MockData) as JSON for scripts/firebase/seed.mjs.
// Run via scripts/firebase/export-seed-data.sh, which compiles it with the app's model files.
import Foundation

struct DemoAccount: Encodable {
    let email: String
    let password: String
    let user: AppUser
}

struct SeedData: Encodable {
    let exportedAt: Date
    let stores: [Store]
    let menuItems: [MenuItem]
    let demoAccounts: [DemoAccount]
    let orders: [Order]
}

let now = Date()
let seed = SeedData(
    exportedAt: now,
    stores: MockData.stores,
    menuItems: MockData.menuItems,
    demoAccounts: MockData.accounts.map { DemoAccount(email: $0.email, password: $0.password, user: $0.user) },
    orders: MockData.orders(now: now)
)
let encoder = JSONEncoder()
encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
encoder.dateEncodingStrategy = .iso8601
FileHandle.standardOutput.write(try encoder.encode(seed))
FileHandle.standardOutput.write(Data("\n".utf8))
